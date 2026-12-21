import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/domain/insights.dart';
import 'package:mobile/domain/period.dart';

void main() {
  group('savings rate', () {
    test('is net over income in whole percent', () {
      expect(savingsRatePercent(income: 100000, expense: 75000), 25);
      expect(savingsRatePercent(income: 100000, expense: 130000), -30);
      expect(savingsRatePercent(income: 3, expense: 1), 67);
    });

    test('is unknown without income', () {
      expect(savingsRatePercent(income: 0, expense: 5000), isNull);
      expect(savingsRatePercent(income: 0, expense: 0), isNull);
    });

    test('change is in points, and unknown if either side is', () {
      expect(savingsRateChange(30, 25), 5);
      expect(savingsRateChange(10, 25), -15);
      expect(savingsRateChange(null, 25), isNull);
      expect(savingsRateChange(10, null), isNull);
    });
  });

  group('projection', () {
    final december = Period(DateTime(2026, 12, 1), DateTime(2026, 12, 31));

    test('is average daily spend so far times the days of the period', () {
      // 10 days elapsed, 31 in the period: 5,000 × 31 ÷ 10.
      expect(
        projectedSpend(
          spent: 5000,
          period: december,
          today: DateTime(2026, 12, 10, 18),
        ),
        15500,
      );
      expect(
        projectedSpend(
          spent: 100,
          period: december,
          today: DateTime(2026, 12, 3),
        ),
        1033, // 3100 ÷ 3 = 1033.33
      );
    });

    test('on the last day it equals the spend', () {
      expect(
        projectedSpend(
          spent: 777,
          period: december,
          today: DateTime(2026, 12, 31),
        ),
        777,
      );
    });

    test('is hidden for a finished or a future period', () {
      expect(
        projectedSpend(
          spent: 5000,
          period: december,
          today: DateTime(2027, 1, 1),
        ),
        isNull,
      );
      expect(
        projectedSpend(
          spent: 5000,
          period: december,
          today: DateTime(2026, 11, 30),
        ),
        isNull,
      );
    });
  });

  group('insight rules', () {
    CategorySpend spend(int id, String name, int centavos) =>
        CategorySpend(categoryId: id, name: name, centavos: centavos);

    InsightInput input({
      List<CategorySpend> current = const [],
      List<CategorySpend> previous = const [],
      List<BudgetSnapshot> budgets = const [],
    }) => InsightInput(current: current, previous: previous, budgets: budgets);

    test('a category up 25% states the percentage', () {
      final found = const CategoryChangeRule().evaluate(
        input(
          current: [spend(1, 'Food', 125000)],
          previous: [spend(1, 'Food', 100000)],
        ),
      );
      final change = found.single as CategoryChange;
      expect(change.percent, 25);
      expect(change.name, 'Food');
    });

    test('a fall of 20% or more is reported as negative', () {
      final change =
          const CategoryChangeRule()
                  .evaluate(
                    input(
                      current: [spend(1, 'Food', 80000)],
                      previous: [spend(1, 'Food', 100000)],
                    ),
                  )
                  .single
              as CategoryChange;
      expect(change.percent, -20);
    });

    test('under 20% is not reported', () {
      expect(
        const CategoryChangeRule().evaluate(
          input(
            current: [spend(1, 'Food', 119900)],
            previous: [spend(1, 'Food', 100000)],
          ),
        ),
        isEmpty,
      );
    });

    test('small amounts and missing history are not reported', () {
      final rule = const CategoryChangeRule();
      // ₱300 to ₱400 is +33% but below the ₱500 minimum.
      expect(
        rule.evaluate(
          input(
            current: [spend(1, 'Food', 40000)],
            previous: [spend(1, 'Food', 30000)],
          ),
        ),
        isEmpty,
      );
      // Nothing last month: no percentage exists.
      expect(
        rule.evaluate(input(current: [spend(1, 'Food', 900000)])),
        isEmpty,
      );
    });

    test('a budget projected over its limit states the overrun', () {
      final found = const BudgetOverrunRule().evaluate(
        input(
          budgets: const [
            BudgetSnapshot(
              budgetId: 4,
              name: 'Food',
              spentCentavos: 60000,
              limitCentavos: 100000,
              projectedCentavos: 120000,
            ),
            BudgetSnapshot(
              budgetId: 5,
              name: 'Fun',
              spentCentavos: 1000,
              limitCentavos: 100000,
              projectedCentavos: 100000,
            ),
            BudgetSnapshot(
              budgetId: 6,
              name: 'Past',
              spentCentavos: 500000,
              limitCentavos: 100000,
              projectedCentavos: null,
            ),
          ],
        ),
      );
      expect((found.single as BudgetOverrun).overrunCentavos, 20000);
    });

    test('the top three by significance, the same on every run', () {
      final data = input(
        current: [
          spend(1, 'A', 150000),
          spend(2, 'B', 300000),
          spend(3, 'C', 90000),
        ],
        previous: [
          spend(1, 'A', 100000), // +50,000
          spend(2, 'B', 200000), // +100,000
          spend(3, 'C', 60000), // +30,000
        ],
        budgets: const [
          BudgetSnapshot(
            budgetId: 9,
            name: null,
            spentCentavos: 1,
            limitCentavos: 100000,
            projectedCentavos: 140000, // 40,000 over
          ),
        ],
      );
      final first = rankInsights(data);
      final second = rankInsights(data);
      expect(
        [for (final i in first) i.key],
        ['category:2', 'category:1', 'budget:9'],
      );
      expect([for (final i in second) i.key], [for (final i in first) i.key]);
    });

    test('equal significance falls back to the key', () {
      final data = input(
        current: [spend(2, 'B', 150000), spend(1, 'A', 150000)],
        previous: [spend(2, 'B', 100000), spend(1, 'A', 100000)],
      );
      expect(
        [for (final i in rankInsights(data)) i.key],
        ['category:1', 'category:2'],
      );
    });
  });

  group('trend periods', () {
    test('six months end with the current one, oldest first', () {
      final periods = trendPeriods(
        const PeriodResolver(),
        TrendRange.sixMonths,
        DateTime(2026, 12, 20),
      );
      expect(periods, hasLength(6));
      expect(
        periods.first,
        Period(DateTime(2026, 7, 1), DateTime(2026, 7, 31)),
      );
      expect(
        periods.last,
        Period(DateTime(2026, 12, 1), DateTime(2026, 12, 31)),
      );
    });

    test('follow the month start day', () {
      final periods = trendPeriods(
        const PeriodResolver(monthStartDay: 15),
        TrendRange.twelveMonths,
        DateTime(2026, 12, 10),
      );
      expect(periods, hasLength(12));
      expect(
        periods.last,
        Period(DateTime(2026, 11, 15), DateTime(2026, 12, 14)),
      );
      for (var i = 1; i < periods.length; i++) {
        expect(periods[i].start, periods[i - 1].endExclusive);
      }
    });

    test('weeks follow the first day of the week', () {
      final periods = trendPeriods(
        const PeriodResolver(firstDayOfWeek: DateTime.sunday),
        TrendRange.eightWeeks,
        DateTime(2026, 12, 23),
      );
      expect(periods, hasLength(8));
      expect(periods.last.start, DateTime(2026, 12, 20));
      expect(periods.last.days, 7);
    });
  });
}
