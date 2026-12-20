/// How often a schedule repeats. `custom` means every N days.
enum Frequency { daily, weekly, monthly, yearly, custom }

/// Due dates are calendar days without a time, held as UTC midnight so that
/// daylight saving cannot shift them.
DateTime dateOnly(DateTime value) =>
    DateTime.utc(value.year, value.month, value.day);

/// `yyyy-MM-dd`, the stored form.
String dateKey(DateTime value) =>
    '${'${value.year}'.padLeft(4, '0')}-'
    '${'${value.month}'.padLeft(2, '0')}-'
    '${'${value.day}'.padLeft(2, '0')}';

DateTime parseDateKey(String key) => dateOnly(DateTime.parse(key));

/// The single source of due-date logic.
class RecurrenceCalculator {
  const RecurrenceCalculator({
    required this.frequency,
    required this.start,
    this.interval = 1,
    this.end,
  }) : assert(interval > 0);

  final Frequency frequency;

  /// Days between occurrences. Only `custom` uses it.
  final int interval;
  final DateTime start;

  /// Last day an occurrence may fall on.
  final DateTime? end;

  /// The occurrence [index] steps after the first, ignoring [end]. Months are
  /// always counted from [start], so the 31st clamps to 28 February and is the
  /// 31st again in March.
  DateTime occurrence(int index) => switch (frequency) {
    Frequency.daily => _addDays(index),
    Frequency.weekly => _addDays(7 * index),
    Frequency.custom => _addDays(interval * index),
    Frequency.monthly => _addMonths(index),
    Frequency.yearly => _addMonths(12 * index),
  };

  /// Occurrences on or after [from], oldest first. Endless without [end].
  Iterable<DateTime> datesFrom(DateTime from) sync* {
    final first = dateOnly(from);
    final last = end == null ? null : dateOnly(end!);
    for (var index = _indexBefore(first); ; index++) {
      final date = occurrence(index);
      if (last != null && date.isAfter(last)) return;
      if (!date.isBefore(first)) yield date;
    }
  }

  /// Occurrences from [from] to [to], both included.
  Iterable<DateTime> between(DateTime from, DateTime to) {
    final last = dateOnly(to);
    return datesFrom(from).takeWhile((d) => !d.isAfter(last));
  }

  /// An index at or before the first occurrence on [date], so that old
  /// schedules are not walked from their start.
  int _indexBefore(DateTime date) {
    final from = dateOnly(start);
    if (!date.isAfter(from)) return 0;
    final days = date.difference(from).inDays;
    final months = (date.year - from.year) * 12 + date.month - from.month;
    final index = switch (frequency) {
      Frequency.daily => days,
      Frequency.weekly => days ~/ 7,
      Frequency.custom => days ~/ interval,
      Frequency.monthly => months - 1,
      Frequency.yearly => months ~/ 12 - 1,
    };
    return index < 0 ? 0 : index;
  }

  DateTime _addDays(int days) =>
      DateTime.utc(start.year, start.month, start.day + days);

  DateTime _addMonths(int months) {
    final month = DateTime.utc(start.year, start.month + months);
    final length = DateTime.utc(month.year, month.month + 1, 0).day;
    return DateTime.utc(
      month.year,
      month.month,
      start.day > length ? length : start.day,
    );
  }
}
