import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import '../../platform/device_window.dart';
import '../../platform/secret_store.dart';

class PinCheck {
  const PinCheck(this.ok, [this.cooldown = Duration.zero]);

  final bool ok;

  /// How long entry stays blocked. Zero when it is open.
  final Duration cooldown;
}

/// Owns the PIN hash and the failed-attempt state. Both live in secure
/// storage only.
class AppLockService {
  AppLockService(this.store, this.device);

  final SecretStore store;
  final DeviceWindow device;

  static const attemptsPerCooldown = 5;
  static const _pinKey = 'pw_lock_pin';
  static const _attemptsKey = 'pw_lock_attempts';
  static const _iterations = 10000;

  Future<void> _queue = Future.value();

  static bool isValidPin(String pin) => RegExp(r'^\d{4,6}$').hasMatch(pin);

  /// 30 s after five failures, doubling per further five, capped at 5 min.
  static Duration cooldownAfter(int failures) {
    if (failures == 0 || failures % attemptsPerCooldown != 0) {
      return Duration.zero;
    }
    final step = min(failures ~/ attemptsPerCooldown - 1, 4);
    return Duration(seconds: min(30 << step, 300));
  }

  Future<bool> hasPin() async => await store.read(_pinKey) != null;

  Future<void> savePin(String pin) async {
    if (!isValidPin(pin)) throw ArgumentError('a PIN is 4 to 6 digits');
    final random = Random.secure();
    final salt = List.generate(16, (_) => random.nextInt(256));
    await store.write(
      _pinKey,
      jsonEncode({
        'salt': base64Encode(salt),
        'hash': base64Encode(_hash(pin, salt)),
      }),
    );
    await store.delete(_attemptsKey);
  }

  /// The stored hash, to put back if a change cannot be completed.
  Future<String?> snapshot() => store.read(_pinKey);

  Future<void> restore(String? value) =>
      value == null ? store.delete(_pinKey) : store.write(_pinKey, value);

  /// Removes the PIN and the attempt state.
  Future<void> clear() async {
    await store.delete(_pinKey);
    await store.delete(_attemptsKey);
  }

  Future<void> resetAttempts() => store.delete(_attemptsKey);

  /// Checks [pin] and counts a failure. Calls run one at a time, so fast taps
  /// cannot slip past the counter.
  Future<PinCheck> verify(String pin) {
    final result = _queue.then((_) => _verify(pin));
    _queue = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<PinCheck> _verify(String pin) async {
    final blocked = await cooldownRemaining();
    if (blocked > Duration.zero) return PinCheck(false, blocked);

    final saved =
        jsonDecode((await store.read(_pinKey))!) as Map<String, Object?>;
    final expected = base64Decode(saved['hash']! as String);
    final actual = _hash(pin, base64Decode(saved['salt']! as String));
    var difference = expected.length ^ actual.length;
    for (var i = 0; i < min(expected.length, actual.length); i++) {
      difference |= expected[i] ^ actual[i];
    }
    if (difference == 0) {
      await resetAttempts();
      return const PinCheck(true);
    }
    final failures = (await _attempts()).failures + 1;
    await _saveAttempts(failures, await device.sinceBoot());
    return PinCheck(false, cooldownAfter(failures));
  }

  /// Time left before the next attempt is allowed. Survives a restart.
  Future<Duration> cooldownRemaining() async {
    final (:failures, :since) = await _attempts();
    final total = cooldownAfter(failures);
    if (total == Duration.zero) return total;
    final now = await device.sinceBoot();
    // The phone restarted, so the wait starts over.
    if (now < since) {
      await _saveAttempts(failures, now);
      return total;
    }
    final left = total - (now - since);
    return left > Duration.zero ? left : Duration.zero;
  }

  Future<({int failures, Duration since})> _attempts() async {
    final text = await store.read(_attemptsKey);
    if (text == null) return (failures: 0, since: Duration.zero);
    final map = jsonDecode(text) as Map<String, Object?>;
    return (
      failures: map['failures']! as int,
      since: Duration(milliseconds: map['since']! as int),
    );
  }

  Future<void> _saveAttempts(int failures, Duration since) => store.write(
    _attemptsKey,
    jsonEncode({'failures': failures, 'since': since.inMilliseconds}),
  );

  /// PBKDF2-HMAC-SHA256, one block.
  static List<int> _hash(String pin, List<int> salt) {
    final hmac = Hmac(sha256, utf8.encode(pin));
    var block = hmac.convert([...salt, 0, 0, 0, 1]).bytes;
    final out = [...block];
    for (var i = 1; i < _iterations; i++) {
      block = hmac.convert(block).bytes;
      for (var j = 0; j < out.length; j++) {
        out[j] ^= block[j];
      }
    }
    return out;
  }
}
