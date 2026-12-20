import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/domain/recurrence.dart';

void main() {
  List<String> first(
    Frequency frequency,
    String start, {
    int count = 4,
    int interval = 1,
    String? end,
    String? from,
  }) => RecurrenceCalculator(
    frequency: frequency,
    interval: interval,
    start: parseDateKey(start),
    end: end == null ? null : parseDateKey(end),
  ).datesFrom(parseDateKey(from ?? start)).take(count).map(dateKey).toList();

  test('monthly on the 31st clamps and then returns to the 31st', () {
    expect(first(Frequency.monthly, '2026-01-31'), [
      '2026-01-31',
      '2026-02-28',
      '2026-03-31',
      '2026-04-30',
    ]);
  });

  test('leap years', () {
    expect(first(Frequency.monthly, '2028-01-31', count: 2), [
      '2028-01-31',
      '2028-02-29',
    ]);
    expect(first(Frequency.yearly, '2028-02-29', count: 5), [
      '2028-02-29',
      '2029-02-28',
      '2030-02-28',
      '2031-02-28',
      '2032-02-29',
    ]);
  });

  test('daily, weekly and custom intervals cross month and year ends', () {
    expect(first(Frequency.daily, '2026-12-30', count: 3), [
      '2026-12-30',
      '2026-12-31',
      '2027-01-01',
    ]);
    expect(first(Frequency.weekly, '2026-12-25', count: 2), [
      '2026-12-25',
      '2027-01-01',
    ]);
    expect(first(Frequency.custom, '2026-01-01', interval: 45, count: 3), [
      '2026-01-01',
      '2026-02-15',
      '2026-04-01',
    ]);
  });

  test('the end date is included and nothing follows it', () {
    expect(first(Frequency.weekly, '2026-01-01', end: '2026-01-15', count: 9), [
      '2026-01-01',
      '2026-01-08',
      '2026-01-15',
    ]);
  });

  test('starting late gives the same dates as walking from the start', () {
    for (final frequency in Frequency.values) {
      final calculator = RecurrenceCalculator(
        frequency: frequency,
        interval: 10,
        start: DateTime.utc(2020, 1, 31),
      );
      final all = [for (var i = 0; i < 3000; i++) calculator.occurrence(i)];
      for (final from in [
        DateTime.utc(2019, 6, 1),
        DateTime.utc(2024, 2, 29),
        DateTime.utc(2025, 3, 1),
        DateTime.utc(2026, 1, 31),
      ]) {
        expect(
          calculator.datesFrom(from).first,
          all.firstWhere((d) => !d.isBefore(from)),
          reason: '$frequency from $from',
        );
      }
    }
  });
}
