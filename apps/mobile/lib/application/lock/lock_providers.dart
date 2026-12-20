import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import '../../platform/biometrics.dart';
import '../../platform/device_window.dart';
import '../../platform/secret_store.dart';
import '../providers.dart';
import 'app_lock_service.dart';

final secretStoreProvider = Provider<SecretStore>((ref) => MemorySecretStore());
final deviceWindowProvider = Provider<DeviceWindow>(
  (ref) => InertDeviceWindow(),
);
final biometricsProvider = Provider<Biometrics>((ref) => const NoBiometrics());

/// The Android implementations. `main.dart` passes these to the app.
List<Override> androidLockOverrides() => [
  secretStoreProvider.overrideWithValue(const SecureSecretStore()),
  deviceWindowProvider.overrideWithValue(const AndroidDeviceWindow()),
  biometricsProvider.overrideWithValue(const LocalAuthBiometrics()),
];

/// Removes the PIN hash and lockout state; part of "erase all data".
Future<void> eraseAppLock() => AppLockService(
  const SecureSecretStore(),
  const AndroidDeviceWindow(),
).clear();

final appLockServiceProvider = Provider(
  (ref) => AppLockService(
    ref.watch(secretStoreProvider),
    ref.watch(deviceWindowProvider),
  ),
);

final lockSettingsProvider = StreamProvider(
  (ref) => ref.watch(settingsServiceProvider).watchLock(),
);

final biometricsAvailableProvider = FutureProvider.autoDispose(
  (ref) => ref.watch(biometricsProvider).isAvailable(),
);

class LockState {
  const LockState({
    this.ready = false,
    this.failed = false,
    this.enabled = false,
    this.locked = false,
    this.unlockedOnce = false,
  });

  /// False until secure storage has answered; nothing is shown before that.
  final bool ready;
  final bool failed;
  final bool enabled;
  final bool locked;

  /// The app's screens are built only after the first unlock.
  final bool unlockedOnce;
}

/// The lock state machine: unlocked ↔ locked.
class AppLockController extends Notifier<LockState> {
  AppLockService get _service => ref.read(appLockServiceProvider);

  @override
  LockState build() {
    unawaited(Future.microtask(load));
    return const LockState();
  }

  /// Cold start. A storage error keeps the app closed.
  Future<void> load() async {
    try {
      final enabled = await _service.hasPin();
      state = LockState(
        ready: true,
        enabled: enabled,
        locked: enabled,
        unlockedOnce: !enabled,
      );
    } catch (_) {
      state = const LockState(failed: true);
    }
  }

  void lock() {
    if (!state.enabled || state.locked) return;
    state = LockState(
      ready: true,
      enabled: true,
      locked: true,
      unlockedOnce: state.unlockedOnce,
    );
  }

  void _open({required bool enabled}) =>
      state = LockState(ready: true, enabled: enabled, unlockedOnce: true);

  Future<PinCheck> unlock(String pin) async {
    final check = await _service.verify(pin);
    if (check.ok) _open(enabled: true);
    return check;
  }

  /// A failure here never counts toward the PIN cooldown.
  Future<void> unlockWithBiometrics(String reason) async {
    if (await ref.read(biometricsProvider).authenticate(reason)) {
      await _service.resetAttempts();
      _open(enabled: true);
    }
  }

  /// Sets or replaces the PIN. Callers verify the current one first.
  Future<void> setPin(String pin) => _change(() async {
    await _service.savePin(pin);
    await ref.read(settingsServiceProvider).setAppLock(true);
  }, enabled: true);

  /// Callers verify the current PIN first. Biometric unlock goes off too.
  Future<void> disable() => _change(() async {
    await ref.read(settingsServiceProvider).setAppLock(false);
    await _service.clear();
  }, enabled: false);

  Future<void> _change(
    Future<void> Function() body, {
    required bool enabled,
  }) async {
    final before = await _service.snapshot();
    try {
      await body();
    } catch (_) {
      await _service.restore(before);
      rethrow;
    }
    _open(enabled: enabled);
  }
}

final appLockProvider = NotifierProvider<AppLockController, LockState>(
  AppLockController.new,
);
