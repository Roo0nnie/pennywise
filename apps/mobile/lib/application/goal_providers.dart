import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/database.dart';
import '../l10n/l10n.dart';
import 'goal_service.dart';
import 'providers.dart';

final goalServiceProvider = Provider(
  (ref) => GoalService(
    ref.watch(databaseProvider),
    notifications: ref.watch(notificationServiceProvider),
    achievedMessage: (name) {
      final l10n = deviceLocalizations();
      return (title: l10n.pwGoalNotifyTitle, body: l10n.pwGoalNotifyBody(name));
    },
  ),
);

final goalsProvider = StreamProvider(
  (ref) => ref.watch(goalServiceProvider).watch(),
);

final goalEntriesProvider = StreamProvider.autoDispose
    .family<List<GoalEntryRow>, int>(
      (ref, goalId) => ref.watch(goalServiceProvider).watchEntries(goalId),
    );
