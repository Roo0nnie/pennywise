import 'dart:async';

import 'package:flutter/material.dart';

import 'app.dart';
import 'application/lock/lock_providers.dart';
import 'application/providers.dart';
import 'application/gated_notifications.dart';
import 'application/notification_prefs.dart';
import 'platform/recurring_worker.dart';
import 'platform/system_settings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const jobs = WorkmanagerJobs();
  final notifications = recurringNotifications();
  // Reads the tap that launched the app; it must not delay the first frame.
  unawaited(notifications.start());
  runApp(
    PennyWiseApp(
      store: await openStore(
        onErase: [eraseAppLock, jobs.cancel, notifications.cancelAll],
      ),
      overrides: [
        ...androidLockOverrides(),
        recurringJobsProvider.overrideWithValue(jobs),
        // Preferences are enforced here, for every feature that notifies.
        notificationServiceProvider.overrideWith(
          (ref) => GatedNotificationService(
            notifications,
            ref.read(settingsServiceProvider).notificationPrefs,
          ),
        ),
        systemSettingsProvider.overrideWithValue(const AndroidSystemSettings()),
      ],
    ),
  );
}
