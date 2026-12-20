import 'package:flutter/services.dart';

/// Opens the operating system's own settings. An interface so an iOS port
/// can implement it; see `SettingsChannel.kt` for Android.
abstract interface class SystemSettings {
  /// The notification settings of this app.
  Future<void> openNotificationSettings();
}

class AndroidSystemSettings implements SystemSettings {
  const AndroidSystemSettings();

  static const _channel = MethodChannel('pennywise/settings');

  @override
  Future<void> openNotificationSettings() =>
      _channel.invokeMethod<void>('openNotificationSettings');
}

/// The default until `main.dart` overrides it, and in tests.
class NoSystemSettings implements SystemSettings {
  const NoSystemSettings();

  @override
  Future<void> openNotificationSettings() async {}
}
