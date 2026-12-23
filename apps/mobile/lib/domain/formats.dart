import 'money.dart';

enum ThemeChoice { system, light, dark }

enum DateStyle { medium, dayFirst, monthFirst, iso }

/// Thousands and decimal separators.
enum NumberStyle {
  commaDot(',', '.'),
  dotComma('.', ','),
  spaceComma(' ', ',');

  const NumberStyle(this.group, this.decimal);

  final String group;
  final String decimal;
}

/// How amounts and dates are written on screens and in exports. The currency
/// is always the peso.
class AppFormats {
  const AppFormats({
    this.dateStyle = DateStyle.medium,
    this.numberStyle = NumberStyle.commaDot,
    this.firstDayOfWeek = DateTime.monday,
    this.hideAmounts = false,
  });

  final DateStyle dateStyle;
  final NumberStyle numberStyle;

  /// `DateTime.monday` to `DateTime.sunday`.
  final int firstDayOfWeek;

  /// Makes [money] write [hiddenMoney], so amounts cannot be read over the
  /// user's shoulder. Exports use [number], which this does not change.
  final bool hideAmounts;

  /// A fixed length, so it does not give away how large the amount is.
  static const hiddenMoney = '₱••••••';

  AppFormats hidingAmounts() => AppFormats(
    dateStyle: dateStyle,
    numberStyle: numberStyle,
    firstDayOfWeek: firstDayOfWeek,
    hideAmounts: true,
  );

  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  /// Peso part with thousands separators, without sign or symbol.
  String whole(int centavos) =>
      Money.whole(centavos).replaceAll(',', numberStyle.group);

  String fraction(int centavos) =>
      '${numberStyle.decimal}${Money.fraction(centavos).substring(1)}';

  String number(int centavos) =>
      '${centavos < 0 ? '-' : ''}${whole(centavos)}${fraction(centavos)}';

  String money(int centavos) => hideAmounts
      ? hiddenMoney
      : '${centavos < 0 ? '−' : ''}₱${whole(centavos)}${fraction(centavos)}';

  /// Centavos for typed input in this style, or null when it is not valid.
  int? parse(String input) {
    var text = input.trim().replaceAll(numberStyle.group, '');
    if (numberStyle.decimal != '.') {
      if (text.contains('.')) return null;
      text = text.replaceAll(numberStyle.decimal, '.');
    }
    return Money.parse(text);
  }

  String date(DateTime value) {
    final day = '${value.day}'.padLeft(2, '0');
    final month = '${value.month}'.padLeft(2, '0');
    return switch (dateStyle) {
      DateStyle.medium =>
        '${_months[value.month - 1]} ${value.day}, ${value.year}',
      DateStyle.dayFirst => '$day/$month/${value.year}',
      DateStyle.monthFirst => '$month/$day/${value.year}',
      DateStyle.iso => '${value.year}-$month-$day',
    };
  }

  /// First day of the week that contains [day].
  DateTime weekStart(DateTime day) => DateTime(
    day.year,
    day.month,
    day.day - (day.weekday - firstDayOfWeek + 7) % 7,
  );
}
