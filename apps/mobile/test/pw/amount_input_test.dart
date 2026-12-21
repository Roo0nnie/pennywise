import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/domain/formats.dart';
import 'package:mobile/presentation/amount_input.dart';

TextEditingValue _typed(
  String text, {
  int? cursor,
  NumberStyle style = NumberStyle.commaDot,
  bool negative = false,
}) => AmountInputFormatter(style, allowNegative: negative).formatEditUpdate(
  TextEditingValue.empty,
  TextEditingValue(
    text: text,
    selection: TextSelection.collapsed(offset: cursor ?? text.length),
  ),
);

void main() {
  test('thousands separators appear as the amount is typed', () {
    expect(_typed('2').text, '2');
    expect(_typed('200').text, '200');
    expect(_typed('2000').text, '2,000');
    expect(_typed('1234567').text, '1,234,567');
    expect(_typed('1234567.5').text, '1,234,567.5');
    expect(_typed('12345.678').text, '12,345.67');
  });

  test('typing one more digit regroups the number', () {
    final first = _typed('2000');
    expect(first.text, '2,000');
    final next = AmountInputFormatter(NumberStyle.commaDot).formatEditUpdate(
      first,
      const TextEditingValue(
        text: '2,0005',
        selection: TextSelection.collapsed(offset: 6),
      ),
    );
    expect(next.text, '20,005');
    expect(next.selection.baseOffset, 6);
  });

  test('zeros, decimals and junk are cleaned up', () {
    expect(_typed('0').text, '0');
    expect(_typed('007').text, '7');
    expect(_typed('.5').text, '0.5');
    expect(_typed('1.2.3').text, '1.23');
    expect(_typed('a1b2c').text, '12');
    expect(_typed('1234567890').text, '123,456,789');
    expect(_typed('').text, '');
  });

  test('a minus sign is kept only where it is allowed', () {
    expect(_typed('-1500', negative: true).text, '-1,500');
    expect(_typed('-1500').text, '1,500');
  });

  test('other number styles use their own separators', () {
    expect(_typed('2000,5', style: NumberStyle.dotComma).text, '2.000,5');
    expect(_typed('1234567', style: NumberStyle.dotComma).text, '1.234.567');
    expect(_typed('1234567', style: NumberStyle.spaceComma).text, '1 234 567');
  });

  test('the cursor stays beside the digit it was beside', () {
    // "1,29|34": a 9 was just typed between the 2 and the 3.
    final v = _typed('1,2934', cursor: 4);
    expect(v.text, '12,934');
    expect(v.selection.baseOffset, 4);
    // Cursor at the start stays at the start.
    expect(_typed('1234', cursor: 0).selection.baseOffset, 0);
  });

  test('formatted text still reads back as the same amount', () {
    const formats = AppFormats();
    for (final text in ['2000', '1234567.5', '0.05', '999999999.99']) {
      final shown = _typed(text).text;
      expect(formats.parse(shown), formats.parse(text), reason: shown);
    }
    const dot = AppFormats(numberStyle: NumberStyle.dotComma);
    expect(
      dot.parse(_typed('2000,5', style: NumberStyle.dotComma).text),
      200050,
    );
  });
}
