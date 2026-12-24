import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/account_service.dart';
import '../../application/providers.dart';
import '../../application/transaction_service.dart';
import '../../l10n/l10n.dart';
import '../account_form.dart';
import '../bank_card.dart';
import '../formats_scope.dart';
import '../theme.dart';
import '../wallet_style.dart';
import '../widgets.dart';
import 'transactions_screen.dart';
import '../amount_input.dart';
import '../toast.dart';

/// Active accounts with their balances, and archived ones below.
class AccountsScreen extends ConsumerWidget {
  const AccountsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final all = ref.watch(allAccountsProvider).value ?? const [];

    Widget tile(AccountBalance account) => InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: () => pwPush(context, AccountScreen(id: account.id)),
      child: PwPanel(
        child: PwRow(
          icon: walletIcon(account),
          title: account.name,
          subtitle: accountTypeLabel(l10n, account.type),
          amount: context.formats.money(account.balanceCentavos),
        ),
      ),
    );

    return PwScreen(
      child: PwList(
        children: [
          PwHeader(l10n.pwAccounts),
          for (final a in all.where((a) => !a.archived)) tile(a),
          PwButton(
            label: l10n.pwNewAccount,
            icon: Icons.add_rounded,
            onPressed: () => pwPush(context, const AccountEditScreen()),
          ),
          if (all.any((a) => a.archived)) ...[
            Text(l10n.pwArchived, style: TextStyle(color: context.pw.muted)),
            for (final a in all.where((a) => a.archived)) tile(a),
          ],
        ],
      ),
    );
  }
}

class AccountEditScreen extends StatelessWidget {
  const AccountEditScreen({super.key, this.account});

  final AccountBalance? account;

  @override
  Widget build(BuildContext context) => PwScreen(
    child: PwList(
      children: [
        PwHeader(
          account == null
              ? context.l10n.pwNewAccount
              : context.l10n.pwEditAccount,
        ),
        AccountForm(
          account: account,
          onSaved: () => Navigator.of(context).pop(),
        ),
      ],
    ),
  );
}

/// One account: balance, actions and history.
class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key, required this.id});

  final int id;

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    List<AccountBalance> others,
  ) async {
    final l10n = context.l10n;
    final service = ref.read(accountServiceProvider);
    final used =
        await ref.read(transactionServiceProvider).countForAccount(id) +
        await ref.read(recurringServiceProvider).countForAccount(id);
    if (!context.mounted) return;
    int? target;
    if (used == 0) {
      if (!await pwConfirm(
        context,
        title: l10n.pwDeleteAccountTitle,
        body: l10n.pwCannotUndo,
        action: l10n.pwDelete,
      )) {
        return;
      }
    } else {
      // In use: archive it, or move its transactions first.
      final choice = await showDialog<Object>(
        context: context,
        builder: (context) => SimpleDialog(
          title: Text(l10n.pwAccountInUse(used)),
          children: [
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop('archive'),
              child: Text(l10n.pwArchive),
            ),
            for (final other in others)
              SimpleDialogOption(
                onPressed: () => Navigator.of(context).pop(other.id),
                child: Text(l10n.pwMoveTo(other.name)),
              ),
          ],
        ),
      );
      if (choice == 'archive') return service.setArchived(id, true);
      if (choice is! int) return;
      target = choice;
    }
    try {
      await service.delete(id, reassignTo: target);
    } on TransferConflict {
      if (context.mounted) {
        pwMessage(context, l10n.pwTransferConflict, tone: PwTone.error);
      }
      return;
    }
    if (context.mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final all = ref.watch(allAccountsProvider).value ?? const [];
    final account = all.where((a) => a.id == id).firstOrNull;
    if (account == null) return const PwScreen(child: SizedBox());
    final profileName = ref.watch(profileProvider).value?.username ?? '';
    final query = TransactionQuery(accountId: id);
    final history =
        ref.watch(transactionsProvider((query, 5))).value ?? const [];

    return PwScreen(
      child: PwList(
        children: [
          PwHeader(account.name),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: BankCard(
                name: account.name,
                holder: cardHolderName(account, profileName),
                identity: account.card,
                balanceCentavos: account.balanceCentavos,
                color: walletColor(account),
                brand: account.brand,
                icon: walletIcon(account),
                excluded: account.excludeFromTotal,
              ),
            ),
          ),
          Center(
            child: Text(
              l10n.pwCardFlipHint,
              style: TextStyle(fontSize: 12, color: context.pw.muted),
            ),
          ),
          PwButton(
            label: l10n.pwReconcile,
            onPressed: () => pwPush(context, ReconcileScreen(id: id)),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              PwSurface(
                onTap: () =>
                    pwPush(context, AccountEditScreen(account: account)),
                child: Text(l10n.pwEdit),
              ),
              PwSurface(
                onTap: () => ref
                    .read(accountServiceProvider)
                    .setArchived(id, !account.archived),
                child: Text(
                  account.archived ? l10n.pwUnarchive : l10n.pwArchive,
                ),
              ),
              PwSurface(
                onTap: () => _delete(context, ref, [
                  for (final a in all)
                    if (a.id != id && !a.archived) a,
                ]),
                child: Text(l10n.pwDelete),
              ),
            ],
          ),
          if (history.isNotEmpty)
            PwPanel(
              child: Column(
                children: [
                  for (final txn in history) TransactionRow(txn),
                  TextButton(
                    onPressed: () =>
                        pwPush(context, TransactionsScreen(initial: query)),
                    child: Text(l10n.pwSeeAll),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Enter the real balance; the difference becomes an adjustment.
class ReconcileScreen extends ConsumerStatefulWidget {
  const ReconcileScreen({super.key, required this.id});

  final int id;

  @override
  ConsumerState<ReconcileScreen> createState() => _ReconcileState();
}

class _ReconcileState extends ConsumerState<ReconcileScreen> {
  final _actual = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _actual.dispose();
    super.dispose();
  }

  int? _parse() {
    var text = _actual.text.trim();
    final negative = text.startsWith('-');
    if (negative) text = text.substring(1);
    final value = context.formats.parse(text);
    return value == null ? null : (negative ? -value : value);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final account = (ref.watch(allAccountsProvider).value ?? const [])
        .where((a) => a.id == widget.id)
        .firstOrNull;
    final actual = _parse();
    final difference = actual == null || account == null
        ? null
        : actual - account.balanceCentavos;
    return PwScreen(
      child: PwList(
        children: [
          PwHeader(l10n.pwReconcile),
          if (account != null)
            PwPanel(
              child: Text(
                l10n.pwCurrentBalance(
                  context.formats.money(account.balanceCentavos),
                ),
              ),
            ),
          TextField(
            controller: _actual,
            keyboardType: const TextInputType.numberWithOptions(
              decimal: true,
              signed: true,
            ),
            inputFormatters: amountFormatters(context, allowNegative: true),
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: l10n.pwActualBalance,
              prefixText: '₱ ',
            ),
          ),
          if (difference != null)
            Text(
              l10n.pwDifference(context.formats.money(difference)),
              textAlign: TextAlign.center,
            ),
          PwButton(
            label: l10n.pwConfirm,
            onPressed: actual == null || _busy
                ? null
                : () async {
                    setState(() => _busy = true);
                    await ref
                        .read(transactionServiceProvider)
                        .reconcile(widget.id, actual);
                    if (context.mounted) Navigator.of(context).pop();
                  },
          ),
        ],
      ),
    );
  }
}
