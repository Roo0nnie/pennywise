import 'package:drift/drift.dart';

import '../data/database.dart';
import '../domain/insights.dart';
import 'budget_service.dart';
import 'transaction_service.dart';

export '../domain/insights.dart';

/// Income and expenses of one bucket of the trend chart.
class TrendBucket {
  const TrendBucket(this.period, this.incomeCentavos, this.expenseCentavos);

  final Period period;
  final int incomeCentavos;
  final int expenseCentavos;
}

/// Savings rate and projection of one period. Rates are null without income.
class SavingsSummary {
  const SavingsSummary({
    required this.period,
    required this.totals,
    required this.ratePercent,
    required this.previousRatePercent,
    required this.projectedExpenseCentavos,
  });

  final Period period;
  final PeriodTotals totals;
  final int? ratePercent;
  final int? previousRatePercent;

  /// Null when [period] is not running now.
  final int? projectedExpenseCentavos;

  /// Percentage points against the period before, when both are known.
  int? get changePoints => savingsRateChange(ratePercent, previousRatePercent);
}

/// Read-only aggregates for the dashboard and the chart screens. It writes
/// nothing, so no table gains a second owner.
class InsightsService {
  InsightsService(this.db);

  final AppDatabase db;

  Future<PeriodResolver> resolver() => BudgetService(db).resolver();

  static int _stamp(DateTime day) => day.toUtc().millisecondsSinceEpoch;

  /// Runs [query] now and again after every change it depends on.
  Stream<T> watching<T>(Future<T> Function() query) => db
      .customSelect(
        'SELECT 1',
        readsFrom: {
          db.txns,
          db.txnSplits,
          db.categories,
          db.budgets,
          db.appSettings,
        },
      )
      .watch()
      .asyncMap((_) => query());

  /// Expense per category in [period], largest first. A split counts by its
  /// lines, a subcategory counts under its parent, and transfers and
  /// adjustments never count.
  Future<List<CategorySpend>> spendByCategory(Period period) async {
    const inPeriod =
        "t.type = 'expense' AND t.occurred_at >= ?1 AND t.occurred_at < ?2";
    final rows = await db
        .customSelect(
          'SELECT g.id AS id, g.name AS name, g.color AS color, '
          'g.icon AS icon, SUM(x.amount) AS total FROM ('
          'SELECT t.category_id AS cid, t.amount_centavos AS amount '
          'FROM txn t WHERE $inPeriod AND t.category_id IS NOT NULL '
          'UNION ALL '
          'SELECT s.category_id, s.amount_centavos FROM txn_split s '
          'JOIN txn t ON t.id = s.txn_id WHERE $inPeriod'
          ') x JOIN category c ON c.id = x.cid '
          'JOIN category g ON g.id = COALESCE(c.parent_id, c.id) '
          'GROUP BY g.id ORDER BY total DESC, g.id',
          variables: [
            Variable<int>(_stamp(period.start)),
            Variable<int>(_stamp(period.endExclusive)),
          ],
          readsFrom: {db.txns, db.txnSplits, db.categories},
        )
        .get();
    return [
      for (final row in rows)
        CategorySpend(
          categoryId: row.read<int>('id'),
          name: row.read<String>('name'),
          centavos: row.read<int>('total'),
          color: row.read<int>('color'),
          icon: row.read<String>('icon'),
        ),
    ];
  }

  /// Income and expenses of one period. Transfers and adjustments are left
  /// out.
  Future<PeriodTotals> totals(Period period) async {
    final row = await db
        .customSelect(
          'SELECT '
          "COALESCE(SUM(CASE type WHEN 'income' THEN amount_centavos END), 0) "
          'AS income, '
          "COALESCE(SUM(CASE type WHEN 'expense' THEN amount_centavos END), 0) "
          'AS expense FROM txn WHERE occurred_at >= ? AND occurred_at < ?',
          variables: [
            Variable<int>(_stamp(period.start)),
            Variable<int>(_stamp(period.endExclusive)),
          ],
          readsFrom: {db.txns},
        )
        .getSingle();
    return PeriodTotals(
      incomeCentavos: row.read<int>('income'),
      expenseCentavos: row.read<int>('expense'),
    );
  }

  /// One grouped query for every bucket. A bucket without transactions comes
  /// back as zeros.
  Future<List<TrendBucket>> trend(List<Period> buckets) async {
    if (buckets.isEmpty) return const [];
    final rows = await db
        .customSelect(
          'WITH b(i, s, e) AS (VALUES '
          '${List.filled(buckets.length, '(?, ?, ?)').join(', ')}) '
          'SELECT b.i AS i, '
          "COALESCE(SUM(CASE t.type WHEN 'income' THEN t.amount_centavos END), "
          '0) AS income, '
          "COALESCE(SUM(CASE t.type WHEN 'expense' THEN t.amount_centavos END), "
          '0) AS expense '
          'FROM b LEFT JOIN txn t '
          'ON t.occurred_at >= b.s AND t.occurred_at < b.e '
          'GROUP BY b.i ORDER BY b.i',
          variables: [
            for (final (i, period) in buckets.indexed) ...[
              Variable<int>(i),
              Variable<int>(_stamp(period.start)),
              Variable<int>(_stamp(period.endExclusive)),
            ],
          ],
          readsFrom: {db.txns},
        )
        .get();
    return [
      for (final row in rows)
        TrendBucket(
          buckets[row.read<int>('i')],
          row.read<int>('income'),
          row.read<int>('expense'),
        ),
    ];
  }

  /// Savings rate of the current month, or of the one before when
  /// [previous] is set, with the comparison and the month-end projection.
  Future<SavingsSummary> savings({bool previous = false}) async {
    final resolver = await this.resolver();
    final today = dayOf(db.now());
    final current = resolver.month(today);
    final period = previous
        ? resolver.previous(PeriodType.monthly, current)
        : current;
    final before = resolver.previous(PeriodType.monthly, period);
    final totals = await this.totals(period);
    final beforeTotals = await this.totals(before);
    return SavingsSummary(
      period: period,
      totals: totals,
      ratePercent: savingsRatePercent(
        income: totals.incomeCentavos,
        expense: totals.expenseCentavos,
      ),
      previousRatePercent: savingsRatePercent(
        income: beforeTotals.incomeCentavos,
        expense: beforeTotals.expenseCentavos,
      ),
      projectedExpenseCentavos: projectedSpend(
        spent: totals.expenseCentavos,
        period: period,
        today: today,
      ),
    );
  }

  /// The top insights for the current month. Spending so far is compared
  /// with the same number of days at the start of the previous month, so the
  /// first days of a month do not look like a drop.
  Future<List<Insight>> insights() async {
    final resolver = await this.resolver();
    final today = dayOf(db.now());
    final current = resolver.month(today);
    final before = resolver.previous(PeriodType.monthly, current);
    final elapsed = Period(current.start, today).days;
    final end = DateTime(
      before.start.year,
      before.start.month,
      before.start.day + elapsed - 1,
    );
    final comparable = Period(
      before.start,
      end.isAfter(before.end) ? before.end : end,
    );
    final budgets = await BudgetService(db).progress(activeOn: today);
    return rankInsights(
      InsightInput(
        current: await spendByCategory(Period(current.start, today)),
        previous: await spendByCategory(comparable),
        budgets: [
          for (final budget in budgets)
            BudgetSnapshot(
              budgetId: budget.row.id,
              name: budget.categoryName,
              spentCentavos: budget.spentCentavos,
              limitCentavos: budget.limitCentavos,
              projectedCentavos: projectedSpend(
                spent: budget.spentCentavos,
                period: budget.period,
                today: today,
              ),
            ),
        ],
      ),
    );
  }
}

/// The budgets worth showing on Home, from the progress of [all] on [today]:
/// the overall budget when there is one, then the others that are near or
/// over their limit; without an overall budget, the three closest to theirs.
/// It reuses the progress the Budgets screen shows, so the numbers agree.
List<BudgetProgress> dashboardBudgets(
  List<BudgetProgress> all,
  DateTime today, {
  int limit = 3,
}) {
  final running =
      [
        for (final budget in all)
          if (budget.period.contains(today) && budget.limitCentavos > 0) budget,
      ]..sort((a, b) {
        final byPercent = b.percent.compareTo(a.percent);
        return byPercent != 0 ? byPercent : a.row.id.compareTo(b.row.id);
      });
  final overall = running.where((b) => b.row.categoryId == null).firstOrNull;
  final others = [
    for (final budget in running)
      if (budget != overall) budget,
  ];
  if (overall == null) return others.take(limit).toList();
  return [
    overall,
    ...others
        .where((b) => b.isOver || b.percent >= b.row.warnPct)
        .take(limit - 1),
  ];
}
