import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/database.dart';
import '../platform/file_exporter.dart';
import '../platform/notifications.dart';
import 'account_service.dart';
import 'budget_service.dart';
import 'category_service.dart';
import 'profile_service.dart';
import 'recurring_jobs.dart';
import 'recurring_service.dart';
import 'reminder_scheduler.dart';
import 'settings_service.dart';
import 'transaction_service.dart';

/// Overridden once the encrypted database is open.
final databaseProvider = Provider<AppDatabase>(
  (ref) => throw UnimplementedError('database is not open'),
);

final fileExporterProvider = Provider<FileExporter>(
  (ref) => const PluginFileExporter(),
);

final profileServiceProvider = Provider(
  (ref) => ProfileService(ref.watch(databaseProvider)),
);

/// Counts the requests to show the guided tour again (Settings asks, the
/// shell listens).
class TourRequest extends Notifier<int> {
  @override
  int build() => 0;

  void request() => state++;
}

final tourRequestProvider = NotifierProvider<TourRequest, int>(TourRequest.new);

final settingsServiceProvider = Provider(
  (ref) => SettingsService(ref.watch(databaseProvider)),
);
final accountServiceProvider = Provider(
  (ref) => AccountService(ref.watch(databaseProvider)),
);
final categoryServiceProvider = Provider(
  (ref) => CategoryService(ref.watch(databaseProvider)),
);
final transactionServiceProvider = Provider(
  (ref) => TransactionService(ref.watch(databaseProvider)),
);

final profileProvider = StreamProvider(
  (ref) => ref.watch(profileServiceProvider).watchProfile(),
);
final setupDoneProvider = StreamProvider(
  (ref) => ref.watch(profileServiceProvider).watchSetupDone(),
);
final preferencesProvider = StreamProvider(
  (ref) => ref.watch(settingsServiceProvider).watch(),
);
final allAccountsProvider = StreamProvider(
  (ref) => ref.watch(accountServiceProvider).watchBalances(),
);

/// Active accounts: the ones offered in pickers and counted in totals.
final accountsProvider = Provider(
  (ref) => ref
      .watch(allAccountsProvider)
      .whenData((all) => all.where((a) => !a.archived).toList()),
);
final categoriesProvider = StreamProvider(
  (ref) => ref.watch(categoryServiceProvider).watchAll(),
);
final tagsProvider = StreamProvider(
  (ref) => ref.watch(transactionServiceProvider).watchTags(),
);
final transactionsProvider = StreamProvider.autoDispose
    .family<List<TxnView>, (TransactionQuery, int)>(
      (ref, args) =>
          ref.watch(transactionServiceProvider).watch(args.$1, limit: args.$2),
    );
final monthTotalsProvider = StreamProvider(
  (ref) => ref
      .watch(transactionServiceProvider)
      .watchMonthTotals(
        ref.watch(databaseProvider).now(),
        monthStartDay: ref.watch(
          preferencesProvider.select((p) => p.value?.monthStartDay ?? 1),
        ),
      ),
);
final budgetServiceProvider = Provider(
  (ref) => BudgetService(ref.watch(databaseProvider)),
);
final budgetsProvider = StreamProvider(
  (ref) => ref.watch(budgetServiceProvider).watch(),
);

/// Overridden in `main.dart` with the Android implementation.
final notificationServiceProvider = Provider<NotificationService>(
  (ref) => const SilentNotificationService(),
);

// Recurring and bill reminders.
final recurringServiceProvider = Provider(
  (ref) => RecurringService(ref.watch(databaseProvider)),
);
final schedulesProvider = StreamProvider(
  (ref) => ref.watch(recurringServiceProvider).watch(),
);
final reminderSchedulerProvider = Provider(
  (ref) => ReminderScheduler(
    ref.watch(databaseProvider),
    ref.watch(notificationServiceProvider),
  ),
);

/// True when the user refused notifications, so reminders will not fire.
final remindersBlockedProvider = StreamProvider(
  (ref) => ref.watch(reminderSchedulerProvider).watchBlocked(),
);

/// Overridden in `main.dart` with the WorkManager implementation.
final recurringJobsProvider = Provider<RecurringJobs>(
  (ref) => const NoRecurringJobs(),
);
