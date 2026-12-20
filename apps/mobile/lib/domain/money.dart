/// Peso amounts are integer centavos everywhere. Never a double.
class Money {
  const Money._();

  /// Largest amount the app accepts: ₱999,999,999.99.
  static const maxCentavos = 99999999999;

  static final _input = RegExp(r'^\d{1,9}(\.\d{0,2})?$');

  /// Centavos for user input such as `1,234.5`, or null when it is not valid.
  static int? parse(String input) {
    final text = input.replaceAll(',', '').trim();
    if (!_input.hasMatch(text)) return null;
    final parts = text.split('.');
    final cents = parts.length > 1 ? parts[1].padRight(2, '0') : '00';
    return int.parse(parts[0]) * 100 + int.parse(cents);
  }

  /// `123456` becomes `₱1,234.56`.
  static String format(int centavos) =>
      '${centavos < 0 ? '−' : ''}₱${whole(centavos)}${fraction(centavos)}';

  /// Peso part with thousands separators, without sign or symbol.
  static String whole(int centavos) => (centavos.abs() ~/ 100)
      .toString()
      .replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');

  /// Centavo part including the dot.
  static String fraction(int centavos) =>
      '.${(centavos.abs() % 100).toString().padLeft(2, '0')}';
}
