import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/insights_providers.dart';
import '../../application/insights_service.dart';
import '../../application/providers.dart';
import '../../l10n/l10n.dart';
import '../formats_scope.dart';
import '../screens/budgets_screen.dart';
import '../theme.dart';
import '../widgets.dart';

/// IN-2: the budgets nearest their limit, or a prompt to create one.
class BudgetStatusCard extends ConsumerWidget {
  const BudgetStatusCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final all = ref.watch(budgetsProvider).value;
    if (all == null) return const SizedBox.shrink();
    final rows = dashboardBudgets(all, ref.read(databaseProvider).now());
    return PwPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Text(
            l10n.pwInsBudgetStatus,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (rows.isEmpty) ...[
            Text(
              l10n.pwInsNoBudgets,
              style: TextStyle(color: context.pw.muted),
            ),
            PwSurface(
              onTap: () => pwPush(context, const BudgetFormScreen()),
              child: Text(l10n.pwInsCreateBudget),
            ),
          ] else
            for (final row in rows) BudgetCard(row),
        ],
      ),
    );
  }
}

/// IN-5: savings rate against the period before, and the month-end
/// projection while the month is still running.
class SavingsCard extends ConsumerStatefulWidget {
  const SavingsCard({super.key});

  @override
  ConsumerState<SavingsCard> createState() => _SavingsCardState();
}

class _SavingsCardState extends ConsumerState<SavingsCard> {
  bool _previous = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final pw = context.pw;
    final formats = context.formats;
    final summary = ref.watch(savingsProvider(_previous)).value;
    final change = summary?.changePoints;
    final projected = summary?.projectedExpenseCentavos;
    return PwPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Text(
            l10n.pwInsSavingsRate,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: Text(l10n.pwInsThisMonth),
                selected: !_previous,
                onSelected: (_) => setState(() => _previous = false),
              ),
              ChoiceChip(
                label: Text(l10n.pwInsLastMonth),
                selected: _previous,
                onSelected: (_) => setState(() => _previous = true),
              ),
            ],
          ),
          if (summary != null) ...[
            Text(
              summary.ratePercent == null
                  ? l10n.pwInsNoRate
                  : l10n.pwInsRatePercent(summary.ratePercent!),
              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700),
            ),
            if (change != null)
              Text(
                l10n.pwInsRateChange(change > 0 ? '+$change' : '$change'),
                style: TextStyle(
                  color: change >= 0 ? pw.up : pw.over,
                  fontWeight: FontWeight.w600,
                ),
              ),
            if (projected != null)
              Text(
                l10n.pwInsProjected(formats.money(projected)),
                style: TextStyle(color: pw.dim),
              ),
          ],
        ],
      ),
    );
  }
}

/// IN-6: up to three plain-language insights.
class InsightsCard extends ConsumerWidget {
  const InsightsCard({super.key});

  static String text(
    AppLocalizations l10n,
    Insight insight,
    String Function(int) money,
  ) => switch (insight) {
    CategoryChange(:final name, :final percent) =>
      percent >= 0
          ? l10n.pwInsCategoryUp(name, percent)
          : l10n.pwInsCategoryDown(name, -percent),
    BudgetOverrun(:final name, :final overrunCentavos) =>
      name == null
          ? l10n.pwInsOverrunOverall(money(overrunCentavos))
          : l10n.pwInsOverrun(name, money(overrunCentavos)),
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final insights = ref.watch(dashboardInsightsProvider).value;
    if (insights == null) return const SizedBox.shrink();
    return PwPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Text(
            l10n.pwInsInsights,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (insights.isEmpty)
            Text(
              l10n.pwInsNoInsights,
              style: TextStyle(color: context.pw.muted),
            ),
          for (final insight in insights)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                Icon(
                  insight is BudgetOverrun
                      ? Icons.warning_amber_rounded
                      : Icons.insights_rounded,
                  size: 18,
                  color: insight is BudgetOverrun
                      ? context.pw.over
                      : context.pw.accent,
                ),
                Expanded(
                  child: Text(text(l10n, insight, context.formats.money)),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
