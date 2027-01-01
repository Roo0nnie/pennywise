import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/app.dart';
import 'package:mobile/application/providers.dart';
import 'package:mobile/application/transaction_service.dart';
import 'package:mobile/presentation/shell.dart';

import 'budget_support.dart';
import 'support.dart';

void main() {
  late FakeNotifications notifications;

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

  /// The app with one account and the default categories, on the Budgets tab.
  Future<(Fixture, TransactionService)> start(
    WidgetTester tester, {
    double textScale = 1,
    bool allowed = true,
  }) async {
    tester.view.physicalSize = const Size(390, 2600);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    notifications = FakeNotifications()..allowed = allowed;
    final store = temporaryStore();
    final fx = (await tester.runAsync(() async {
      final db = await store.open();
      final fixture = await Fixture.create(db, profile: true);
      await db.close();
      return fixture;
    }))!;
    await tester.pumpWidget(
      PennyWiseApp(
        store: store,
        overrides: [
          notificationServiceProvider.overrideWithValue(notifications),
        ],
      ),
    );
    await settle(tester);
    // The app's own connection, so that its streams see the writes.
    final db = ProviderScope.containerOf(
      tester.element(find.byType(HomeShell)),
    ).read(databaseProvider);
    await tap(tester, find.byTooltip('Budgets'));
    return (
      Fixture(db, fx.wallet, {'food': fx.category('food')}),
      TransactionService(db),
    );
  }

  /// Unmounts inside the test, so the streams can finish their timers.
  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await settle(tester);
  }

  testWidgets('create a budget, overspend, get told and follow it', (
    tester,
  ) async {
    final (fx, txns) = await start(tester);
    expect(find.text('No budgets yet.'), findsOneWidget);
    await tap(tester, find.text('Copy previous budgets'));
    expect(
      find.text('There is no budget in the previous period to copy.'),
      findsOneWidget,
    );

    await tap(tester, find.text('New budget'));
    await tap(tester, find.text('Save'));
    expect(find.textContaining('Enter'), findsWidgets);
    await tap(tester, find.text('Overall (all expenses)'));
    await tap(tester, find.text('Food'));
    await tester.enterText(find.byType(TextField).first, '100');
    await tap(tester, find.text('Save'));
    expect(notifications.requests, greaterThan(0));
    expect(find.text('Spent ₱0.00 of ₱100.00'), findsOneWidget);

    await tester.runAsync(() => txns.create(fx.expense(amount: 12500)));
    await settle(tester);
    expect(find.text('Remaining −₱25.00'), findsOneWidget);
    expect(find.text('125%'), findsOneWidget);
    expect(find.text('Over budget'), findsOneWidget);
    expect(notifications.titles, ['Budget exceeded']);
    expect(notifications.shown.single.body, 'Food: ₱125.00 spent of ₱100.00.');

    await tap(tester, find.text('Needs attention (1)'));
    expect(find.text('Remaining −₱25.00'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'zzz');
    await settle(tester);
    expect(find.text('Nothing matches “zzz”.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'foo');
    await settle(tester);
    expect(find.text('Remaining −₱25.00'), findsOneWidget);

    await tap(tester, find.byTooltip('Home'));
    notifications.tapped.value = notifications.shown.single.payload;
    await settle(tester);
    expect(find.text('Edit budget'), findsOneWidget);
    expect(notifications.tapped.value, isNull);

    await tap(tester, find.text('Delete'));
    await tap(tester, find.text('Delete'));
    expect(find.text('No budgets yet.'), findsOneWidget);
    expect(notifications.cancelled, hasLength(2));
    await close(tester);
  });

  testWidgets('denied permission shows a banner and keeps working', (
    tester,
  ) async {
    await start(tester, allowed: false, textScale: 2);
    await tap(tester, find.text('New budget'));
    await tap(tester, find.text('Weekly'));
    await tester.enterText(find.byType(TextField).first, '50');
    await tap(tester, find.text('Save'));
    expect(find.textContaining('Notifications are off'), findsOneWidget);
    expect(find.text('Spent ₱0.00 of ₱50.00'), findsOneWidget);
    await close(tester);
  });

  testWidgets('the month start day offers 1 to 28', (tester) async {
    await start(tester);
    await tap(tester, find.byTooltip('More'));
    await tap(tester, find.text('Settings'));
    await tap(tester, find.text('1'));
    expect(find.text('28'), findsWidgets);
    expect(find.text('29'), findsNothing);
    await close(tester);
  });
}
