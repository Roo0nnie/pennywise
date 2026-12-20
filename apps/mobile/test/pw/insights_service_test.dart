import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/application/budget_service.dart';
import 'package:mobile/application/category_service.dart';
import 'package:mobile/application/insights_service.dart';
import 'package:mobile/application/settings_service.dart';
import 'package:mobile/application/transaction_service.dart';
import 'package:mobile/data/database.dart';
import 'package:mobile/data/database_store.dart';

import 'support.dart';

void main() {
  late DatabaseStore store;
  late AppDatabase db;
  late Fixture fx;
  late TransactionService txns;
  late InsightsService insights;
  late DateTime clock;

  setUp(() async {
    clock = DateTime(2026, 12, 20, 12);
    final temporary = temporaryStore();
    store = DatabaseStore(
      file: temporary.file,
      keys: temporary.keys,
      build: (e) => AppDatabase(e, now: () => clock),
    );
    db = await store.open();
    fx = await Fixture.create(db);
    txns = TransactionService(db);
    insights = InsightsService(db);
  });

  tearDown(() async {
    await db.close();
    await store.erase();
  });

  final december = Period(DateTime(2026, 12, 1), DateTime(2026, 12, 31));

  Future<int> income(int amount, DateTime at) => txns.create(
    TxnDraft(
      kind: CategoryKind.income,
      amountCentavos: amount,
      accountId: fx.wallet,
      categoryId: fx.category('salary'),
      occurredAt: at,
    ),
  );

  group('spend by category', () {
    test(
      'groups expenses, counts split lines and rolls up subcategories',
      () async {
        final fruit = await CategoryService(db).create(
          name: 'Fruit',
          kind: CategoryKind.expense,
          color: 0xFF00FF00,
          icon: 'food',
          parentId: fx.category('food'),
        );
        await txns.create(fx.expense(amount: 10000, slug: 'food', at: clock));
        await txns.create(
          TxnDraft(
            kind: CategoryKind.expense,
            amountCentavos: 5000,
            accountId: fx.wallet,
            categoryId: fruit,
            occurredAt: clock,
          ),
        );
        await txns.create(
          fx.expense(
            amount: 9000,
            at: clock,
            splits: [
              SplitLine(fx.category('transport'), 6000),
              SplitLine(fx.category('food'), 3000),
            ],
          ),
        );
        final spend = await insights.spendByCategory(december);
        expect([for (final c in spend) c.name], ['Food', 'Transport']);
        expect(
          spend[0].centavos,
          18000,
        ); // 10,000 + 5,000 (sub) + 3,000 (split)
        expect(spend[1].centavos, 6000);
        expect(spend.fold(0, (sum, c) => sum + c.centavos), 24000);
      },
    );

    test(
      'leaves out income, transfers, adjustments and other periods',
      () async {
        await income(500000, clock);
        final bank = await fx.bank();
        await txns.createTransfer(
          TransferDraft(
            fromAccountId: fx.wallet,
            toAccountId: bank,
            amountCentavos: 3000,
            occurredAt: clock,
          ),
        );
        await txns.create(
          fx.expense(amount: 7000, at: DateTime(2026, 11, 30, 23)),
        );
        await txns.create(
          fx.expense(amount: 1200, at: DateTime(2026, 12, 31, 23)),
        );
        final spend = await insights.spendByCategory(december);
        expect(spend.single.centavos, 1200);
        expect(
          await insights.spendByCategory(
            Period(DateTime(2026, 5, 1), DateTime(2026, 5, 31)),
          ),
          isEmpty,
        );
      },
    );
  });

  group('trend', () {
    test(
      'has one bucket per period and zeros where nothing happened',
      () async {
        await income(100000, DateTime(2026, 12, 2));
        await txns.create(fx.expense(amount: 4000, at: DateTime(2026, 12, 5)));
        await txns.create(fx.expense(amount: 2500, at: DateTime(2026, 10, 5)));
        final periods = trendPeriods(
          const PeriodResolver(),
          TrendRange.sixMonths,
          clock,
        );
        final buckets = await insights.trend(periods);
        expect(buckets, hasLength(6));
        expect(
          [for (final b in buckets) b.incomeCentavos],
          [
            0, 0, 0, 0, 0, 100000, //
          ],
        );
        expect(
          [for (final b in buckets) b.expenseCentavos],
          [
            0, 0, 0, 2500, 0, 4000, //
          ],
        );
        expect(buckets.first.period, periods.first);
      },
    );

    test('buckets follow the month start day', () async {
      await SettingsService(db).setMonthStartDay(15);
      // 14 Dec belongs to the cycle that began on 15 Nov.
      await txns.create(fx.expense(amount: 1000, at: DateTime(2026, 12, 14)));
      await txns.create(fx.expense(amount: 2000, at: DateTime(2026, 12, 15)));
      final resolver = await insights.resolver();
      final buckets = await insights.trend(
        trendPeriods(resolver, TrendRange.sixMonths, DateTime(2026, 12, 20)),
      );
      expect(buckets.last.period.start, DateTime(2026, 12, 15));
      expect(buckets.last.expenseCentavos, 2000);
      expect(buckets[buckets.length - 2].expenseCentavos, 1000);
    });

    test('excludes transfers and an empty list gives nothing', () async {
      final bank = await fx.bank();
      await txns.createTransfer(
        TransferDraft(
          fromAccountId: fx.wallet,
          toAccountId: bank,
          amountCentavos: 3000,
          occurredAt: clock,
        ),
      );
      final buckets = await insights.trend([december]);
      expect(buckets.single.incomeCentavos, 0);
      expect(buckets.single.expenseCentavos, 0);
      expect(await insights.trend(const []), isEmpty);
    });
  });

  group('savings', () {
    test('rate, change and projection of the running month', () async {
      await income(100000, DateTime(2026, 12, 1));
      await txns.create(fx.expense(amount: 40000, at: DateTime(2026, 12, 2)));
      await income(100000, DateTime(2026, 11, 1));
      await txns.create(fx.expense(amount: 80000, at: DateTime(2026, 11, 2)));
      final summary = await insights.savings();
      expect(summary.ratePercent, 60);
      expect(summary.previousRatePercent, 20);
      expect(summary.changePoints, 40);
      // 20 days elapsed: 40,000 × 31 ÷ 20.
      expect(summary.projectedExpenseCentavos, 62000);
    });

    test(
      'shows nothing for a rate without income, and hides a past projection',
      () async {
        await txns.create(fx.expense(amount: 40000, at: DateTime(2026, 11, 2)));
        final current = await insights.savings();
        expect(current.ratePercent, isNull);
        final previous = await insights.savings(previous: true);
        expect(previous.ratePercent, isNull);
        expect(previous.projectedExpenseCentavos, isNull);
        expect(previous.totals.expenseCentavos, 40000);
      },
    );
  });

  group('insights', () {
    test(
      'compares with the same days of last month, not the whole month',
      () async {
        // Spending in the first 20 days: 12,000 now against 8,000 then. The rest
        // of November must not count.
        await txns.create(
          fx.expense(amount: 120000, at: DateTime(2026, 12, 3)),
        );
        await txns.create(fx.expense(amount: 80000, at: DateTime(2026, 11, 3)));
        await txns.create(
          fx.expense(amount: 400000, at: DateTime(2026, 11, 25)),
        );
        final found = await insights.insights();
        final change = found.whereType<CategoryChange>().single;
        expect(change.name, 'Food');
        expect(change.percent, 50);
      },
    );

    test('states the projected overrun of a budget', () async {
      await BudgetService(db).create(
        categoryId: fx.category('food'),
        type: PeriodType.monthly,
        limitCentavos: 100000,
        warnPct: 80,
        rollover: false,
      );
      // 60,000 in 20 days projects to 93,000: inside the limit.
      await txns.create(fx.expense(amount: 60000, at: DateTime(2026, 12, 4)));
      expect((await insights.insights()).whereType<BudgetOverrun>(), isEmpty);
      // 80,000 in 20 days projects to 124,000: 24,000 over.
      await txns.create(fx.expense(amount: 20000, at: DateTime(2026, 12, 5)));
      final over = (await insights.insights())
          .whereType<BudgetOverrun>()
          .single;
      expect(over.overrunCentavos, 24000);
      expect(over.name, 'Food');
    });

    test('gives the same answer twice', () async {
      await txns.create(fx.expense(amount: 120000, at: DateTime(2026, 12, 3)));
      await txns.create(fx.expense(amount: 80000, at: DateTime(2026, 11, 3)));
      final a = await insights.insights();
      final b = await insights.insights();
      expect([for (final i in a) i.key], [for (final i in b) i.key]);
    });
  });

  group('budgets on the dashboard', () {
    Future<List<BudgetProgress>> setUpBudgets() async {
      final budgets = BudgetService(db);
      Future<void> make(String? slug, int limit) => budgets.create(
        categoryId: slug == null ? null : fx.category(slug),
        type: PeriodType.monthly,
        limitCentavos: limit,
        warnPct: 80,
        rollover: false,
      );
      await make('food', 10000);
      await make('transport', 10000);
      await make('health', 10000);
      await make('rent', 10000);
      await txns.create(fx.expense(amount: 12000, slug: 'food', at: clock));
      await txns.create(fx.expense(amount: 9000, slug: 'transport', at: clock));
      await txns.create(fx.expense(amount: 1000, slug: 'health', at: clock));
      return budgets.progress();
    }

    test('without an overall budget: the three nearest their limit', () async {
      final rows = dashboardBudgets(await setUpBudgets(), clock);
      expect(
        [for (final r in rows) r.categoryName],
        ['Food', 'Transport', 'Health'],
      );
      expect(rows.first.isOver, isTrue);
    });

    test(
      'with an overall budget: it comes first, then only the near ones',
      () async {
        final all = await setUpBudgets();
        await BudgetService(db).create(
          categoryId: null,
          type: PeriodType.monthly,
          limitCentavos: 500000,
          warnPct: 80,
          rollover: false,
        );
        final rows = dashboardBudgets(
          await BudgetService(db).progress(),
          clock,
        );
        expect(rows.first.categoryName, isNull);
        // Health (10%) and Rent (0%) are far from their limit.
        expect(
          [for (final r in rows.skip(1)) r.categoryName],
          ['Food', 'Transport'],
        );
        expect(all, isNotEmpty);
      },
    );

    test('ignores budgets whose period is not running', () async {
      final all = await setUpBudgets();
      expect(dashboardBudgets(all, DateTime(2027, 3, 1)), isEmpty);
    });
  });

  test('only reads: no audit entry and no row is added', () async {
    await txns.create(fx.expense(at: clock));
    final audit = (await db.select(db.auditLogs).get()).length;
    final rows = (await db.select(db.txns).get()).length;
    await insights.spendByCategory(december);
    await insights.savings();
    await insights.insights();
    await insights.trend([december]);
    expect((await db.select(db.auditLogs).get()).length, audit);
    expect((await db.select(db.txns).get()).length, rows);
  });
}
