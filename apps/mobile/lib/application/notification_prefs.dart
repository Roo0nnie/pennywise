import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../platform/system_settings.dart';
import 'providers.dart';

/// Overridden in `main.dart` with the Android implementation.
final systemSettingsProvider = Provider<SystemSettings>(
  (ref) => const NoSystemSettings(),
);

final notificationPrefsControllerProvider = Provider(
  (ref) => NotificationPrefsController(ref),
);

/// Changes the notification preferences and applies what they imply.
class NotificationPrefsController {
  NotificationPrefsController(this._ref);

  final Ref _ref;

  /// Off cancels the pending reminders, on registers them again.
  Future<void> setBills(bool on) async {
    await _ref.read(settingsServiceProvider).setNotifyBills(on);
    await _ref.read(reminderSchedulerProvider).sync();
  }
}
