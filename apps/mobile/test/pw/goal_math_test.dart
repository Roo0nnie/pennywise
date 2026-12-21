import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/domain/goal_math.dart';

void main() {
  int months(DateTime from, DateTime to) => GoalMath.monthsLeft(from, to);

  test('a partial month counts as one', () {
    final today = DateTime(2026, 1, 15);
    expect(months(today, today), 1);
    expect(months(today, DateTime(2026, 1, 16)), 1);
    expect(months(today, DateTime(2026, 2, 15)), 1);
    expect(months(today, DateTime(2026, 2, 16)), 2);
    expect(months(today, DateTime(2027, 1, 15)), 12);
  });

  test('month ends', () {
    expect(months(DateTime(2026, 1, 31), DateTime(2026, 2, 28)), 1);
    expect(months(DateTime(2026, 1, 31), DateTime(2026, 3, 1)), 2);
    expect(months(DateTime(2026, 2, 28), DateTime(2026, 3, 31)), 1);
    expect(months(DateTime(2026, 4, 30), DateTime(2026, 5, 31)), 1);
    expect(months(DateTime(2026, 1, 30), DateTime(2026, 2, 28)), 1);
    expect(months(DateTime(2028, 1, 31), DateTime(2028, 2, 29)), 1);
    expect(months(DateTime(2028, 1, 31), DateTime(2028, 3, 1)), 2);
  });

  int? monthly(int remaining, DateTime? target) => GoalMath.requiredMonthly(
    remainingCentavos: remaining,
    today: DateTime(2026, 1, 15, 23, 59),
    target: target,
  );

  test('required monthly rounds up to the next centavo', () {
    expect(monthly(100000, DateTime(2026, 4, 15)), 33334);
    expect(monthly(90000, DateTime(2026, 4, 15)), 30000);
    expect(monthly(1, DateTime(2027, 1, 15)), 1);
    expect(monthly(500, DateTime(2026, 1, 15)), 500);
  });

  test('hidden without a date or remainder, overdue once past', () {
    bool overdue(int remaining, DateTime? target) => GoalMath.isOverdue(
      remainingCentavos: remaining,
      today: DateTime(2026, 1, 15, 12),
      target: target,
    );
    expect(monthly(100, null), isNull);
    expect(monthly(0, DateTime(2026, 5)), isNull);
    expect(monthly(100, DateTime(2026, 1, 14)), isNull);
    expect(overdue(100, DateTime(2026, 1, 14)), isTrue);
    expect(overdue(100, DateTime(2026, 1, 15)), isFalse);
    expect(overdue(0, DateTime(2026, 1, 14)), isFalse);
    expect(overdue(100, null), isFalse);
  });
}
