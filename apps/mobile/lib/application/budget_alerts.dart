import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show debugPrint;

import '../data/app_log.dart';
import '../platform/notifications.dart';
import 'budget_service.dart';
import 'gated_notifications.dart';

/// Notification ids of budgets. Each budget owns two, from this base up.
const budgetNotificationBase = 1000000;

int budgetNotificationId(int budgetId, {required bool exceeded}) =>
    budgetNotificationBase + budgetId * 2 + (exceeded ? 1 : 0);

const budgetPayloadPrefix = 'budget:';

typedef BudgetAlertText =
    Future<(String title, String body)> Function(BudgetAlert alert);

/// Notifies when spending reaches a threshold. Runs after a commit, never
/// inside the transaction, whichever service wrote the spending.
class BudgetAlerts {
  BudgetAlerts(this.budgets, this.notifications, this.text);

  final BudgetService budgets;
  final NotificationService notifications;
  final BudgetAlertText text;

  static final _log = AppLog(debugPrint);

  Future<void> evaluate() async {
    try {
      for (final alert in await budgets.evaluateAlerts()) {
        final id = alert.progress.row.id;
        final (title, body) = await text(alert);
        try {
          await notifications.show(
            id: budgetNotificationId(id, exceeded: alert.exceeded),
            title: title,
            body: body,
            payload: '$budgetPayloadPrefix$id',
          );
        } on NotificationSuppressed {
          // Budget alerts are switched off. The flag stays set, so turning
          // them on again does not replay old alerts.
        }
      }
    } catch (error) {
      // A failed notice must not break the app; the save already committed.
      _log.event('budget_alert_failed', {'type': '${error.runtimeType}'});
    }
  }

  /// Evaluates now, then after every change that can move a budget.
  StreamSubscription<void> start() {
    final db = budgets.db;
    unawaited(evaluate());
    return db
        .tableUpdates(
          TableUpdateQuery.onAllTables([
            db.budgets,
            db.txns,
            db.txnSplits,
            db.categories,
          ]),
        )
        .listen((_) => evaluate());
  }
}
