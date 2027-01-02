import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/app.dart';
import 'package:mobile/application/audit_service.dart';
import 'package:mobile/application/data_management.dart';
import 'package:mobile/application/notification_prefs.dart';
import 'package:mobile/application/providers.dart';
import 'package:mobile/application/settings_service.dart';
import 'package:mobile/data/database.dart';
import 'package:mobile/data/database_store.dart';
import 'package:mobile/domain/formats.dart';
import 'package:mobile/platform/system_settings.dart';
import 'package:mobile/presentation/screens/reports_screen.dart';
import 'package:mobile/presentation/shell.dart';

import 'budget_support.dart';
import 'support.dart';

class FakeSystemSettings implements SystemSettings {
  int opened = 0;

  @override
  Future<void> openNotificationSettings() async => opened++;

  int policyOpened = 0;

  @override
  Future<void> openPrivacyPolicy() async => policyOpened++;
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  group('audit service', () {
    late DatabaseStore store;
    late AppDatabase db;
    late SettingsService settings;

    setUp(() async {
      store = temporaryStore();
      db = await store.open();
      settings = SettingsService(db);
    });

    tearDown(() async {
      await db.close();
      await store.erase();
    });

    test('pages newest first without gaps or repeats', () async {
      for (var day = 1; day <= 7; day++) {
        await settings.setMonthStartDay(day);
      }
      final service = AuditService(db);
      final seen = <int>[];
      int? cursor;
      var pages = 0;
      do {
        final page = await service.page(before: cursor, size: 3);
        seen.addAll([for (final r in page.rows) r.id]);
        cursor = page.next;
        pages++;
      } while (cursor != null);
      expect(pages, 3);
      expect(seen, hasLength(7));
      expect(seen, [...seen]..sort((a, b) => b.compareTo(a)));
      expect(seen.toSet(), hasLength(7));
    });

    test('filters by entity type and by date', () async {
      await settings.setMonthStartDay(3);
      await settings.setTheme(ThemeChoice.dark);
      final service = AuditService(db);
      expect(await service.entityTypes(), ['setting']);
      expect((await service.page(entityType: 'setting')).rows, hasLength(2));
      expect((await service.page(entityType: 'budget')).rows, isEmpty);

      final today = DateTime.now();
      final tomorrow = DateTime(today.year, today.month, today.day + 1);
      expect((await service.page(from: today, to: today)).rows, hasLength(2));
      expect((await service.page(from: tomorrow)).rows, isEmpty);
      expect(
        (await service.page(
          to: DateTime(today.year, today.month, today.day - 1),
        )).rows,
        isEmpty,
      );
    });

    test(
      'has no way to change an entry, and the database refuses it',
      () async {
        await settings.setMonthStartDay(3);
        await expectLater(
          db.customStatement("UPDATE audit_log SET action = 'x'"),
          throwsA(anything),
        );
        await expectLater(
          db.customStatement('DELETE FROM audit_log'),
          throwsA(anything),
        );
        expect(await db.select(db.auditLogs).get(), isNotEmpty);
      },
    );
  });

  group('screens', () {
    late FakeNotifications notifications;
    late FakeSystemSettings system;

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 8; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump(const Duration(milliseconds: 150));
      }
      expect(tester.takeException(), isNull);
    }

    Future<void> tap(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder.last);
      await tester.pump();
      await tester.tap(finder.last);
      await settle(tester);
    }

    /// Opens Settings. [store] may be given to watch the erase.
    Future<AppDatabase> start(
      WidgetTester tester, {
      bool allowed = true,
      int bytes = 1024,
      DatabaseStore? store,
    }) async {
      tester.view.physicalSize = const Size(390, 5000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      notifications = FakeNotifications()..allowed = allowed;
      system = FakeSystemSettings();
      final target = store ?? temporaryStore();
      await tester.runAsync(() async {
        final db = await target.open();
        await Fixture.create(db, profile: true);
        await db.close();
      });
      await tester.pumpWidget(
        PennyWiseApp(
          store: target,
          overrides: [
            notificationServiceProvider.overrideWithValue(notifications),
            systemSettingsProvider.overrideWithValue(system),
            databaseBytesProvider.overrideWith((ref) async => bytes),
          ],
        ),
      );
      await settle(tester);
      final db = ProviderScope.containerOf(
        tester.element(find.byType(HomeShell)),
      ).read(databaseProvider);
      await tap(tester, find.byTooltip('More'));
      await tap(tester, find.text('Settings'));
      return db;
    }

    Future<void> close(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await settle(tester);
    }

    testWidgets('About opens the privacy policy', (tester) async {
      await start(tester);
      await tap(tester, find.text('Privacy policy'));
      expect(system.policyOpened, 1);
      await close(tester);
    });

    testWidgets('the device-only card is always there and opens export', (
      tester,
    ) async {
      await start(tester);
      expect(find.text('Only on this device'), findsOneWidget);
      expect(
        find.textContaining('Your data is stored only on this device'),
        findsOneWidget,
      );
      // Nothing to dismiss it with.
      expect(find.byIcon(Icons.close), findsNothing);
      await tap(tester, find.text('Export reports'));
      expect(find.byType(ReportsScreen), findsOneWidget);
      await close(tester);
    });

    testWidgets('notification preferences persist and gate reminders', (
      tester,
    ) async {
      final db = await start(tester);
      expect(find.text('Budget alerts'), findsOneWidget);
      await tap(tester, find.text('Bill reminders'));
      await tap(tester, find.text('Goal achieved'));
      final prefs = await tester.runAsync(
        () => SettingsService(db).notificationPrefs(),
      );
      expect(prefs!.bills, isFalse);
      expect(prefs.goals, isFalse);
      expect(prefs.budgets, isTrue);

      await tap(tester, find.text('No reminder'));
      await tap(tester, find.text('Remind 3 days before'));
      final lead = await tester.runAsync(
        () => SettingsService(db).notificationPrefs(),
      );
      expect(lead!.defaultLeadDays, 3);
      await close(tester);
    });

    testWidgets('a refused OS permission is explained, with a shortcut', (
      tester,
    ) async {
      await start(tester, allowed: false);
      expect(find.textContaining('blocked for Tipidly'), findsOneWidget);
      await tap(tester, find.text('Open system settings'));
      expect(system.opened, 1);
      await close(tester);
    });

    testWidgets('no explanation while the permission is granted', (
      tester,
    ) async {
      await start(tester);
      expect(find.textContaining('blocked for Tipidly'), findsNothing);
      await close(tester);
    });

    testWidgets('a database of 500 MB shows a warning in Settings', (
      tester,
    ) async {
      await start(tester, bytes: databaseWarnBytes);
      expect(find.textContaining('The database is 500.0 MB'), findsOneWidget);
      await close(tester);
    });

    testWidgets('a smaller database shows none', (tester) async {
      await start(tester, bytes: databaseWarnBytes - 1);
      expect(find.textContaining('The database is'), findsNothing);
      await close(tester);
    });

    testWidgets('diagnostics: no username, and copy gives only the text', (
      tester,
    ) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await start(tester, bytes: 5 * 1024 * 1024);
      await tap(tester, find.text('Diagnostics'));
      expect(find.text('App version: $appVersion'), findsOneWidget);
      expect(find.text('Schema version: 5'), findsOneWidget);
      expect(find.text('Database size: 5.0 MB'), findsOneWidget);
      expect(find.textContaining('Alex'), findsNothing);

      await tap(tester, find.text('Copy diagnostics'));
      expect(
        copied,
        'App version: $appVersion\nSchema version: 5\nDatabase size: 5.0 MB',
      );
      await close(tester);
    });

    testWidgets('audit viewer lists entries and opens one, read only', (
      tester,
    ) async {
      final db = await start(tester);
      await tester.runAsync(() => SettingsService(db).setMonthStartDay(9));
      await tap(tester, find.text('Audit log'));
      expect(find.textContaining('Read only'), findsOneWidget);
      expect(find.text('Delete'), findsNothing);
      expect(find.text('Edit'), findsNothing);
      // The newest entry is the setting just written.
      await tap(tester, find.text('settings setting').first);
      expect(find.text('Before'), findsOneWidget);
      expect(find.text('After'), findsOneWidget);
      expect(find.text('value: 9'), findsOneWidget);
      await close(tester);
    });

    testWidgets('erase needs the username twice, then returns to onboarding', (
      tester,
    ) async {
      final plain = temporaryStore();
      var erased = 0;
      final store = DatabaseStore(
        file: plain.file,
        keys: plain.keys,
        onErase: [() async => erased++],
      );
      await start(tester, store: store);
      final oldKey = await plain.keys.read();
      expect(oldKey, isNotNull);

      await tap(tester, find.text('Erase all data'));
      expect(
        find.textContaining('Files you exported are not deleted'),
        findsOneWidget,
      );

      // A wrong name leaves the button dead.
      await tester.enterText(find.byType(TextField), 'Alexa');
      await tester.pump();
      await tap(tester, find.text('Erase everything'));
      expect(find.text('Erase all data?'), findsNothing);
      expect(erased, 0);

      await tester.enterText(find.byType(TextField), 'Alex');
      await tester.pump();
      await tap(tester, find.text('Erase everything'));
      // The second confirmation; cancelling keeps everything.
      expect(find.text('Erase all data?'), findsOneWidget);
      await tap(tester, find.text('Cancel'));
      expect(erased, 0);

      await tap(tester, find.text('Erase everything'));
      await tap(tester, find.text('Erase'));
      await settle(tester);
      await settle(tester);
      expect(erased, 1);
      // A new key, and onboarding again.
      expect(await plain.keys.read(), isNot(oldKey));
      expect(find.text('Get started'), findsOneWidget);
      expect(find.text('Alex'), findsNothing);
      await close(tester);
    });
  });
}
