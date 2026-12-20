import 'dart:io';
import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:workmanager/workmanager.dart';

import '../application/recurring_jobs.dart';
import '../data/database_store.dart';
import 'notifications.dart';

const _job = 'pw.recurring';

/// The Android notification service, shared by the app and the background job.
/// The merge replaces the silent one here with the real implementation.
NotificationService recurringNotifications() =>
    const SilentNotificationService();

/// The encrypted database, at the same place for the app and the job.
Future<DatabaseStore> openStore({
  List<Future<void> Function()> onErase = const [],
}) async {
  final directory = await getApplicationSupportDirectory();
  return DatabaseStore(
    file: File(p.join(directory.path, 'pennywise.db')),
    keys: const SecureKeyStore(),
    onErase: onErase,
  );
}

/// Entry point of the background isolate.
@pragma('vm:entry-point')
void recurringDispatcher() {
  Workmanager().executeTask((task, _) async {
    WidgetsFlutterBinding.ensureInitialized();
    DartPluginRegistrant.ensureInitialized();
    return runRecurringTask(await openStore(), recurringNotifications());
  });
}

/// About once a day; Android chooses the moment. A false result is retried
/// with a growing delay.
class WorkmanagerJobs implements RecurringJobs {
  const WorkmanagerJobs();

  @override
  Future<void> register() async {
    await Workmanager().initialize(recurringDispatcher);
    await Workmanager().registerPeriodicTask(
      _job,
      _job,
      frequency: const Duration(hours: 24),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
      backoffPolicy: BackoffPolicy.exponential,
      backoffPolicyDelay: const Duration(minutes: 10),
    );
  }

  @override
  Future<void> cancel() => Workmanager().cancelByUniqueName(_job);
}
