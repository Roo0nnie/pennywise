import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/account_service.dart';
import '../../application/providers.dart';
import '../../application/transaction_service.dart';
import '../../l10n/l10n.dart';
import '../account_form.dart';
import '../formats_scope.dart';
import '../insights/dashboard_cards.dart';
import '../insights/spending_screen.dart';
import '../insights/trend_screen.dart';
import '../theme.dart';
import '../wallet_card.dart';
import '../widgets.dart';
import 'accounts_screens.dart';
import 'transaction_form_screen.dart';
import '../tour/guided_tour.dart';
import 'transactions_screen.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({
    super.key,
    required this.onSeeAll,
    this.onTour,
    this.tourKeys,
  });

  final VoidCallback onSeeAll;

  /// Shows the guided tour again. Null hides the help button.
  final VoidCallback? onTour;

  /// Where the guided tour points on this screen.
  final TourKeys? tourKeys;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final pw = context.pw;
    final name = ref.watch(profileProvider).value?.username ?? '';
    final wallets = ref.watch(accountsProvider).value ?? const [];
    final totals = ref.watch(monthTotalsProvider).value ?? const PeriodTotals();
    final recent =
        ref.watch(transactionsProvider((const TransactionQuery(), 5))).value ??
        const [];
    final total = totalBalance(wallets);
    final formats = context.formats;

    Widget chip(String label, int value, IconData icon) => Expanded(
      child: MergeSemantics(
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white.withAlpha(38),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ExcludeSemantics(
                child: Icon(icon, size: 16, color: Colors.white),
              ),
              Text(
                label,
                style: const TextStyle(fontSize: 12, color: Colors.white70),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  formats.money(value),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    final balanceCard = Container(
      key: tourKeys?.balance,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1B66E8), Color(0xFF0A3794)],
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x660A3794),
            blurRadius: 24,
            offset: Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 16,
        children: [
          Semantics(
            label: '${l10n.pwTotalBalance} ${formats.money(total)}',
            excludeSemantics: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.pwTotalBalance,
                  style: const TextStyle(color: Colors.white70),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text.rich(
                    TextSpan(
                      text: '${total < 0 ? '−' : ''}₱${formats.whole(total)}',
                      children: [
                        TextSpan(
                          text: formats.fraction(total),
                          style: const TextStyle(color: Color(0xFFBBD4FF)),
                        ),
                      ],
                    ),
                    style: const TextStyle(
                      fontSize: 40,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Row(
            spacing: 8,
            children: [
              chip(l10n.pwIncome, totals.incomeCentavos, Icons.south_rounded),
              chip(
                l10n.pwExpenses,
                totals.expenseCentavos,
                Icons.north_rounded,
              ),
              chip(l10n.pwNet, totals.netCentavos, Icons.swap_horiz_rounded),
            ],
          ),
        ],
      ),
    );

    final walletRow = Column(
      key: tourKeys?.wallets,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  l10n.pwAccounts,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ),
            TextButton(
              onPressed: () => pwPush(context, const AccountsScreen()),
              child: Text(l10n.pwWalletManage),
            ),
          ],
        ),
        const SizedBox(height: 4),
        // The cards scroll sideways; the row is as tall as its tallest card.
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                for (final wallet in wallets)
                  WalletCard.of(
                    context,
                    wallet,
                    typeLabel: (type) => accountTypeLabel(l10n, type),
                    onTap: () => pwPush(context, AccountScreen(id: wallet.id)),
                  ),
                AddWalletCard(
                  onTap: () => pwPush(context, const AccountEditScreen()),
                ),
              ],
            ),
          ),
        ),
      ],
    );

    return PwList(
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.pwGreeting,
                    style: TextStyle(fontSize: 12, color: pw.dim),
                  ),
                  Text(name, style: Theme.of(context).textTheme.titleMedium),
                ],
              ),
            ),
            if (onTour != null)
              IconButton(
                tooltip: l10n.pwTourHelp,
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                onPressed: onTour,
                icon: const Icon(Icons.help_outline_rounded),
              ),
          ],
        ),
        balanceCard,
        walletRow,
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
