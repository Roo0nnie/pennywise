import 'dart:async';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/app.dart';
import 'package:mobile/application/lock/app_lock_service.dart';
import 'package:mobile/application/lock/lock_providers.dart';
import 'package:mobile/application/settings_service.dart';
import 'package:mobile/data/database_store.dart';
import 'package:mobile/platform/secret_store.dart';
import 'package:mobile/presentation/lock/pin_entry.dart';

import 'lock_fakes.dart';
import 'support.dart';

/// The app on a fake phone that keeps its secrets between restarts.
class _Phone {
  _Phone(this.tester);

  final WidgetTester tester;
  final DatabaseStore store = temporaryStore();
  final secrets = MemorySecretStore();
  final device = FakeDevice();
  final biometrics = FakeBiometrics();

  /// A set-up profile, optionally locked with [pin].
  Future<void> prepare({
    String? pin,
    Future<void> Function(SettingsService settings)? settings,
  }) => tester.runAsync(() async {
    final db = await store.open();
    await Fixture.create(db, profile: true);
    if (pin != null) await AppLockService(secrets, device).savePin(pin);
    await settings?.call(SettingsService(db));
    await db.close();
  });

  Future<void> settle() async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump(const Duration(milliseconds: 150));
    }
    expect(tester.takeException(), isNull);
  }

  Future<void> start() async {
    tester.view.physicalSize = const Size(390, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      PennyWiseApp(
        store: store,
        overrides: [
          secretStoreProvider.overrideWithValue(secrets),
          deviceWindowProvider.overrideWithValue(device),
          biometricsProvider.overrideWithValue(biometrics),
        ],
      ),
    );
    await settle();
  }

  Future<void> stop() async {
    await tester.pumpWidget(const SizedBox());
    await settle();
  }

  Future<void> tapOn(Finder finder) async {
    await tester.ensureVisible(finder.last);
    await tester.pump();
    await tester.tap(finder.last);
    await settle();
  }

  Future<void> tap(String text) => tapOn(find.text(text));

  Future<void> pin(String digits) async {
    Finder inPad(Finder finder) =>
        find.descendant(of: find.byType(PinEntry), matching: finder);
    for (final digit in digits.split('')) {
      await tester.tap(inPad(find.text(digit)));
      await tester.pump();
    }
    await tapOn(inPad(find.byIcon(Icons.check_rounded)));
  }

  Future<void> openSettings() async {
    await tapOn(find.byTooltip('More'));
    await tap('Settings');
  }

  /// Leaves the app for [away] and comes back.
  Future<void> background(Duration away) async {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
    expect(find.text('Alex'), findsNothing, reason: 'covered while away');
    device.uptime += away;
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await settle();
  }

  Future<void> idle(int seconds) async {
    await tester.pump(Duration(seconds: seconds));
    await settle();
  }

  bool get locked => find.text('Enter your PIN').evaluate().isNotEmpty;

  SwitchListTile toggle(String title) =>
      tester.widget(find.widgetWithText(SwitchListTile, title));
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  testWidgets('set up, cold start, change and turn off a PIN', (tester) async {
    final phone = _Phone(tester);
    await phone.prepare();
    await phone.start();
    await phone.openSettings();
    expect(phone.toggle('App lock').value, isFalse);

    await phone.tap('App lock');
    await phone.pin('1357');
    await phone.pin('1358');
    expect(find.text('The PINs do not match. Choose again.'), findsOneWidget);
    await phone.pin('1357');
    await phone.pin('1357');
    expect(phone.toggle('App lock').value, isTrue);
    await phone.stop();

    await phone.start();
    expect(phone.locked, isTrue);
    expect(find.text('Alex', skipOffstage: false), findsNothing);
    await phone.pin('9999');
    expect(find.text('Wrong PIN.'), findsOneWidget);
    await phone.pin('1357');
    expect(find.text('Alex'), findsOneWidget);

    await phone.openSettings();
    await phone.tap('Change PIN');
    expect(find.text('Enter your current PIN'), findsOneWidget);
    await phone.pin('0000');
    expect(find.text('Choose a PIN of 4 to 6 digits'), findsNothing);
    await phone.pin('1357');
    await phone.pin('246810');
    await phone.pin('246810');

    await phone.tap('App lock');
    await phone.pin('1357');
    expect(find.text('Wrong PIN.'), findsOneWidget);
    await phone.pin('246810');
    expect(phone.toggle('App lock').value, isFalse);
    expect(phone.secrets.values, isEmpty);
    await phone.stop();

    await phone.start();
    expect(find.text('Alex'), findsOneWidget);
    await phone.stop();

    await tester.runAsync(() async {
      final db = await phone.store.open();
      final audit = await db.select(db.auditLogs).get();
      final lockEntries = audit.where((a) => a.entityId == 'app_lock');
      expect(lockEntries.length, 3, reason: 'enable, change, disable');
      final everything = audit.map((a) => '${a.oldJson}${a.newJson}').join();
      expect(everything, isNot(contains('1357')));
      expect(everything, isNot(contains('246810')));
      await db.close();
    });
  });

  testWidgets('cooldown counts down and survives a relaunch', (tester) async {
    final phone = _Phone(tester);
    await phone.prepare(pin: '1357');
    await phone.start();
    for (var i = 0; i < 5; i++) {
      await phone.pin('0000');
    }
    expect(find.textContaining('Try again in 30 s'), findsOneWidget);
    await phone.stop();

    phone.device.uptime += const Duration(seconds: 12);
    await phone.start();
    expect(find.textContaining('Try again in 18 s'), findsOneWidget);
    // Keys are dead while blocked.
    await tester.tap(find.text('1'));
    await tester.pump();
    expect(find.text('●'), findsNothing);

    phone.device.uptime += const Duration(seconds: 18);
    await phone.idle(18);
    expect(find.textContaining('Try again in'), findsNothing);
    await phone.pin('1357');
    expect(find.text('Alex'), findsOneWidget);
    await phone.stop();
  });

  testWidgets('locks when idle, keeping the screen behind it', (tester) async {
    final phone = _Phone(tester);
    await phone.prepare(pin: '1357');
    await phone.start();
    await phone.pin('1357');
    await phone.openSettings();
    await phone.tap('Change username');
    await tester.enterText(find.byType(TextField), 'Half typed');

    await phone.idle(40);
    expect(phone.locked, isFalse);
    // Typing on the phone keyboard counts as activity.
    await tester.enterText(find.byType(TextField), 'Half typed name');
    await phone.idle(40);
    expect(phone.locked, isFalse);

    await phone.idle(61);
    expect(phone.locked, isTrue);
    expect(find.text('Half typed name'), findsNothing);

    await phone.pin('1357');
    expect(find.text('Half typed name'), findsOneWidget);
    await phone.stop();
  });

  testWidgets('the back button cannot reach screens behind the lock', (
    tester,
  ) async {
    final phone = _Phone(tester);
    await phone.prepare(pin: '1357');
    await phone.start();
    await phone.pin('1357');
    await phone.openSettings();
    await phone.idle(61);

    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        calls.add(call.method);
        return null;
      },
    );
    // Not awaited: it completes only once the fake clock is pumped.
    unawaited(tester.binding.handlePopRoute());
    await phone.settle();
    expect(calls, contains('SystemNavigator.pop'), reason: 'leaves the app');
    expect(phone.locked, isTrue);

    await phone.pin('1357');
    expect(find.text('Privacy Mode'), findsOneWidget);
    await phone.stop();
  });

  testWidgets('locks on return only after the chosen time', (tester) async {
    final phone = _Phone(tester);
    await phone.prepare(pin: '1357');
    await phone.start();
    await phone.pin('1357');

    await phone.background(const Duration(seconds: 59));
    expect(find.text('Alex'), findsOneWidget);
    await phone.background(const Duration(seconds: 60));
    expect(phone.locked, isTrue);
    await phone.pin('1357');

    // A new timeout applies without a restart.
    await phone.openSettings();
    await phone.tap('60 seconds');
    await phone.tap('Immediately on leaving');
    await phone.idle(600);
    expect(phone.locked, isFalse, reason: 'only leaving locks');
    await phone.tapOn(find.byTooltip('Back'));
    await phone.tapOn(find.byTooltip('Home'));
    await phone.background(Duration.zero);
    expect(phone.locked, isTrue);
    await phone.stop();
  });

  testWidgets('biometrics unlock, with the PIN as the fallback', (
    tester,
  ) async {
    final phone = _Phone(tester);
    await phone.prepare(pin: '1357');
    await phone.start();
    expect(find.text('Use fingerprint or face'), findsNothing);
    await phone.pin('1357');
    await phone.openSettings();
    await phone.tap('Unlock with fingerprint or face');
    expect(phone.toggle('Unlock with fingerprint or face').value, isTrue);
    await phone.stop();

    // Cancelled or failed: still locked, PIN pad there, nothing counted.
    await phone.start();
    expect(phone.biometrics.prompts, 1);
    for (var i = 0; i < 6; i++) {
      await phone.tap('Use fingerprint or face');
    }
    expect(phone.locked, isTrue);
    expect(find.textContaining('Try again in'), findsNothing);
    expect(phone.secrets.values.keys, ['pw_lock_pin']);
    await phone.pin('1357');
    expect(find.text('Alex'), findsOneWidget);
    await phone.stop();

    phone.biometrics.succeeds = true;
    await phone.start();
    expect(find.text('Alex'), findsOneWidget);

    // Turning the lock off turns biometric unlock off with it.
    await phone.openSettings();
    await phone.tap('App lock');
    await phone.pin('1357');
    expect(find.text('Unlock with fingerprint or face'), findsNothing);
    await phone.tap('App lock');
    await phone.pin('1357');
    await phone.pin('1357');
    expect(phone.toggle('Unlock with fingerprint or face').value, isFalse);
    await phone.stop();
  });

  testWidgets('biometric switch explains why it is disabled', (tester) async {
    final phone = _Phone(tester)..biometrics.enrolled = false;
    await phone.prepare(pin: '1357');
    await phone.start();
    await phone.pin('1357');
    await phone.openSettings();
    expect(phone.toggle('Unlock with fingerprint or face').onChanged, isNull);
    expect(
      find.text('Add a fingerprint or face in your phone settings first.'),
      findsOneWidget,
    );
    await phone.stop();
  });

  testWidgets('Privacy Mode secures the window at once and on start', (
    tester,
  ) async {
    final phone = _Phone(tester);
    await phone.prepare();
    await phone.start();
    expect(phone.device.secure, [false]);
    await phone.openSettings();
    await phone.tap('Privacy Mode');
    expect(phone.device.secure, [false, true]);
    await phone.stop();

    phone.device.secure.clear();
    await phone.start();
    expect(phone.device.secure, [true]);
    await phone.openSettings();
    await phone.tap('Privacy Mode');
    expect(phone.device.secure, [true, false]);
    await phone.stop();
  });
}
