import 'package:flutter/foundation.dart';

import '../platform/notifications.dart';
import 'settings_service.dart';

enum NotificationKind { budget, bill, goal }

/// Which preference governs the notification [id]. The ranges are the ones
/// the features use: budgets from 1,000,000 (`budgetNotificationBase`), goals
/// from 0x30000000 (`goalNotificationIdBase`) and reminders with bit
/// 0x40000000 set (`reminderId`). Other ids are never gated.
NotificationKind? notificationKindOf(int id) {
  if (id & 0x40000000 != 0) return NotificationKind.bill;
  if (id >= 0x30000000) return NotificationKind.goal;
  if (id >= 1000000) return NotificationKind.budget;
  return null;
}

/// The user switched this kind of notification off, so [GatedNotificationService]
/// refused to show it. Callers that record "was shown" after `show` returns
/// are skipped, so nothing is recorded for a notification that never appeared.
class NotificationSuppressed implements Exception {
  const NotificationSuppressed(this.kind);

  final NotificationKind kind;

  @override
  String toString() => 'NotificationSuppressed($kind)';
}

/// Enforces the notification preferences for every caller, so no call site
/// checks them. The preferences are read at the moment of each call.
class GatedNotificationService
    implements NotificationService, NotificationStatus {
  GatedNotificationService(this.inner, this.prefs);

  final NotificationService inner;
  final Future<NotificationPrefs> Function() prefs;

  final _noTap = ValueNotifier<String?>(null);

  Future<bool> _allowed(int id) async {
    final p = await prefs();
    return switch (notificationKindOf(id)) {
      NotificationKind.budget => p.budgets,
      NotificationKind.bill => p.bills,
      NotificationKind.goal => p.goals,
      null => true,
    };
  }

  @override
  Future<bool> requestPermission() => inner.requestPermission();

  /// Throws [NotificationSuppressed] when the kind is switched off, rather
  /// than returning quietly: `GoalService` stamps `achieved_notified_at` only
  /// after `show` completes, and a quiet return would stamp a goal whose
  /// notification the user never saw.
  @override
  Future<void> show({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    if (!await _allowed(id)) {
      throw NotificationSuppressed(notificationKindOf(id)!);
    }
    return inner.show(id: id, title: title, body: body, payload: payload);
  }

  /// A reminder that is switched off is dropped, and one already pending
  /// under the same id is cancelled.
  @override
  Future<void> schedule({
    required int id,
    required DateTime when,
    required String title,
    required String body,
    String? payload,
  }) async {
    if (!await _allowed(id)) return inner.cancel(id);
    return inner.schedule(
      id: id,
      when: when,
      title: title,
      body: body,
      payload: payload,
    );
  }

  @override
  Future<void> cancel(int id) => inner.cancel(id);

  @override
  Future<void> cancelAll() => inner.cancelAll();

  @override
  Future<bool> isEnabled() async => switch (inner) {
    final NotificationStatus status => await status.isEnabled(),
    _ => true,
  };

  @override
  ValueNotifier<String?> get tapped => switch (inner) {
    final NotificationStatus status => status.tapped,
    _ => _noTap,
  };
}
