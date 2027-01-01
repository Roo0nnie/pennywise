import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/app.dart';
import 'package:mobile/application/account_service.dart';
import 'package:mobile/application/providers.dart';

import 'goal_support.dart';
import 'support.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  for (final scale in [1.0, 2.0]) {
    testWidgets('create, fund, edit and delete a goal at scale $scale', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 2600);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      // The database runs on real async work, outside the test's fake clock.
      Future<void> settle() async {
        for (var i = 0; i < 8; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 30)),
          );
          await tester.pump(const Duration(milliseconds: 150));
        }
        expect(tester.takeException(), isNull);
      }

      Future<void> tapOn(Finder finder) async {
        await tester.ensureVisible(finder.last);
        await tester.pump();
        await tester.tap(finder.last);
        await settle();
      }

      Future<void> tap(String text) => tapOn(find.text(text));
      Future<void> type(String label, String text) =>
          tester.enterText(find.widgetWithText(TextField, label), text);

      final store = temporaryStore();
      await tester.runAsync(() async {
        final db = await store.open();
        await Fixture.create(db, profile: true);
        await AccountService(db).create(
          name: 'Stash',
          type: AccountType.savings,
          openingBalanceCentavos: 0,
        );
        await db.close();
      });
      final notes = FakeNotifications();
      await tester.pumpWidget(
        PennyWiseApp(
          store: store,
          overrides: [notificationServiceProvider.overrideWithValue(notes)],
        ),
      );
      await settle();

      await tapOn(find.byTooltip('Goals'));
      expect(find.text('No savings goals yet.'), findsOneWidget);

      await tap('New goal');
      // Only the savings account is offered.
      expect(find.text('Stash'), findsOneWidget);
      expect(find.text('Wallet'), findsNothing);
      await tap('Save');
      expect(find.text('Required'), findsOneWidget);
      expect(find.text('Enter an amount above zero.'), findsOneWidget);
      await type('Goal name', 'Trip');
      await type('Target amount', '50');
      await tap('Stash');
      await tap('Set target date (optional)');
      await tap('OK');
      await tap('Save');
      expect(find.text('0% saved'), findsOneWidget);
      expect(find.text('₱0.00 of ₱50.00'), findsOneWidget);
      // Due today: the whole remainder this month.
      expect(
        find.text('Save ₱50.00 a month to reach it on time'),
        findsOneWidget,
      );

      await tester.enterText(find.byType(TextField), 'zzz');
      await settle();
      expect(find.text('Nothing matches “zzz”.'), findsOneWidget);
      expect(find.text('0% saved'), findsNothing);
      await tapOn(find.byTooltip('Clear search'));
      expect(find.text('0% saved'), findsOneWidget);

      await tap('Trip');
      await tap('Contribute');
      await type('Amount', '20');
      await type('Note (optional)', 'payday');
      await tap('Save');
      expect(find.text('Choose a wallet.'), findsOneWidget);
      await tap('Wallet');
      await tap('Save');
      expect(find.text('40% saved'), findsOneWidget);
      expect(find.text('+₱20.00'), findsOneWidget);
      expect(find.text('Contribution'), findsOneWidget);
      // Date, then note.
      expect(find.textContaining(RegExp(r'\d{4} · payday$')), findsOneWidget);
      expect(
        find.text('Save ₱30.00 a month to reach it on time'),
        findsOneWidget,
      );

      await tap('Withdraw');
      await type('Amount', '21');
      await tap('Wallet');
      await tap('Save');
      expect(find.text('That is more than this goal holds.'), findsOneWidget);
      await type('Amount', '5');
      await tap('Save');
      expect(find.text('30% saved'), findsOneWidget);
      expect(find.text('−₱5.00'), findsOneWidget);

      await tap('Contribute');
      await type('Amount', '35');
      await tap('Wallet');
      await tap('Save');
      expect(find.text('Achieved'), findsOneWidget);
      expect(find.textContaining('a month'), findsNothing);
      expect(notes.shown.single.title, 'Goal achieved');
      expect(notes.shown.single.body, 'You reached your goal: Trip');

      await tap('Edit');
      await type('Target amount', '100');
      await tap('Clear date');
      await tap('Save');
      expect(find.text('50% saved'), findsOneWidget);
      expect(find.textContaining('a month'), findsNothing);
      expect(find.textContaining('Target date'), findsNothing);

      await tap('Delete');
      expect(find.text('Delete this goal?'), findsOneWidget);
      await tap('Delete');
      expect(find.text('No savings goals yet.'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await settle();
    });
  }

  testWidgets('a past target date is flagged overdue', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Future<void> settle() async {
      for (var i = 0; i < 8; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump(const Duration(milliseconds: 150));
      }
    }

    final store = temporaryStore();
    await tester.runAsync(() async {
      final db = await store.open();
      await Fixture.create(db, profile: true);
      await db.customStatement(
        'INSERT INTO goal (name, target_centavos, target_date) '
        "VALUES ('Old', 100, '2000-01-01')",
      );
      await db.close();
    });
    await tester.pumpWidget(PennyWiseApp(store: store));
    await settle();
    await tester.tap(find.byTooltip('Goals'));
    await settle();

    expect(find.text('Overdue'), findsOneWidget);
    expect(find.textContaining('a month'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    await settle();
  });
}
