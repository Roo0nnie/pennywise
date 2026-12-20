import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/providers.dart';

/// Records what is due and refreshes reminders. A failure here must not block
/// the app: the background job and the next launch try again.
Future<void> refreshRecurring(WidgetRef ref) async {
  final service = ref.read(recurringServiceProvider);
  final reminders = ref.read(reminderSchedulerProvider);
  for (final step in [service.generateDue, reminders.sync]) {
    try {
      await step();
    } catch (_) {}
  }
}

/// Runs [refreshRecurring] on launch and whenever the app comes back.
class RecurringStartup extends ConsumerStatefulWidget {
  const RecurringStartup({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<RecurringStartup> createState() => _RecurringStartupState();
}

class _RecurringStartupState extends ConsumerState<RecurringStartup> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _resume);
    unawaited(_launch());
  }

  Future<void> _launch() async {
    // Taken now: the widget may be gone by the time the job is registered.
    final jobs = ref.read(recurringJobsProvider);
    await refreshRecurring(ref);
    try {
      await jobs.register();
    } catch (_) {}
  }

  Future<void> _resume() async {
    // The background job writes on its own connection, which this one does
    // not hear about.
    final db = ref.read(databaseProvider);
    db.markTablesUpdated(db.allTables);
    await refreshRecurring(ref);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
