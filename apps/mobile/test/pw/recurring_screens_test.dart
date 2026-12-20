import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/app.dart';
import 'package:mobile/application/category_service.dart';
import 'package:mobile/application/providers.dart';
import 'package:mobile/application/recurring_service.dart';
import 'package:mobile/data/database_store.dart';

import 'support.dart';
import 'support_recurring.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  /// The database runs on real async work, outside the test's fake clock.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump(const Duration(milliseconds: 150));
    }
    expect(tester.takeException(), isNull);
  }

  Future<void> tapOn(WidgetTester tester, Finder finder) async {
    if (finder.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        finder,
        200,
        scrollable: find.byType(Scrollable).hitTestable().first,
      );
    }
    await tester.ensureVisible(finder.last);
    await tester.pump();
    await tester.tap(finder.last);
    await settle(tester);
  }

  Future<void> enter(WidgetTester tester, String key, String text) async {
    await tester.enterText(find.byKey(Key(key)), text);
    await tester.pump();
  }

  Future<DatabaseStore> seeded(WidgetTester tester, {bool due = false}) async {
    final store = temporaryStore();
    await tester.runAsync(() async {
      final db = await store.open();
      final fx = await Fixture.create(db, profile: true);
      if (due) {
        await RecurringService(db).create(
          ScheduleDraft(
            kind: CategoryKind.expense,
            amountCentavos: 1500,
            accountId: fx.wallet,
            categoryId: fx.category('utilities'),
            frequency: Frequency.monthly,
            startDate: DateTime.now(),
            payee: 'Water',
          ),
        );
      }
      await db.close();
    });
    return store;
  }

  Future<void> start(
    WidgetTester tester,
    DatabaseStore store,
    FakeNotifications notifications,
    FakeJobs jobs, {
    double textScale = 1,
  }) async {
    tester.view.physicalSize = const Size(390, 6000);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      PennyWiseApp(
        store: store,
        overrides: [
          notificationServiceProvider.overrideWithValue(notifications),
          recurringJobsProvider.overrideWithValue(jobs),
        ],
      ),
    );
    await settle(tester);
  }

  Future<void> stop(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await settle(tester);
  }

  Future<void> openRecurring(WidgetTester tester) async {
    await tapOn(tester, find.byTooltip('More'));
    await tapOn(tester, find.text('Recurring and bills'));
  }

  testWidgets('launch records what is due and registers the job', (
    tester,
  ) async {
    final jobs = FakeJobs();
    await start(
      tester,
      await seeded(tester, due: true),
      FakeNotifications(),
      jobs,
    );

    expect(jobs.registered, 1);
    await tapOn(tester, find.byTooltip('Transactions'));
    expect(find.text('Water'), findsOneWidget);
    expect(find.textContaining('Auto-generated'), findsOneWidget);
    await stop(tester);
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('create, skip, change, edit and end at text scale $scale', (
      tester,
    ) async {
      final notifications = FakeNotifications();
      await start(
        tester,
        await seeded(tester),
        notifications,
        FakeJobs(),
        textScale: scale,
      );
      await openRecurring(tester);
      await tapOn(tester, find.text('New schedule'));
      await enter(tester, 'recAmount', '250');
      await enter(tester, 'recPayee', 'Internet bill');
      await tapOn(tester, find.text('Utilities'));
      await tapOn(tester, find.text('No reminder'));
      await tapOn(tester, find.text('Remind 3 days before'));
      expect(find.textContaining('Exact alarms are not used'), findsOneWidget);
      await tapOn(tester, find.text('Save'));

      expect(notifications.requests, 1);
      // Due today, so recorded at once; the reminders are for later months.
      expect(notifications.pending, isNotEmpty);
      await tapOn(tester, find.text('Internet bill'));
      expect(find.text('Upcoming'), findsOneWidget);

      await tapOn(tester, find.text('Skip').first);
      expect(find.text('Skipped'), findsOneWidget);
      await tapOn(tester, find.text('Restore'));
      expect(find.text('Skipped'), findsNothing);

      await tapOn(tester, find.text('Change').first);
      await enter(tester, 'recAmount', '99');
      await tapOn(tester, find.text('Save'));
      expect(find.text('Changed for this date'), findsOneWidget);

      await tapOn(tester, find.text('Edit schedule'));
      await enter(tester, 'recAmount', '300');
      await tapOn(tester, find.text('Save'));
      expect(find.textContaining('300', findRichText: true), findsWidgets);

      await tapOn(tester, find.text('End schedule'));
      await tapOn(tester, find.text('End schedule'));
      expect(find.text('Ended'), findsOneWidget);
      expect(notifications.pending, isEmpty);
      await stop(tester);
    });
  }

  testWidgets('a refused permission shows a banner', (tester) async {
    final notifications = FakeNotifications()..granted = false;
    await start(tester, await seeded(tester), notifications, FakeJobs());
    await openRecurring(tester);
    await tapOn(tester, find.text('New schedule'));
    await enter(tester, 'recAmount', '250');
    await tapOn(tester, find.text('No reminder'));
    await tapOn(tester, find.text('Remind 1 day before'));
    await tapOn(tester, find.text('Save'));

    expect(find.textContaining('reminders will not fire'), findsOneWidget);
    expect(notifications.pending, isEmpty);
    notifications.granted = true;
    await tapOn(tester, find.text('Allow notifications'));
    expect(find.textContaining('reminders will not fire'), findsNothing);
    expect(notifications.pending, isNotEmpty);
    await stop(tester);
  });

  testWidgets('a missing amount is rejected', (tester) async {
    await start(tester, await seeded(tester), FakeNotifications(), FakeJobs());
    await openRecurring(tester);
    await tapOn(tester, find.text('New schedule'));
    await tapOn(tester, find.text('Save'));
    expect(find.textContaining('valid amount'), findsWidgets);
    await stop(tester);
  });
}
