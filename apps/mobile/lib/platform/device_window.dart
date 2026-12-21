import 'package:flutter/services.dart';

/// The two things the lock needs from the operating system. An iOS port
/// implements this interface; see `DeviceChannel.kt` for Android.
abstract interface class DeviceWindow {
  /// Blocks screenshots and blanks the recent-apps preview.
  Future<void> setSecure(bool secure);

  /// Time since boot, including sleep. Changing the phone's clock does not
  /// move it.
  Future<Duration> sinceBoot();
}

class AndroidDeviceWindow implements DeviceWindow {
  const AndroidDeviceWindow();

  static const _channel = MethodChannel('pennywise/device');

  @override
  Future<void> setSecure(bool secure) =>
      _channel.invokeMethod<void>('setSecure', secure);

  @override
  Future<Duration> sinceBoot() async => Duration(
    milliseconds: (await _channel.invokeMethod<int>('elapsedRealtime'))!,
  );
}

/// The default until `main.dart` overrides it.
class InertDeviceWindow implements DeviceWindow {
  InertDeviceWindow();

  final _uptime = Stopwatch()..start();

  @override
  Future<void> setSecure(bool secure) async {}

  @override
  Future<Duration> sinceBoot() async => _uptime.elapsed;
}
