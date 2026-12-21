import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/providers.dart';
import '../../application/transaction_service.dart';
import '../../l10n/l10n.dart';
import '../formats_scope.dart';
import '../insights/dashboard_cards.dart';
import '../insights/spending_screen.dart';
import '../insights/trend_screen.dart';
import '../theme.dart';
import '../widgets.dart';
import 'transaction_form_screen.dart';
import '../tour/guided_tour.dart';
import 'transactions_screen.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key, required this.onSeeAll, this.tourKeys});

  final VoidCallback onSeeAll;

  /// Where the guided tour points on this screen.
  final TourKeys? tourKeys;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final pw = context.pw;
    final name = ref.watch(profileProvider).value?.username ?? '';
    final accounts = ref.watch(accountsProvider).value ?? const [];
    final totals = ref.watch(monthTotalsProvider).value ?? const PeriodTotals();
    final recent =
        ref.watch(transactionsProvider((const TransactionQuery(), 5))).value ??
        const [];
    final total = accounts.fold(0, (sum, a) => sum + a.balanceCentavos);

    Widget stat(String label, int value, IconData icon, Color color) =>
        Expanded(
          child: MergeSemantics(
            child: PwPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ExcludeSemantics(child: Icon(icon, size: 16, color: color)),
                  Text(label, style: TextStyle(fontSize: 12, color: pw.dim)),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      context.formats.money(value),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );

    return PwList(
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.pwGreeting,
              style: TextStyle(fontSize: 12, color: pw.dim),
            ),
            Text(name, style: Theme.of(context).textTheme.titleMedium),
          ],
        ),
        // The balance and the three totals, shown together by the tour.
        Column(
          key: tourKeys?.balance,
          spacing: 16,
          children: [
            Column(
              children: [
                Text(l10n.pwTotalBalance, style: TextStyle(color: pw.dim)),
                PwAmount(total),
              ],
            ),
            Row(
              spacing: 8,
              children: [
                stat(
                  l10n.pwIncome,
                  totals.incomeCentavos,
                  Icons.south_rounded,
                  pw.up,
                ),
                stat(
                  l10n.pwExpenses,
                  totals.expenseCentavos,
                  Icons.north_rounded,
                  pw.over,
                ),
                stat(
                  l10n.pwNet,
                  totals.netCentavos,
                  Icons.swap_horiz_rounded,
                  pw.accent,
                ),
              ],
            ),
          ],
        ),
        PwButton(
          key: tourKeys?.addButton,
          label: l10n.pwAddTransaction,
          icon: Icons.add_rounded,
          onPressed: () => pwPush(context, const TransactionFormScreen()),
        ),
        PwPanel(
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.pwRecent,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  TextButton(onPressed: onSeeAll, child: Text(l10n.pwSeeAll)),
                ],
              ),
              if (recent.isEmpty)
                Text(l10n.pwNoTransactions, style: TextStyle(color: pw.muted)),
              for (final txn in recent) TransactionRow(txn),
            ],
          ),
        ),
        const BudgetStatusCard(),
        const SavingsCard(),
        const InsightsCard(),
        Row(
          spacing: 8,
          children: [
            Expanded(
              child: PwSurface(
                onTap: () => pwPush(context, const SpendingScreen()),
                child: Text(
                  l10n.pwInsSpendingTitle,
                  textAlign: TextAlign.center,
                ),
              ),
            ),
            Expanded(
              child: PwSurface(
                onTap: () => pwPush(context, const TrendScreen()),
                child: Text(l10n.pwInsTrendTitle, textAlign: TextAlign.center),
              ),
            ),
          ],
        ),
        Center(
          child: Text(
            l10n.pwSchemaVersion(ref.watch(databaseProvider).schemaVersion),
            style: TextStyle(fontSize: 11, color: pw.muted),
          ),
        ),
      ],
    );
  }
}
