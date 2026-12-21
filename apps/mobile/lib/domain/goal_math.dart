import 'dart:math';

/// Savings goal arithmetic. Dates are calendar days; times are ignored.
class GoalMath {
  const GoalMath._();

  /// Months from [today] to [target], a partial month counting as one.
  /// Never below 1.
  static int monthsLeft(DateTime today, DateTime target) {
    final end = _day(target);
    var months = max(1, (end.year - today.year) * 12 + end.month - today.month);
    if (_addMonths(today, months).isBefore(end)) months++;
    return months;
  }

  /// [remainingCentavos] spread over the months left, rounded up to the
  /// next centavo. Null without a target date, once it has passed, or when
  /// nothing remains.
  static int? requiredMonthly({
    required int remainingCentavos,
    required DateTime today,
    required DateTime? target,
  }) {
    if (target == null || remainingCentavos <= 0) return null;
    if (isOverdue(
      remainingCentavos: remainingCentavos,
      today: today,
      target: target,
    )) {
      return null;
    }
    final months = monthsLeft(today, target);
    return (remainingCentavos + months - 1) ~/ months;
  }

  static bool isOverdue({
    required int remainingCentavos,
    required DateTime today,
    required DateTime? target,
  }) =>
      target != null &&
      remainingCentavos > 0 &&
      _day(target).isBefore(_day(today));

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  /// The same day [months] later, clamped to the month's length. The last
  /// day of a month stays the last day.
  static DateTime _addMonths(DateTime from, int months) {
    int lastDay(int year, int month) => DateTime(year, month + 1, 0).day;
    final first = DateTime(from.year, from.month + months);
    final last = lastDay(first.year, first.month);
    final day = from.day == lastDay(from.year, from.month)
        ? last
        : min(from.day, last);
    return DateTime(first.year, first.month, day);
  }
}
