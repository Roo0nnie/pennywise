import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/budget_alerts.dart';
import '../application/providers.dart';
import '../application/settings_service.dart';
import '../l10n/l10n.dart';
import '../platform/notifications.dart';
import 'screens/budgets_screen.dart';
import 'widgets.dart';

/// Sends budget alerts while the app is open and follows a tapped one.
class BudgetAlertsHost extends ConsumerStatefulWidget {
  const BudgetAlertsHost({
    super.key,
    required this.onOpenBudgets,
    required this.child,
  });

  final VoidCallback onOpenBudgets;
  final Widget child;

  @override
  ConsumerState<BudgetAlertsHost> createState() => _BudgetAlertsHostState();
}

class _BudgetAlertsHostState extends ConsumerState<BudgetAlertsHost> {
  late final StreamSubscription<void> _alerts;
  late final AppLifecycleListener _lifecycle;
  ValueNotifier<String?>? _tapped;

  @override
  void initState() {
    super.initState();
    final db = ref.read(databaseProvider);
    final notifications = ref.read(notificationServiceProvider);
    final alerts = BudgetAlerts(
      ref.read(budgetServiceProvider),
      notifications,
      (alert) async {
        // No BuildContext: the alert can outlive the screen that caused it.
        final l10n = deviceLocalizations();
        final formats = (await SettingsService(db).watch().first).formats;
        final progress = alert.progress;
        final name = progress.categoryName ?? l10n.pwBgtOverall;
        final limit = formats.money(progress.limitCentavos);
        return alert.exceeded
            ? (
                l10n.pwBgtExceededTitle,
                l10n.pwBgtExceededBody(
                  name,
                  formats.money(progress.spentCentavos),
                  limit,
                ),
              )
            : (
                l10n.pwBgtWarnTitle,
                l10n.pwBgtWarnBody(name, progress.percent, limit),
              );
      },
    );
    _alerts = alerts.start();
    // A new day or a changed OS setting while the app was in the background.
    _lifecycle = AppLifecycleListener(
      onResume: () {
        ref.invalidate(notificationsEnabledProvider);
        ref.invalidate(budgetsProvider);
        unawaited(alerts.evaluate());
      },
    );
    if (notifications case final NotificationStatus status) {
      _tapped = status.tapped..addListener(_open);
      WidgetsBinding.instance.addPostFrameCallback((_) => _open());
    }
  }

  Future<void> _open() async {
    final payload = _tapped?.value;
    if (!mounted ||
        payload == null ||
        !payload.startsWith(budgetPayloadPrefix)) {
      return;
    }
    _tapped!.value = null;
    final id = int.tryParse(payload.substring(budgetPayloadPrefix.length));
    final all = await ref.read(budgetServiceProvider).progress();
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    widget.onOpenBudgets();
    final budget = all.where((b) => b.row.id == id).firstOrNull;
    if (budget != null) {
      await pwPush(context, BudgetFormScreen(budget: budget));
    }
  }

  @override
  void dispose() {
    _tapped?.removeListener(_open);
    _lifecycle.dispose();
    _alerts.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
