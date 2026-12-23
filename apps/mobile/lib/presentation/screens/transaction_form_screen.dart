import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/category_service.dart';
import '../../application/providers.dart';
import '../../application/transaction_service.dart';
import '../../data/database.dart';
import '../../domain/money.dart';
import '../../l10n/l10n.dart';
import '../../core/theme/app_styles.dart';
import '../formats_scope.dart';
import '../theme.dart';
import '../widgets.dart';
import 'categories_screens.dart';
import 'split_and_tags.dart';

const _keys = [
  '1', '2', '3', '4', '5', '6', '7', '8', '9', '.', '0', 'del', //
];

enum _Mode { expense, income, transfer }

/// Add or edit. When adding: amount, then Save; account and category default
/// to the last used ones.
class TransactionFormScreen extends ConsumerStatefulWidget {
  const TransactionFormScreen({super.key, this.editId});

  final int? editId;

  @override
  ConsumerState<TransactionFormScreen> createState() => _FormState();
}

class _FormState extends ConsumerState<TransactionFormScreen> {
  final _payee = TextEditingController();
  final _note = TextEditingController();
  final _tagText = TextEditingController();
  final _split = SplitController();
  String _amount = '';
  _Mode _mode = _Mode.expense;
  int? _account;
  int? _toAccount;
  final _category = <CategoryKind, int>{};
  List<String> _tags = [];
  DateTime? _when;
  TxnDetail? _editing;
  bool _busy = false;

  bool get _isAdjustment => _editing?.type == TxnType.adjustment;

  CategoryKind get _kind =>
      _mode == _Mode.income ? CategoryKind.income : CategoryKind.expense;

  @override
  void initState() {
    super.initState();
    widget.editId == null ? _restoreLastUsed() : _load(widget.editId!);
  }

  Future<void> _restoreLastUsed() async {
    final service = ref.read(transactionServiceProvider);
    final account = await service.lastUsed('last_account');
    final last = {
      for (final kind in CategoryKind.values)
        kind: await service.lastUsed('last_category_${kind.name}'),
    };
    if (!mounted) return;
    setState(() {
      _account ??= account;
      for (final MapEntry(:key, :value) in last.entries) {
        if (value != null) _category.putIfAbsent(key, () => value);
      }
    });
  }

  Future<void> _load(int id) async {
    final detail = await ref.read(transactionServiceProvider).detail(id);
    if (!mounted) return;
    final row = detail.row;
    setState(() {
      _editing = detail;
      _amount = _plain(row.amountCentavos);
      _when = DateTime.fromMillisecondsSinceEpoch(row.occurredAt);
      _note.text = row.note ?? '';
      _payee.text = row.payee ?? '';
      _tags = detail.tags;
      switch (detail.type) {
        case TxnType.transfer:
          _mode = _Mode.transfer;
          final other = detail.other!;
          _account = row.flow == 'out' ? row.accountId : other.accountId;
          _toAccount = row.flow == 'out' ? other.accountId : row.accountId;
        case TxnType.income || TxnType.expense:
          _mode = row.type == 'income' ? _Mode.income : _Mode.expense;
          _account = row.accountId;
          if (row.categoryId case final c?) _category[_kind] = c;
          if (detail.splits.isNotEmpty) {
            _split.load(detail.splits, context.formats);
          }
        case TxnType.adjustment:
          _account = row.accountId;
      }
    });
  }

  /// Keypad form of an amount: `.` as the decimal point, no grouping.
  static String _plain(int centavos) =>
      '${centavos ~/ 100}${Money.fraction(centavos)}';

  @override
  void dispose() {
    _payee.dispose();
    _note.dispose();
    _tagText.dispose();
    _split.dispose();
    super.dispose();
  }

  void _press(String key) {
    var next = _amount;
    if (key == 'del') {
      if (next.isNotEmpty) next = next.substring(0, next.length - 1);
    } else {
      next = next == '0' && key != '.' ? key : '$next$key';
      if (next == '.') next = '0.';
      if (Money.parse(next) == null) return;
    }
    setState(() => _amount = next);
  }

  Future<void> _pickDate(DateTime current) async {
    final date = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (date == null || !mounted) return;
    setState(
      () => _when = DateTime(
        date.year,
        date.month,
        date.day,
        current.hour,
        current.minute,
      ),
    );
  }

  Future<void> _save(
    int? account,
    int? toAccount,
    int? category,
    DateTime when,
  ) async {
    final l10n = context.l10n;
    final amount = Money.parse(_amount) ?? 0;
    final splitting = _split.enabled && _mode != _Mode.transfer;
    final splits = splitting ? _split.lines(context.formats) : null;
    final error = amount <= 0
        ? l10n.pwAmountRequired
        : account == null
        ? l10n.pwAccountCategoryRequired
        : _mode == _Mode.transfer
        ? (toAccount == null || toAccount == account
              ? l10n.pwTwoAccounts
              : null)
        : splitting
        ? (splits == null ||
                  splits.fold(0, (s, l) => s + l.amountCentavos) != amount
              ? l10n.pwSplitMismatch
              : null)
        : (category == null ? l10n.pwAccountCategoryRequired : null);
    if (error != null) {
      pwMessage(context, error);
      return;
    }

    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    final service = ref.read(transactionServiceProvider);
    try {
      if (_mode == _Mode.transfer) {
        final draft = TransferDraft(
          fromAccountId: account!,
          toAccountId: toAccount!,
          amountCentavos: amount,
          occurredAt: when,
          note: _note.text,
        );
        if (_editing case final editing?) {
          await service.updateTransfer(editing.row.transferGroupId!, draft);
        } else {
          await service.createTransfer(draft);
        }
      } else {
        final draft = TxnDraft(
          kind: _kind,
          amountCentavos: amount,
          accountId: account!,
          categoryId: splitting ? null : category,
          splits: splits ?? const [],
          occurredAt: when,
          payee: _payee.text,
          note: _note.text,
          tags: [..._tags, _tagText.text],
        );
        if (widget.editId case final id?) {
          await service.update(id, draft);
        } else {
          if (!splitting &&
              await service.looksDuplicate(
                amountCentavos: amount,
                accountId: account,
                categoryId: category!,
              )) {
            if (!mounted) return;
            if (!await pwConfirm(
              context,
              title: l10n.pwDuplicateTitle,
              body: l10n.pwDuplicateBody,
              action: l10n.pwSaveAnyway,
            )) {
              if (mounted) setState(() => _busy = false);
              return;
            }
          }
          await service.create(draft);
        }
      }
    } on GoalTransferLocked {
      if (!mounted) return;
      setState(() => _busy = false);
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.pwGoalTransferLocked)),
      );
      return;
    } catch (_) {
      // Nothing was saved; the details stay out of the logs.
      if (!mounted) return;
      setState(() => _busy = false);
      messenger.showSnackBar(SnackBar(content: Text(l10n.pwSaveFailed)));
      return;
    }
    if (!mounted) return;
    messenger.showSnackBar(SnackBar(content: Text(l10n.pwSaved)));
    Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final l10n = context.l10n;
    if (!await pwConfirm(
      context,
      title: l10n.pwDeleteTransactionTitle,
      body: l10n.pwDeleteTransactionBody,
      action: l10n.pwDelete,
    )) {
      return;
    }
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(transactionServiceProvider).delete(widget.editId!);
    } on GoalTransferLocked {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.pwGoalTransferLocked)),
      );
      return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _newCategory() async {
    final kind = _kind;
    final id = await Navigator.of(context).push<int>(
      MaterialPageRoute(builder: (_) => CategoryEditScreen(kind: kind)),
    );
    if (id != null && mounted) setState(() => _category[kind] = id);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final editing = widget.editId != null;
    if (editing && _editing == null) return const PwScreen(child: SizedBox());

    final all = ref.watch(allAccountsProvider).value ?? const [];
    // Archived accounts are offered only when the entry already uses them.
    final accounts = [
      for (final a in all)
        if (!a.archived || a.id == _account || a.id == _toAccount) a,
    ];
    final categories = [
      for (final c
          in ref.watch(categoriesProvider).value ?? const <CategoryRow>[])
        if (c.kind == _kind.name &&
            (c.archivedAt == null || c.id == _category[_kind]))
          c,
    ];
    final account = accounts.any((a) => a.id == _account)
        ? _account
        : accounts.firstOrNull?.id;
    final toAccount = accounts.any((a) => a.id == _toAccount)
        ? _toAccount
        : accounts.where((a) => a.id != account).firstOrNull?.id;
    final category = categories.any((c) => c.id == _category[_kind])
        ? _category[_kind]
        : categories.firstOrNull?.id;
    final when = _when ?? ref.read(databaseProvider).now();
    final amount = Money.parse(_amount) ?? 0;
    final title = editing ? l10n.pwEditTransaction : l10n.pwAddTransaction;
    final delete = editing
        ? PwSurface(
            label: l10n.pwDelete,
            onTap: _delete,
            padding: EdgeInsets.zero,
            radius: 24,
            child: const Icon(Icons.delete_outline_rounded),
          )
        : null;

    if (_isAdjustment) {
      // Adjustments can be removed, never edited.
      return PwScreen(
        child: PwList(
          children: [
            PwHeader(l10n.pwAdjustment, action: delete),
            Center(child: PwAmount(amount, size: 52)),
            PwPanel(child: Text(l10n.pwAdjustmentInfo)),
          ],
        ),
      );
    }

    Widget accountPicker(int? selected, ValueChanged<int> onPick) => Semantics(
      container: true,
      label: l10n.pwA11yAccountGroup,
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        alignment: WrapAlignment.center,
        children: [
          for (final a in accounts)
            PwSurface(
              onTap: () => setState(() => onPick(a.id)),
              selected: a.id == selected,
              child: Text(a.name),
            ),
        ],
      ),
    );
    // A transfer stays a transfer, and the others stay what they are.
    final modes = !editing
        ? _Mode.values
        : _mode == _Mode.transfer
        ? [_Mode.transfer]
        : [_Mode.expense, _Mode.income];

    return PwScreen(
      child: PwList(
        children: [
          PwHeader(title, action: delete),
          Row(
            spacing: 8,
            children: [
              for (final mode in modes)
                Expanded(
                  child: PwSurface(
                    onTap: () => setState(() => _mode = mode),
                    selected: mode == _mode,
                    child: Text(switch (mode) {
                      _Mode.expense => l10n.pwExpense,
                      _Mode.income => l10n.pwIncome,
                      _Mode.transfer => l10n.pwTransfer,
                    }),
                  ),
                ),
            ],
          ),
          Center(
            child: Semantics(
              label: l10n.pwA11yAmountEntered(context.formats.money(amount)),
              excludeSemantics: true,
              child: PwAmount(amount, size: 52),
            ),
          ),
          if (_mode == _Mode.transfer) ...[
            Text(l10n.pwFrom, style: TextStyle(color: context.pw.muted)),
            accountPicker(account, (id) => _account = id),
            Text(l10n.pwTo, style: TextStyle(color: context.pw.muted)),
            accountPicker(toAccount, (id) => _toAccount = id),
          ] else ...[
            if (categories.isEmpty)
              PwButton(
                label: l10n.pwAddDefaultCategories,
                onPressed: () =>
                    ref.read(categoryServiceProvider).seedDefaults(),
              )
            else if (!_split.enabled)
              Semantics(
                container: true,
                label: l10n.pwA11yCategoryGroup,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final c in categories)
                      PwSurface(
                        onTap: () => setState(() => _category[_kind] = c.id),
                        selected: c.id == category,
                        child: Text(c.name),
                      ),
                    PwSurface(
                      onTap: _newCategory,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: AppSpacing.s4,
                        children: [
                          const Icon(Icons.add_rounded, size: 18),
                          Flexible(child: Text(l10n.pwNewCategory)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            accountPicker(account, (id) => _account = id),
          ],
          OutlinedButton.icon(
            onPressed: () => _pickDate(when),
            icon: const Icon(Icons.event_rounded),
            label: Text(context.formats.date(when)),
          ),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 2,
            padding: EdgeInsets.zero,
            children: [
              for (final key in _keys)
                PwSurface(
                  label: switch (key) {
                    'del' => l10n.pwDeleteDigit,
                    '.' => l10n.pwA11yDecimalPoint,
                    _ => null,
                  },
                  onTap: () => _press(key),
                  radius: 18,
                  child: key == 'del'
                      ? const Icon(Icons.backspace_outlined)
                      : Text(key, style: const TextStyle(fontSize: 22)),
                ),
            ],
          ),
          PwButton(
            label: l10n.pwSave,
            onPressed: _busy
                ? null
                : () => _save(account, toAccount, category, when),
          ),
          if (_mode != _Mode.transfer) ...[
            SplitEditor(
              controller: _split,
              categories: categories,
              totalCentavos: amount,
              onChanged: () => setState(() {}),
            ),
            TextField(
              controller: _payee,
              decoration: InputDecoration(labelText: l10n.pwPayee),
            ),
          ],
          TextField(
            controller: _note,
            decoration: InputDecoration(labelText: l10n.pwNote),
          ),
          if (_mode != _Mode.transfer)
            TagInput(
              controller: _tagText,
              tags: _tags,
              onChanged: (tags) => setState(() => _tags = tags),
            ),
        ],
      ),
    );
  }
}
