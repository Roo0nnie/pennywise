import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/providers.dart';
import '../../application/transaction_service.dart';
import '../../l10n/l10n.dart';
import '../formats_scope.dart';
import '../theme.dart';
import '../widgets.dart';
import 'filter_sheet.dart';
import 'transaction_form_screen.dart';

String txnTypeLabel(AppLocalizations l10n, TxnType type) => switch (type) {
  TxnType.income => l10n.pwIncome,
  TxnType.expense => l10n.pwExpense,
  TxnType.transfer => l10n.pwTransfer,
  TxnType.adjustment => l10n.pwAdjustment,
};

/// One row per transaction, shared by Home and the lists. Tap to edit.
class TransactionRow extends StatelessWidget {
  const TransactionRow(this.txn, {super.key});

  final TxnView txn;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final time = MaterialLocalizations.of(
      context,
    ).formatTimeOfDay(TimeOfDay.fromDateTime(txn.occurredAt));
    final kind = switch (txn.type) {
      TxnType.transfer => l10n.pwTransfer,
      TxnType.adjustment => l10n.pwAdjustment,
      _ => txn.isSplit ? l10n.pwSplit : txn.categoryName ?? '',
    };
    final neutral = txn.type == TxnType.transfer;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => pwPush(context, TransactionFormScreen(editId: txn.id)),
      child: PwRow(
        icon: switch (txn.type) {
          TxnType.transfer => Icons.swap_horiz_rounded,
          TxnType.adjustment => Icons.tune_rounded,
          _ => categoryIcons[txn.categoryIcon] ?? Icons.category_rounded,
        },
        title: txn.payee ?? kind,
        subtitle: [
          kind,
          txn.accountName,
          time,
          for (final tag in txn.tags) '#$tag',
        ].join(' · '),
        amount:
            '${txn.isInflow ? '+' : '−'}'
            '${context.formats.money(txn.amountCentavos)}',
        amountColor: neutral
            ? context.pw.accent
            : txn.isInflow
            ? context.pw.up
            : null,
      ),
    );
  }
}

/// Transactions grouped by day, newest first, with filters.
class TransactionsScreen extends ConsumerStatefulWidget {
  const TransactionsScreen({
    super.key,
    this.initial = const TransactionQuery(),
  });

  final TransactionQuery initial;

  @override
  ConsumerState<TransactionsScreen> createState() => _TransactionsState();
}

class _TransactionsState extends ConsumerState<TransactionsScreen> {
  static const _page = 200;

  late TransactionQuery _query = widget.initial;
  int _limit = _page;
  List<TxnView> _shown = const [];

  void _apply(TransactionQuery query) => setState(() {
    _query = query;
    _limit = _page;
    _shown = const [];
  });

  Future<void> _openFilters() async {
    final next = await showModalBottomSheet<TransactionQuery>(
      context: context,
      isScrollControlled: true,
      builder: (_) => FilterSheet(initial: _query),
    );
    if (next != null) _apply(next);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // Keeps the old page on screen while the next one loads.
    final loaded = ref.watch(transactionsProvider((_query, _limit))).value;
    if (loaded != null) _shown = loaded;

    // Flat list of day headers and rows, so only visible ones are built.
    final items = <Object>[];
    DateTime? day;
    for (final txn in _shown) {
      final date = DateUtils.dateOnly(txn.occurredAt);
      if (date != day) items.add(day = date);
      items.add(txn);
    }

    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Row(
          children: [
            if (Navigator.of(context).canPop()) const BackButton(),
            Expanded(
              child: Text(
                l10n.pwTransactions,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
            IconButton(
              tooltip: l10n.pwFilter,
              onPressed: _openFilters,
              icon: const Icon(Icons.filter_list_rounded),
            ),
          ],
        ),
        if (!_query.isEmpty)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (label, without) in _chips(context))
                InputChip(label: Text(label), onDeleted: () => _apply(without)),
              ActionChip(
                label: Text(l10n.pwClearFilters),
                onPressed: () => _apply(const TransactionQuery()),
              ),
            ],
          ),
        if (items.isEmpty && loaded != null)
          Text(_query.isEmpty ? l10n.pwNoTransactions : l10n.pwNoMatches),
      ],
    );

    final list = ListView.builder(
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        24 + MediaQuery.paddingOf(context).bottom,
      ),
      itemCount: items.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) return header;
        // Reaching the end asks for the next page.
        if (index == items.length && _shown.length == _limit) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _shown.length == _limit) {
              setState(() => _limit += _page);
            }
          });
        }
        final item = items[index - 1];
        if (item is TxnView) return TransactionRow(item);
        return Padding(
          padding: const EdgeInsets.only(top: 20, bottom: 4),
          child: Text(
            context.formats.date(item as DateTime),
            style: TextStyle(color: context.pw.muted),
          ),
        );
      },
    );
    return Navigator.of(context).canPop() ? PwScreen(child: list) : list;
  }

  /// Label of each active filter and the query without it.
  List<(String, TransactionQuery)> _chips(BuildContext context) {
    final l10n = context.l10n;
    final formats = context.formats;
    final q = _query;
    final accounts = ref.watch(allAccountsProvider).value ?? const [];
    final categories = ref.watch(categoriesProvider).value ?? const [];
    final tags = ref.watch(tagsProvider).value ?? const [];
    String date(DateTime? d) => d == null ? '…' : formats.date(d);
    String amount(int? c) => c == null ? '…' : formats.money(c);
    return [
      if (q.from != null || q.to != null)
        ('${date(q.from)} – ${date(q.to)}', _without(q, dates: true)),
      if (q.types.isNotEmpty)
        (
          q.types.map((t) => txnTypeLabel(l10n, t)).join(', '),
          _without(q, types: true),
        ),
      if (q.accountId != null)
        (
          accounts.where((a) => a.id == q.accountId).firstOrNull?.name ?? '',
          _without(q, account: true),
        ),
      if (q.categoryId != null)
        (
          categories.where((c) => c.id == q.categoryId).firstOrNull?.name ?? '',
          _without(q, category: true),
        ),
      if (q.minCentavos != null || q.maxCentavos != null)
        (
          '${amount(q.minCentavos)} – ${amount(q.maxCentavos)}',
          _without(q, amounts: true),
        ),
      if (q.tagId != null)
        (
          '#${tags.where((t) => t.id == q.tagId).firstOrNull?.name ?? ''}',
          _without(q, tag: true),
        ),
      if (q.payee.isNotEmpty) ('“${q.payee}”', _without(q, payee: true)),
    ];
  }

  static TransactionQuery _without(
    TransactionQuery q, {
    bool dates = false,
    bool types = false,
    bool account = false,
    bool category = false,
    bool amounts = false,
    bool tag = false,
    bool payee = false,
  }) => TransactionQuery(
    from: dates ? null : q.from,
    to: dates ? null : q.to,
    types: types ? const {} : q.types,
    accountId: account ? null : q.accountId,
    categoryId: category ? null : q.categoryId,
    minCentavos: amounts ? null : q.minCentavos,
    maxCentavos: amounts ? null : q.maxCentavos,
    tagId: tag ? null : q.tagId,
    payee: payee ? '' : q.payee,
  );
}
