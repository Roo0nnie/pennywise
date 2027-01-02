import 'package:flutter/services.dart';

/// Opens the operating system's own settings. An interface so an iOS port
/// can implement it; see `SettingsChannel.kt` for Android.
abstract interface class SystemSettings {
  /// The notification settings of this app.
  Future<void> openNotificationSettings();

  /// The privacy policy, in the browser. The app itself stays offline.
  Future<void> openPrivacyPolicy();
}

/// Also entered in Play Console; keep the two the same.
const privacyPolicyUrl =
    'https://qtask-policy.vercel.app/tipidly/privacy-policy';

class AndroidSystemSettings implements SystemSettings {
  const AndroidSystemSettings();

  static const _channel = MethodChannel('pennywise/settings');

  @override
  Future<void> openNotificationSettings() =>
      _channel.invokeMethod<void>('openNotificationSettings');

  @override
  Future<void> openPrivacyPolicy() =>
      _channel.invokeMethod<void>('openUrl', privacyPolicyUrl);
}

/// The default until `main.dart` overrides it, and in tests.
class NoSystemSettings implements SystemSettings {
  const NoSystemSettings();

  @override
  Future<void> openNotificationSettings() async {}

  @override
  Future<void> openPrivacyPolicy() async {}
}
