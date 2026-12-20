/// Pure calculations behind the dashboard insights (IN-5, IN-6). They take
/// aggregates and return values, so the same data always gives the same
/// result and nothing here touches the database.
library;

import 'period.dart';

/// Thresholds of the rule-based insights.
abstract final class InsightConfig {
  /// A category must move by at least this many percent to be mentioned.
  static const changePercent = 20;

  /// And one of the two periods must reach this many centavos (₱500).
  static const minCategoryCentavos = 50000;

  /// How many insights the dashboard shows.
  static const maxShown = 3;
}

/// Expense total of one category, subcategories rolled into their parent.
class CategorySpend {
  const CategorySpend({
    required this.categoryId,
    required this.name,
    required this.centavos,
    this.color = 0xFF5CC2FF,
    this.icon = '',
  });

  final int categoryId;
  final String name;
  final int centavos;

  /// ARGB, as stored on the category.
  final int color;
  final String icon;
}

/// (income − expenses) ÷ income in whole percent, or null without income.
int? savingsRatePercent({required int income, required int expense}) =>
    income <= 0 ? null : ((income - expense) * 100 / income).round();

/// Percentage points between two rates, or null when either is unknown.
int? savingsRateChange(int? current, int? previous) =>
    current == null || previous == null ? null : current - previous;

/// Average daily spend up to [today], times the days of [period]. Null unless
/// [today] is inside [period]: a finished or future period has no projection.
int? projectedSpend({
  required int spent,
  required Period period,
  required DateTime today,
}) {
  final day = dayOf(today);
  if (day.isBefore(period.start) || day.isAfter(period.end)) return null;
  final elapsed = Period(period.start, day).days;
  // spent × days ÷ elapsed, rounded half up, in integers.
  return (spent * period.days * 2 + elapsed) ~/ (2 * elapsed);
}

/// One running budget, as the rules see it.
class BudgetSnapshot {
  const BudgetSnapshot({
    required this.budgetId,
    required this.name,
    required this.spentCentavos,
    required this.limitCentavos,
    required this.projectedCentavos,
  });

  final int budgetId;

  /// Null for the overall budget.
  final String? name;
  final int spentCentavos;
  final int limitCentavos;

  /// Null when the budget period is not running.
  final int? projectedCentavos;
}

class InsightInput {
  const InsightInput({
    required this.current,
    required this.previous,
    required this.budgets,
  });

  /// Spending so far in the current period.
  final List<CategorySpend> current;

  /// Spending in the same number of days at the start of the previous period.
  final List<CategorySpend> previous;
  final List<BudgetSnapshot> budgets;
}

sealed class Insight {
  const Insight();

  /// Centavos that the insight is about. Larger comes first.
  int get significance;

  /// Stable, so equal significance still ranks the same way every time.
  String get key;
}

class CategoryChange extends Insight {
  const CategoryChange({
    required this.categoryId,
    required this.name,
    required this.percent,
    required this.currentCentavos,
    required this.previousCentavos,
  });

  final int categoryId;
  final String name;

  /// Signed: negative when spending fell.
  final int percent;
  final int currentCentavos;
  final int previousCentavos;

  @override
  int get significance => (currentCentavos - previousCentavos).abs();

  @override
  String get key => 'category:$categoryId';
}

class BudgetOverrun extends Insight {
  const BudgetOverrun({
    required this.budgetId,
    required this.name,
    required this.overrunCentavos,
  });

  final int budgetId;
  final String? name;
  final int overrunCentavos;

  @override
  int get significance => overrunCentavos;

  @override
  String get key => 'budget:$budgetId';
}

abstract interface class InsightRule {
  List<Insight> evaluate(InsightInput input);
}

/// "Food is 25% higher than at this point last month."
class CategoryChangeRule implements InsightRule {
  const CategoryChangeRule();

  @override
  List<Insight> evaluate(InsightInput input) {
    final before = {for (final c in input.previous) c.categoryId: c.centavos};
    return [
      for (final spend in input.current)
        if (_change(spend.centavos, before[spend.categoryId] ?? 0)
            case final percent?)
          CategoryChange(
            categoryId: spend.categoryId,
            name: spend.name,
            percent: percent,
            currentCentavos: spend.centavos,
            previousCentavos: before[spend.categoryId]!,
          ),
    ];
  }

  /// The signed percentage, or null when the change is too small, the amounts
  /// are too small, or there is nothing to compare with.
  static int? _change(int now, int then) {
    if (then <= 0) return null;
    if (now < InsightConfig.minCategoryCentavos &&
        then < InsightConfig.minCategoryCentavos) {
      return null;
    }
    if ((now - then).abs() * 100 < then * InsightConfig.changePercent) {
      return null;
    }
    return ((now - then) * 100 / then).round();
  }
}

/// "Groceries is on track to go ₱1,200.00 over its budget."
class BudgetOverrunRule implements InsightRule {
  const BudgetOverrunRule();

  @override
  List<Insight> evaluate(InsightInput input) => [
    for (final budget in input.budgets)
      if (budget.projectedCentavos case final projected?)
        if (projected > budget.limitCentavos)
          BudgetOverrun(
            budgetId: budget.budgetId,
            name: budget.name,
            overrunCentavos: projected - budget.limitCentavos,
          ),
  ];
}

const defaultInsightRules = <InsightRule>[
  CategoryChangeRule(),
  BudgetOverrunRule(),
];

/// The most significant [limit] insights of all rules, in a fixed order.
List<Insight> rankInsights(
  InsightInput input, {
  List<InsightRule> rules = defaultInsightRules,
  int limit = InsightConfig.maxShown,
}) {
  final all = [for (final rule in rules) ...rule.evaluate(input)]
    ..sort((a, b) {
      final bySize = b.significance.compareTo(a.significance);
      return bySize != 0 ? bySize : a.key.compareTo(b.key);
    });
  return all.take(limit).toList();
}

/// What the trend chart buckets by.
enum TrendRange { sixMonths, twelveMonths, eightWeeks }

/// The consecutive periods of [range], oldest first, ending with the one that
/// contains [today]. Months follow the month start day of [resolver].
List<Period> trendPeriods(
  PeriodResolver resolver,
  TrendRange range,
  DateTime today,
) {
  final (type, count) = switch (range) {
    TrendRange.sixMonths => (PeriodType.monthly, 6),
    TrendRange.twelveMonths => (PeriodType.monthly, 12),
    TrendRange.eightWeeks => (PeriodType.weekly, 8),
  };
  var period = resolver.containing(type, dayOf(today));
  final periods = [period];
  while (periods.length < count) {
    period = resolver.previous(type, period);
    periods.add(period);
  }
  return periods.reversed.toList();
}
