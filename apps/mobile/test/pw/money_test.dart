import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/domain/formats.dart';
import 'package:mobile/domain/money.dart';

void main() {
  test('formats centavos as pesos', () {
    expect(Money.format(123456), '₱1,234.56');
    expect(Money.format(-5), '−₱0.05');
    expect(Money.format(0), '₱0.00');
  });

  test('parses input into centavos', () {
    expect(Money.parse('1,234.5'), 123450);
    expect(Money.parse('7.'), 700);
    for (final bad in ['', '.', '1.234', '-1', 'abc', '1234567890']) {
      expect(Money.parse(bad), isNull, reason: bad);
    }
  });

  test('follows the chosen number and date styles', () {
    const comma = AppFormats(
      numberStyle: NumberStyle.dotComma,
      dateStyle: DateStyle.dayFirst,
    );
    expect(comma.money(123456), '₱1.234,56');
    expect(comma.parse('1.234,56'), 123456);
    expect(comma.date(DateTime(2026, 3, 9)), '09/03/2026');
  });

  test('weeks start on the chosen day', () {
    final thursday = DateTime(2026, 1, 1);
    expect(const AppFormats().weekStart(thursday), DateTime(2025, 12, 29));
    expect(
      const AppFormats(firstDayOfWeek: DateTime.sunday).weekStart(thursday),
      DateTime(2025, 12, 28),
    );
  });
}
