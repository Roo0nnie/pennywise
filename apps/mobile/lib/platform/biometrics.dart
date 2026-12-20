import 'package:local_auth/local_auth.dart';

abstract interface class Biometrics {
  /// True when the device has at least one enrolled fingerprint or face.
  Future<bool> isAvailable();

  /// False when the user fails or cancels, or the sensor cannot be used.
  Future<bool> authenticate(String reason);
}

/// Android BiometricPrompt, biometrics only: the app's own PIN is the
/// fallback, never the device credential.
class LocalAuthBiometrics implements Biometrics {
  const LocalAuthBiometrics();

  @override
  Future<bool> isAvailable() async {
    try {
      return (await LocalAuthentication().getAvailableBiometrics()).isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> authenticate(String reason) async {
    try {
      return await LocalAuthentication().authenticate(
        localizedReason: reason,
        biometricOnly: true,
      );
    } catch (_) {
      return false;
    }
  }
}

/// The default until `main.dart` overrides it.
class NoBiometrics implements Biometrics {
  const NoBiometrics();

  @override
  Future<bool> isAvailable() async => false;

  @override
  Future<bool> authenticate(String reason) async => false;
}
