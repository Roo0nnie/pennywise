/// The single source of period boundaries (PRD decision 9).
library;

enum PeriodType { monthly, weekly, custom }

/// The calendar day of [value], without a time.
DateTime dayOf(DateTime value) => DateTime(value.year, value.month, value.day);

/// `yyyy-MM-dd`, how dates without a time of day are stored.
String dateKey(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-'
    '${day.month.toString().padLeft(2, '0')}-'
    '${day.day.toString().padLeft(2, '0')}';

DateTime parseDateKey(String key) => dayOf(DateTime.parse(key));

/// Whole days, both ends included.
class Period {
  const Period(this.start, this.end);

  final DateTime start;
  final DateTime end;

  /// The first instant after the period.
  DateTime get endExclusive => DateTime(end.year, end.month, end.day + 1);

  int get days =>
      DateTime.utc(
        end.year,
        end.month,
        end.day,
      ).difference(DateTime.utc(start.year, start.month, start.day)).inDays +
      1;

  bool contains(DateTime value) =>
      !value.isBefore(start) && value.isBefore(endExclusive);

  bool overlaps(Period other) =>
      !start.isAfter(other.end) && !end.isBefore(other.start);

  /// The period of equal length that follows this one.
  Period get following =>
      Period(endExclusive, DateTime(end.year, end.month, end.day + days));

  @override
  bool operator ==(Object other) =>
      other is Period && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);

  @override
  String toString() => '${dateKey(start)}..${dateKey(end)}';
}

class PeriodResolver {
  const PeriodResolver({
    this.monthStartDay = 1,
    this.firstDayOfWeek = DateTime.monday,
  });

  /// 1 to 28, so that every month has it.
  final int monthStartDay;

  /// `DateTime.monday` to `DateTime.sunday`.
  final int firstDayOfWeek;

  @override
  bool operator ==(Object other) =>
      other is PeriodResolver &&
      other.monthStartDay == monthStartDay &&
      other.firstDayOfWeek == firstDayOfWeek;

  @override
  int get hashCode => Object.hash(monthStartDay, firstDayOfWeek);

  /// The month (or payday cycle) that contains [day].
  Period month(DateTime day) {
    final shift = day.day >= monthStartDay ? 0 : -1;
    final start = DateTime(day.year, day.month + shift, monthStartDay);
    return Period(
      start,
      DateTime(start.year, start.month + 1, monthStartDay - 1),
    );
  }

  Period week(DateTime day) {
    final start = DateTime(
      day.year,
      day.month,
      day.day - (day.weekday - firstDayOfWeek + 7) % 7,
    );
    return Period(start, DateTime(start.year, start.month, start.day + 6));
  }

  /// The current period of a repeating [type].
  Period containing(PeriodType type, DateTime day) => switch (type) {
    PeriodType.monthly => month(day),
    PeriodType.weekly => week(day),
    PeriodType.custom => throw ArgumentError('a custom period has no rule'),
  };

  Period previous(PeriodType type, Period period) => containing(
    type,
    DateTime(period.start.year, period.start.month, period.start.day - 1),
  );
}
