import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/app.dart';
import 'package:mobile/application/budget_service.dart';
import 'package:mobile/application/category_service.dart';
import 'package:mobile/application/providers.dart';
import 'package:mobile/application/transaction_service.dart';
import 'package:mobile/presentation/insights/spending_donut_card.dart';
import 'package:mobile/presentation/insights/spending_screen.dart';
import 'package:mobile/presentation/shell.dart';

import 'support.dart';

void main() {
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump(const Duration(milliseconds: 150));
    }
    expect(tester.takeException(), isNull);
  }

  /// One write at a time: the app's streams need the pumps in between.
  Future<void> doing(
    WidgetTester tester,
    Future<Object?> Function() write,
  ) async {
    await tester.runAsync(write);
    await settle(tester);
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder.last);
    await tester.pump();
    await tester.tap(finder.last);
    await settle(tester);
  }

  Future<(Fixture, TransactionService)> start(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = temporaryStore();
    final fx = (await tester.runAsync(() async {
      final db = await store.open();
      final fixture = await Fixture.create(db, profile: true);
      await db.close();
      return fixture;
    }))!;
    await tester.pumpWidget(PennyWiseApp(store: store));
    await settle(tester);
    final db = ProviderScope.containerOf(
      tester.element(find.byType(HomeShell)),
    ).read(databaseProvider);
    return (
      Fixture(db, fx.wallet, {
        'food': fx.category('food'),
        'transport': fx.category('transport'),
        'salary': fx.category('salary'),
      }),
      TransactionService(db),
    );
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await settle(tester);
  }

  testWidgets('Home prompts for a budget, then shows its status flagged', (
    tester,
  ) async {
    final (fx, txns) = await start(tester);
    expect(find.text('Budget status'), findsOneWidget);
    expect(find.text('Create a budget'), findsOneWidget);

    await tester.runAsync(
      () => BudgetService(fx.db).create(
        categoryId: fx.category('food'),
        type: PeriodType.monthly,
        limitCentavos: 10000,
        warnPct: 80,
        rollover: false,
      ),
    );
    await settle(tester);
    await tester.runAsync(() => txns.create(fx.expense(amount: 12500)));
    await settle(tester);
    expect(find.text('Create a budget'), findsNothing);
    expect(find.text('125%'), findsOneWidget);
    expect(find.text('Over budget'), findsOneWidget);

    // A tap opens the budget.
    await tap(tester, find.text('Food'));
    expect(find.text('Edit budget'), findsOneWidget);
    await close(tester);
  });

  testWidgets('Home shows the savings rate, a dash without income, insights', (
    tester,
  ) async {
    final (fx, txns) = await start(tester);
    expect(find.text('Savings rate'), findsOneWidget);
    expect(find.text('—'), findsOneWidget);
    expect(find.text('Nothing stands out yet.'), findsOneWidget);

    await doing(
      tester,
      () => txns.create(
        TxnDraft(
          kind: CategoryKind.income,
          amountCentavos: 100000,
          accountId: fx.wallet,
          categoryId: fx.category('salary'),
          occurredAt: DateTime.now(),
        ),
      ),
    );
    await doing(tester, () => txns.create(fx.expense(amount: 25000)));
    await settle(tester);
    // (100,000 - 25,000) / 100,000.
    expect(find.text('75%'), findsOneWidget);
    expect(find.text('—'), findsNothing);
    expect(find.textContaining('Projected spending'), findsOneWidget);

    // Last month had no income and the projection is gone.
    await tap(tester, find.text('Last month'));
    expect(find.text('—'), findsOneWidget);
    expect(find.textContaining('Projected spending'), findsNothing);
    await close(tester);
  });

  testWidgets('spending by category: chart summary, ranking, drill-down', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final (fx, txns) = await start(tester);
    await doing(
      tester,
      () => txns.create(fx.expense(amount: 30000, payee: 'Market')),
    );
    await doing(
      tester,
      () => txns.create(fx.expense(amount: 10000, slug: 'transport')),
    );
    await settle(tester);
    await tap(tester, find.text('Spending by category'));

    expect(find.byType(PieChart), findsOneWidget);
    expect(
      find.bySemanticsLabel(
        RegExp('^Spending by category, .*Food ₱300.00, 75%'),
      ),
      findsOneWidget,
    );
    // Ranked: Food first.
    final food = tester.getTopLeft(find.text('Food'));
    final transport = tester.getTopLeft(find.text('Transport'));
    expect(food.dy, lessThan(transport.dy));

    // A tap on a row highlights it and names it in the chart.
    expect(find.text('View transactions'), findsNothing);
    await tap(tester, find.text('Food').last);
    expect(find.text('Food'), findsNWidgets(2));
    await tap(tester, find.text('Food').last);
    expect(find.text('Food'), findsOneWidget);

    await tap(tester, find.text('Food'));
    await tap(tester, find.text('View transactions'));
    // The transaction list, filtered to Food: the Market expense only.
    expect(find.text('Market'), findsWidgets);
    expect(find.text('Transport'), findsNothing);
    semantics.dispose();
    await close(tester);
  });

  testWidgets('a tap on a category name on Home highlights it', (tester) async {
    final (fx, txns) = await start(tester);
    await doing(tester, () => txns.create(fx.expense(amount: 30000)));
    await doing(
      tester,
      () => txns.create(fx.expense(amount: 10000, slug: 'transport')),
    );
    final card = find.byType(SpendingDonutCard);
    Finder inCard(String text) =>
        find.descendant(of: card, matching: find.text(text));
    expect(inCard('₱400.00'), findsOneWidget);

    await tap(tester, inCard('Transport'));
    expect(inCard('₱100.00'), findsOneWidget);
    expect(inCard('₱400.00'), findsNothing);
    // It stays on Home.
    expect(find.byType(SpendingScreen), findsNothing);

    await tap(tester, inCard('Transport'));
    expect(inCard('₱400.00'), findsOneWidget);
    await close(tester);
  });

  testWidgets('spending by category: empty state and period change', (
    tester,
  ) async {
    final (fx, txns) = await start(tester);
    await tester.runAsync(
      () => txns.create(fx.expense(amount: 30000, at: DateTime.now())),
    );
    await settle(tester);
    await tap(tester, find.text('Spending by category'));
    expect(find.byType(PieChart), findsOneWidget);
    await tap(tester, find.text('Last month'));
    expect(find.text('No expenses in this period.'), findsOneWidget);
    expect(find.byType(PieChart), findsNothing);
    await tap(tester, find.text('This month'));
    expect(find.byType(PieChart), findsOneWidget);
    await close(tester);
  });

  testWidgets('trend: bars by default, toggles to a line, exposes a summary', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final (fx, txns) = await start(tester);
    await tester.runAsync(
      () => txns.create(fx.expense(amount: 30000, at: DateTime.now())),
    );
    await settle(tester);
    await tap(tester, find.text('Income vs expenses'));
    expect(find.byType(BarChart), findsOneWidget);
    expect(find.byType(LineChart), findsNothing);
    expect(
      find.bySemanticsLabel(RegExp('^Income versus expenses, 6 months\\.')),
      findsOneWidget,
    );

    await tap(tester, find.text('Line'));
    expect(find.byType(LineChart), findsOneWidget);
    expect(find.byType(BarChart), findsNothing);

    await tap(tester, find.text('12 months'));
    expect(
      find.bySemanticsLabel(RegExp('^Income versus expenses, 12 months\\.')),
      findsOneWidget,
    );
    await tap(tester, find.text('8 weeks'));
    expect(find.byType(LineChart), findsOneWidget);
    semantics.dispose();
    await close(tester);
  });
}
