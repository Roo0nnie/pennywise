import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../domain/formats.dart';
import 'formats_scope.dart';

/// Writes an amount with thousands separators while it is typed, in the
/// user's number style: `2000` becomes `2,000`, `1234.5` becomes `1,234.5`.
///
/// It accepts digits, one decimal separator with at most two decimals, and
/// (only if [allowNegative]) a leading minus. Anything else is dropped. The
/// cursor stays next to the digit it was next to.
class AmountInputFormatter extends TextInputFormatter {
  const AmountInputFormatter(this.style, {this.allowNegative = false});

  final NumberStyle style;
  final bool allowNegative;

  /// Pesos have no more than nine digits before the decimal point.
  static const _maxWhole = 9;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final raw = newValue.text;
    if (raw.isEmpty) return newValue;
    final cursor = newValue.selection.isValid
        ? newValue.selection.extentOffset.clamp(0, raw.length)
        : raw.length;

    final negative = allowNegative && raw.trimLeft().startsWith('-');
    final whole = StringBuffer();
    final fraction = StringBuffer();
    var hasDecimal = false;
    // Digits and the decimal point that sit before the cursor.
    var before = 0;

    for (var i = 0; i < raw.length; i++) {
      final char = raw[i];
      var kept = false;
      if (RegExp(r'\d').hasMatch(char)) {
        if (hasDecimal) {
          if (fraction.length < 2) {
            fraction.write(char);
            kept = true;
          }
        } else if (whole.length < _maxWhole) {
          whole.write(char);
          kept = true;
        }
      } else if (char == style.decimal && !hasDecimal) {
        hasDecimal = true;
        kept = true;
      }
      if (kept && i < cursor) before++;
    }

    var digits = whole.toString();
    // No leading zeros: 007 is 7, but a lone 0 stays.
    final stripped = digits.replaceFirst(RegExp(r'^0+(?=\d)'), '');
    before -= digits.length - stripped.length;
    digits = stripped;
    if (digits.isEmpty && hasDecimal) {
      digits = '0';
      before++;
    }

    final grouped = digits.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => style.group,
    );
    final sign = negative ? '-' : '';
    final text = '$sign$grouped${hasDecimal ? style.decimal : ''}$fraction';

    // Put the cursor after the same number of digits as before.
    var offset = negative && cursor > 0 ? 1 : 0;
    var seen = 0;
    final body = text.substring(sign.length);
    for (var i = 0; i < body.length && seen < math.max(before, 0); i++) {
      final isSignificant =
          RegExp(r'\d').hasMatch(body[i]) || body[i] == style.decimal;
      if (isSignificant) seen++;
      offset = sign.length + i + 1;
    }
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: offset.clamp(0, text.length)),
    );
  }
}

/// Input formatters for any field that takes an amount of pesos.
List<TextInputFormatter> amountFormatters(
  BuildContext context, {
  bool allowNegative = false,
}) => [
  AmountInputFormatter(
    context.formats.numberStyle,
    allowNegative: allowNegative,
  ),
];
