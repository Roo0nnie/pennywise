import '../data/database.dart';
import '../data/database_store.dart';
import '../platform/notifications.dart';
import 'gated_notifications.dart';
import 'recurring_service.dart';
import 'reminder_scheduler.dart';
import 'settings_service.dart';

/// The background job. An interface so tests can replace WorkManager.
abstract interface class RecurringJobs {
  /// Safe to call on every launch: one job exists at most.
  Future<void> register();

  Future<void> cancel();
}

class NoRecurringJobs implements RecurringJobs {
  const NoRecurringJobs();

  @override
  Future<void> register() async {}

  @override
  Future<void> cancel() async {}
}

/// Records what is due and refreshes the reminders. Needs only the database
/// key, never the user's PIN. False means "try again later".
Future<bool> runRecurringTask(
  DatabaseStore store,
  NotificationService notifications,
) async {
  // Nothing was set up, or the data was erased. Do not create a new database.
  if (!store.file.existsSync()) return true;
  AppDatabase? db;
  try {
    db = await store.open();
    await RecurringService(db).generateDue();
    final settings = SettingsService(db);
    await ReminderScheduler(
      db,
      GatedNotificationService(notifications, settings.notificationPrefs),
    ).sync();
    return true;
  } catch (_) {
    // The details may hold financial data, so they are not logged.
    return false;
  } finally {
    await db?.close();
  }
}
