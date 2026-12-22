import 'dart:math';

/// The network mark drawn on a wallet card. Purely cosmetic.
enum CardBrand {
  visa,
  mastercard,
  none;

  static CardBrand fromKey(String? key) =>
      values.firstWhere((b) => b.name == key, orElse: () => CardBrand.none);
}

/// The made-up details printed on a wallet card: a 16 digit number, an expiry
/// and a security code. They are random and decorative. Nothing is linked to a
/// bank, and the number is not checksum-valid, so it can never be a real card.
class CardIdentity {
  const CardIdentity({
    required this.number,
    required this.expiry,
    required this.cvv,
  });

  /// 16 digits, no spaces.
  final String number;

  /// `MM/YY`.
  final String expiry;

  /// 3 digits.
  final String cvv;

  String get last4 => number.substring(number.length - 4);

  /// `1234 5678 9012 3456`.
  String get grouped => groupCardNumber(number);

  /// `•••• •••• •••• 3456`.
  String get masked => '•••• •••• •••• $last4';

  /// The same details every time for one wallet, for rows saved before cards
  /// had details of their own. Seeded by the wallet id.
  factory CardIdentity.fallback(int id, {DateTime? now}) =>
      CardIdentity.random(Random(id * 7919 + 104729), now: now);

  factory CardIdentity.random(Random random, {DateTime? now}) {
    String digits(int n) => List.generate(n, (_) => random.nextInt(10)).join();
    // 4 and 5 are only the leading digits of the two marks we draw.
    final first = random.nextBool() ? '4' : '5';
    var number = first + digits(15);
    // Real numbers pass the Luhn check. Make sure this one does not.
    if (_luhnValid(number)) {
      final last = int.parse(number[15]);
      number = number.substring(0, 15) + ((last + 1) % 10).toString();
    }
    final today = now ?? DateTime.now();
    final month = 1 + random.nextInt(12);
    final year = (today.year + 2 + random.nextInt(4)) % 100;
    return CardIdentity(
      number: number,
      expiry:
          '${month.toString().padLeft(2, '0')}/'
          '${year.toString().padLeft(2, '0')}',
      cvv: digits(3),
    );
  }

  static bool _luhnValid(String number) {
    var sum = 0;
    for (var i = 0; i < number.length; i++) {
      var d = int.parse(number[number.length - 1 - i]);
      if (i.isOdd) {
        d *= 2;
        if (d > 9) d -= 9;
      }
      sum += d;
    }
    return sum % 10 == 0;
  }
}

String groupCardNumber(String number) {
  final buffer = StringBuffer();
  for (var i = 0; i < number.length; i++) {
    if (i > 0 && i % 4 == 0) buffer.write(' ');
    buffer.write(number[i]);
  }
  return buffer.toString();
}
