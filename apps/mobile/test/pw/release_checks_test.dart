import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Privacy promises of the release, checked on every test run so they cannot
/// regress silently (RL-1).
const _allowedPermissions = {
  'android.permission.USE_BIOMETRIC',
  'android.permission.POST_NOTIFICATIONS',
  'android.permission.RECEIVE_BOOT_COMPLETED',
};

/// Packages that collect data: ads, analytics, crash reporting, attribution.
final _denied = RegExp(
  r'^(firebase_.*|cloud_firestore.*|sentry.*|posthog.*|bugsnag.*|datadog.*|'
  r'instabug.*|google_mobile_ads|admob.*|facebook_.*|appsflyer.*|adjust_.*|'
  r'amplitude.*|mixpanel.*|segment.*|flutter_segment|onesignal.*|'
  r'upgrader|in_app_purchase.*|http|dio|web_socket_channel|socket_io_client)$',
);

final _copyleft = RegExp(
  r'GNU (Affero |Lesser |Library )?General Public License',
  caseSensitive: false,
);

String _read(String path) =>
    File(path).readAsStringSync().replaceAll('\r\n', '\n');

List<String> _lockedPackages() => [
  for (final m in RegExp(
    r'^  ([a-z0-9_]+):\n    dependency: "(direct main|direct dev|transitive)"',
    multiLine: true,
  ).allMatches(_read('pubspec.lock')))
    m.group(1)!,
];

void main() {
  final manifest = _read('android/app/src/main/AndroidManifest.xml');

  test(
    'the app declares no network permission and keeps data on the device',
    () {
      expect(manifest, isNot(contains('android.permission.INTERNET')));
      expect(manifest, contains('android:allowBackup="false"'));
      expect(manifest, contains('android:dataExtractionRules='));
      expect(manifest, isNot(contains('usesCleartextTraffic="true"')));

      final rules = _read(
        'android/app/src/main/res/xml/data_extraction_rules.xml',
      );
      for (final section in ['cloud-backup', 'device-transfer']) {
        final body = RegExp(
          '<$section>(.*?)</$section>',
          dotAll: true,
        ).firstMatch(rules)!.group(1)!;
        for (final domain in ['root', 'file', 'database', 'sharedpref']) {
          expect(
            body,
            contains('domain="$domain"'),
            reason: '$section $domain',
          );
        }
      }
    },
  );

  test('only the permissions the features need are requested', () {
    final requested = {
      for (final m in RegExp(
        r'<uses-permission android:name="([^"]+)"',
      ).allMatches(manifest))
        m.group(1)!,
    };
    expect(requested.difference(_allowedPermissions), isEmpty);
  });

  test('the build targets the published package and Android 8', () {
    final gradle = _read('android/app/build.gradle.kts');
    expect(gradle, contains('val baseApplicationId = "com.ronnie.pennywise"'));
    expect(gradle, contains('minSdk = 26'));
  });

  test('no data-collecting or networking package is a dependency', () {
    final packages = _lockedPackages();
    expect(packages, contains('drift'), reason: 'lock file not read');
    final found = packages.where(_denied.hasMatch).toList();
    expect(found, isEmpty, reason: 'denied packages: $found');
  });

  test('no copyleft licence among the packages that are installed', () {
    final cache =
        Platform.environment['PUB_CACHE'] ??
        (Platform.isWindows
            ? '${Platform.environment['LOCALAPPDATA']}/Pub/Cache'
            : '${Platform.environment['HOME']}/.pub-cache');
    final lock = _read('pubspec.lock');
    final flagged = <String>[];
    var checked = 0;
    for (final m in RegExp(
      r'^  ([a-z0-9_]+):\n(?:    .*\n)*?    version: "([^"]+)"',
      multiLine: true,
    ).allMatches(lock)) {
      final name = m.group(1)!;
      final dir = Directory('$cache/hosted/pub.dev/$name-${m.group(2)}');
      if (!dir.existsSync()) continue;
      final licence = [
        for (final f in dir.listSync())
          if (f is File &&
              RegExp(
                r'licen[sc]e',
                caseSensitive: false,
              ).hasMatch(f.uri.pathSegments.last))
            f,
      ];
      for (final file in licence) {
        checked++;
        final text = file.readAsStringSync();
        // The Mozilla licence names the GPL only as a compatibility clause.
        if (!text.contains('Mozilla Public License') &&
            _copyleft.hasMatch(text)) {
          flagged.add(name);
        }
      }
    }
    expect(flagged, isEmpty);
    // A cache that is missing would pass vacuously; the CI cache is filled
    // by `flutter pub get`.
    expect(checked, greaterThan(0), reason: 'pub cache not found at $cache');
  });

  test('app code never prints, so nothing reaches the system log', () {
    final printing = RegExp(r'\b(print|debugPrint)\(|developer\.log\(');
    final offenders = <String>[];
    for (final root in [
      'lib/application',
      'lib/data',
      'lib/domain',
      'lib/platform',
      'lib/presentation',
      'lib/main.dart',
      'lib/app.dart',
    ]) {
      final entity =
          FileSystemEntity.typeSync(root) == FileSystemEntityType.file
          ? [File(root)]
          : Directory(root).listSync(recursive: true).whereType<File>();
      for (final file in entity) {
        if (file.path.endsWith('.dart') &&
            !file.path.endsWith('.g.dart') &&
            printing.hasMatch(file.readAsStringSync())) {
          offenders.add(file.path);
        }
      }
    }
    expect(offenders, isEmpty);
  });
}
