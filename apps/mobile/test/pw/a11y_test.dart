import 'dart:math' as math;
import 'dart:ui' show Tristate;

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/app.dart';
import 'package:mobile/application/account_service.dart';
import 'package:mobile/application/budget_service.dart';
import 'package:mobile/application/category_service.dart';
import 'package:mobile/application/goal_service.dart';
import 'package:mobile/application/providers.dart';
import 'package:mobile/application/transaction_service.dart';
import 'package:mobile/presentation/theme.dart';

import 'budget_support.dart';
import 'support.dart';

/// RL-2: font scale 2.0 on a 390 px screen, TalkBack labels, contrast.
void main() {
  // Names the overflowing widget in the failure instead of only the pixels.
  final reported = <String>[];
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump(const Duration(milliseconds: 150));
    }
    expect(tester.takeException(), isNull, reason: reported.join('\n'));
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    final lists = find.byType(Scrollable);
    // The lists build lazily: scroll down until the target exists.
    if (finder.evaluate().isEmpty && lists.evaluate().isNotEmpty) {
      tester.state<ScrollableState>(lists.first).position.jumpTo(0);
      await tester.pump();
    }
    for (var i = 0; i < 20 && finder.evaluate().isEmpty; i++) {
      final position = tester.state<ScrollableState>(lists.first).position;
      position.jumpTo(position.pixels + 300);
      await tester.pump();
    }
    await tester.ensureVisible(finder.last);
    await tester.pump();
    await tester.tap(finder.last);
    await settle(tester);
  }

  /// Opens the app with data on every core screen, 390 px wide.
  Future<void> start(WidgetTester tester, {double scale = 2}) async {
    reported.clear();
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      reported.add(details.toString(minLevel: DiagnosticLevel.info));
      previous?.call(details);
    };
    addTearDown(() => FlutterError.onError = previous);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final store = temporaryStore();
    await tester.runAsync(() async {
      final db = await store.open();
      final fx = await Fixture.create(db, profile: true);
      final savings = await AccountService(db).create(
        name: 'Emergency savings account',
        type: AccountType.savings,
        openingBalanceCentavos: 0,
      );
      final txns = TransactionService(db);
      await txns.create(fx.expense(amount: 90000, payee: 'Weekly groceries'));
      await txns.create(
        TxnDraft(
          kind: CategoryKind.income,
          amountCentavos: 2500000,
          accountId: fx.wallet,
          categoryId: fx.category('salary'),
          occurredAt: DateTime.now(),
        ),
      );
      final budgets = BudgetService(db);
      await budgets.create(
        categoryId: fx.category('food'),
        type: PeriodType.monthly,
        limitCentavos: 50000,
      );
      await budgets.create(
        categoryId: null,
        type: PeriodType.monthly,
        limitCentavos: 3000000,
      );
      await GoalService(db).create(
        name: 'A very long goal name for the family holiday fund',
        targetCentavos: 12345600,
        targetDate: DateTime.now().add(const Duration(days: 200)),
        linkedAccountId: savings,
      );
      await db.close();
    });
    await tester.pumpWidget(
      PennyWiseApp(
        store: store,
        overrides: [
          notificationServiceProvider.overrideWithValue(FakeNotifications()),
        ],
      ),
    );
    await settle(tester);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await settle(tester);
  }

  /// Scrolls a screen top to bottom so every row is laid out.
  Future<void> scrollThrough(WidgetTester tester) async {
    final list = find.byType(Scrollable);
    if (list.evaluate().isEmpty) return;
    for (var i = 0; i < 6; i++) {
      final position = tester.state<ScrollableState>(list.first).position;
      position.jumpTo(position.pixels + 500);
      await tester.pump();
    }
    expect(tester.takeException(), isNull, reason: reported.join("\n"));
  }

  Future<void> back(WidgetTester tester) async {
    final list = find.byType(Scrollable);
    if (list.evaluate().isNotEmpty) {
      tester.state<ScrollableState>(list.first).position.jumpTo(0);
      await tester.pump();
    }
    await tap(tester, find.byTooltip('Back'));
  }

  testWidgets('dashboard and its chart screens fit at scale 2.0', (
    tester,
  ) async {
    await start(tester);
    await scrollThrough(tester);
    await tap(tester, find.text('Spending by category'));
    await scrollThrough(tester);
    await back(tester);
    await tap(tester, find.text('Income vs expenses'));
    await scrollThrough(tester);
    await close(tester);
  });

  testWidgets('add transaction fits at scale 2.0 in every mode', (
    tester,
  ) async {
    await start(tester);
    await tap(tester, find.byTooltip('Add transaction'));
    await scrollThrough(tester);
    await tap(tester, find.text('Income'));
    await scrollThrough(tester);
    await tap(tester, find.text('Transfer'));
    await scrollThrough(tester);
    await tap(tester, find.text('Expense'));
    await tap(tester, find.byType(SwitchListTile));
    await scrollThrough(tester);
    await close(tester);
  });

  testWidgets('budgets and their forms fit at scale 2.0', (tester) async {
    await start(tester);
    await tap(tester, find.byTooltip('Budgets'));
    await scrollThrough(tester);
    await tap(tester, find.text('New budget'));
    await tap(tester, find.text('Custom'));
    await scrollThrough(tester);
    await back(tester);
    await tap(tester, find.textContaining('Food').last);
    await scrollThrough(tester);
    await close(tester);
  });

  testWidgets('goals and their forms fit at scale 2.0', (tester) async {
    await start(tester);
    await tap(tester, find.byTooltip('Goals'));
    await scrollThrough(tester);
    await tap(tester, find.textContaining('A very long goal'));
    await scrollThrough(tester);
    await tap(tester, find.text('Contribute'));
    await scrollThrough(tester);
    await back(tester);
    await tap(tester, find.text('Edit'));
    await scrollThrough(tester);
    await close(tester);
  });

  test('theme text colours pass 4.5:1 in both themes', () {
    double lum(Color c) {
      double ch(double v) => v <= 0.03928
          ? v / 12.92
          : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
      return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
    }

    double ratio(Color a, Color b) {
      final x = lum(a), y = lum(b);
      return (x > y ? x + 0.05 : y + 0.05) / (x > y ? y + 0.05 : x + 0.05);
    }

    for (final p in [PwPalette.dark, PwPalette.light]) {
      // Content starts below the status bar: where the gradient is still
      // near its second stop; panels are tested over every stop.
      final bare = Color.lerp(p.background[0], p.background[1], 0.58)!;
      for (final bg in [bare, p.background[1], ...p.background.skip(2)]) {
        for (final c in [
          p.ink,
          p.dim,
          p.muted,
          p.faded,
          p.accent,
          p.up,
          p.over,
          p.warn,
        ]) {
          expect(ratio(c, bg), greaterThanOrEqualTo(4.5));
        }
      }
    }
    // Dark text sits on the lime of selected states and the main button.
    for (final c in pwActiveGradient.colors) {
      expect(ratio(PwPalette.dark.onAccent, c), greaterThanOrEqualTo(4.5));
      expect(ratio(PwPalette.light.onAccent, c), greaterThanOrEqualTo(4.5));
    }
  });

  testWidgets('controls carry labels, charts a summary, cues are text', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await start(tester, scale: 1);
    SemanticsData nav(String label) =>
        tester.getSemantics(find.bySemanticsLabel(label)).getSemanticsData();
    expect(nav('Home').flagsCollection.isSelected, Tristate.isTrue);
    expect(nav('Home').flagsCollection.isButton, isTrue);
    expect(nav('Budgets').flagsCollection.isSelected, Tristate.isFalse);
    // Dashboard: amounts are announced with their label.
    expect(find.bySemanticsLabel(RegExp(r'^Income')), findsWidgets);
    // Charts.
    await tap(tester, find.text('Spending by category'));
    expect(find.bySemanticsLabel(RegExp(r'Food.*%')), findsWidgets);
    await back(tester);
    await tap(tester, find.text('Income vs expenses'));
    expect(
      find.bySemanticsLabel(RegExp(r'income', caseSensitive: false)),
      findsWidgets,
    );
    await back(tester);
    // Keypad: the decimal point is named, not read as "dot".
    await tap(tester, find.byTooltip('Add transaction'));
    expect(find.bySemanticsLabel('Decimal point'), findsOneWidget);
    expect(find.bySemanticsLabel('Delete digit'), findsOneWidget);
    await back(tester);
    // Exceeded budget: a text cue, not only red.
    await tap(tester, find.byTooltip('Budgets'));
    expect(find.text('Over budget'), findsWidgets);
    await close(tester);
    handle.dispose();
  });
}
