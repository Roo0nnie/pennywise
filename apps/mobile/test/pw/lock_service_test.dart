import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/application/lock/app_lock_service.dart';
import 'package:mobile/application/lock/lock_providers.dart';
import 'package:mobile/application/settings_service.dart';
import 'package:mobile/data/database_store.dart';
import 'package:mobile/platform/biometrics.dart';
import 'package:mobile/platform/device_window.dart';
import 'package:mobile/platform/secret_store.dart';

import 'lock_fakes.dart';
import 'support.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late MemorySecretStore secrets;
  late FakeDevice device;
  late AppLockService lock;

  setUp(() async {
    secrets = MemorySecretStore();
    device = FakeDevice();
    lock = AppLockService(secrets, device);
    await lock.savePin('2468');
  });

  Future<void> fail(int times) async {
    for (var i = 0; i < times; i++) {
      expect((await lock.verify('0000')).ok, isFalse);
    }
  }

  test('a PIN is 4 to 6 digits and only its salted hash is stored', () async {
    for (final pin in ['123', '1234567', '12a4', '']) {
      expect(() => lock.savePin(pin), throwsArgumentError);
    }
    final first = secrets.values.values.single;
    expect(first, isNot(contains('2468')));
    await lock.savePin('2468');
    expect(secrets.values.values.single, isNot(first), reason: 'new salt');

    expect((await lock.verify('2468')).ok, isTrue);
    expect((await lock.verify('2469')).ok, isFalse);
  });

  test('cooldown is 30 s, doubles per five failures and stops at 5 min', () {
    int seconds(int failures) =>
        AppLockService.cooldownAfter(failures).inSeconds;
    expect([0, 4, 5, 6, 10, 15, 20, 25, 30, 500].map(seconds), [
      0,
      0,
      30,
      0,
      60,
      120,
      240,
      300,
      300,
      300,
    ]);
  });

  test('the fifth failure blocks even the right PIN until it ends', () async {
    await fail(4);
    expect(await lock.cooldownRemaining(), Duration.zero);
    expect((await lock.verify('0000')).cooldown, const Duration(seconds: 30));

    device.uptime += const Duration(seconds: 29);
    final blocked = await lock.verify('2468');
    expect(blocked.ok, isFalse);
    expect(blocked.cooldown, const Duration(seconds: 1));

    device.uptime += const Duration(seconds: 1);
    await fail(5);
    expect(await lock.cooldownRemaining(), const Duration(seconds: 60));
  });

  test('cooldown survives a restart of the app and of the phone', () async {
    await fail(5);
    device.uptime += const Duration(seconds: 10);
    final relaunched = AppLockService(secrets, device);
    expect(await relaunched.cooldownRemaining(), const Duration(seconds: 20));

    // A reboot resets the uptime, so the wait starts again.
    device.uptime = const Duration(seconds: 5);
    expect(await relaunched.cooldownRemaining(), const Duration(seconds: 30));
    device.uptime += const Duration(seconds: 30);
    expect((await relaunched.verify('2468')).ok, isTrue);
  });

  test('a successful unlock resets the counter', () async {
    await fail(4);
    expect((await lock.verify('2468')).ok, isTrue);
    await fail(4);
    expect(await lock.cooldownRemaining(), Duration.zero);
  });

  test('simultaneous attempts are all counted', () async {
    await Future.wait([for (var i = 0; i < 5; i++) lock.verify('0000')]);
    expect(await lock.cooldownRemaining(), const Duration(seconds: 30));
  });

  test('erasing all data removes the PIN and the lockout state', () async {
    await fail(5);
    final base = temporaryStore();
    final store = DatabaseStore(
      file: base.file,
      keys: base.keys,
      onErase: [lock.clear],
    );
    await (await store.open()).close();

    await store.erase();

    expect(secrets.values, isEmpty);
    expect(await lock.hasPin(), isFalse);
    expect(store.file.existsSync(), isFalse);
  });

  test('lock settings are audited, without any PIN', () async {
    final db = await temporaryStore().open();
    addTearDown(db.close);
    final settings = SettingsService(db);
    var current = await settings.watchLock().first;
    expect(current.timeout, const Duration(seconds: 60));
    expect(current.biometric || current.privacy, isFalse);

    await settings.setAppLock(true);
    await settings.setBiometricUnlock(true);
    await settings.setLockTimeout(15);
    await settings.setPrivacyMode(true);
    current = await settings.watchLock().first;
    expect(current.timeout, const Duration(seconds: 15));
    expect(current.biometric && current.privacy, isTrue);
    expect(() => settings.setLockTimeout(17), throwsArgumentError);

    await settings.setAppLock(false);
    expect((await settings.watchLock().first).biometric, isFalse);

    final audit = await db.select(db.auditLogs).get();
    expect(audit.map((a) => a.action).toSet(), {'settings'});
    expect(
      audit.map((a) => a.entityId),
      containsAll([
        'app_lock',
        'lock_biometric',
        'lock_timeout_seconds',
        'privacy_mode',
      ]),
    );
    expect(
      audit.map((a) => '${a.oldJson}${a.newJson}').join(),
      isNot(contains('2468')),
    );
  });

  test('the app is started with the Android implementations', () {
    final container = ProviderContainer(overrides: androidLockOverrides());
    addTearDown(container.dispose);
    expect(container.read(secretStoreProvider), isA<SecureSecretStore>());
    expect(container.read(deviceWindowProvider), isA<AndroidDeviceWindow>());
    expect(container.read(biometricsProvider), isA<LocalAuthBiometrics>());
  });
}
