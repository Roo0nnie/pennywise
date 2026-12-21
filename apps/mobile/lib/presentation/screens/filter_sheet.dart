import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/providers.dart';
import '../../application/transaction_service.dart';
import '../../l10n/l10n.dart';
import '../formats_scope.dart';
import '../widgets.dart';
import 'transactions_screen.dart';
import '../amount_input.dart';

/// Edits a [TransactionQuery] and returns it on Apply.
class FilterSheet extends ConsumerStatefulWidget {
  const FilterSheet({super.key, required this.initial});

  final TransactionQuery initial;

  @override
  ConsumerState<FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends ConsumerState<FilterSheet> {
  late DateTime? _from = widget.initial.from;
  late DateTime? _to = widget.initial.to;
  late final _types = {...widget.initial.types};
  late int? _account = widget.initial.accountId;
  late int? _category = widget.initial.categoryId;
  late int? _tag = widget.initial.tagId;
  late final _payee = TextEditingController(text: widget.initial.payee);
  final _min = TextEditingController();
  final _max = TextEditingController();
  bool _filled = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_filled) return;
    _filled = true;
    if (widget.initial.minCentavos case final min?) {
      _min.text = context.formats.number(min);
    }
    if (widget.initial.maxCentavos case final max?) {
      _max.text = context.formats.number(max);
    }
  }

  @override
  void dispose() {
    _payee.dispose();
    _min.dispose();
    _max.dispose();
    super.dispose();
  }

  Future<void> _pickRange() async {
    final range = await showDateRangePicker(
      context: context,
      initialDateRange: _from != null && _to != null
          ? DateTimeRange(start: _from!, end: _to!)
          : null,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (range != null) {
      setState(() {
        _from = range.start;
        _to = range.end;
      });
    }
  }

  void _apply() {
    int? amount(TextEditingController c) =>
        c.text.trim().isEmpty ? null : context.formats.parse(c.text);
    final min = amount(_min), max = amount(_max);
    if ((_min.text.trim().isNotEmpty && min == null) ||
        (_max.text.trim().isNotEmpty && max == null)) {
      setState(() => _error = context.l10n.pwAmountError);
      return;
    }
    Navigator.of(context).pop(
      TransactionQuery(
        from: _from,
        to: _to,
        types: _types,
        accountId: _account,
        categoryId: _category,
        minCentavos: min,
        maxCentavos: max,
        tagId: _tag,
        payee: _payee.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final accounts = ref.watch(allAccountsProvider).value ?? const [];
    final categories = ref.watch(categoriesProvider).value ?? const [];
    final tags = ref.watch(tagsProvider).value ?? const [];

    Widget dropdown(
      String label,
      int? value,
      Iterable<(int, String)> options,
      ValueChanged<int?> onChanged,
    ) => DropdownButtonFormField<int?>(
      initialValue: options.any((o) => o.$1 == value) ? value : null,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [
        DropdownMenuItem(value: null, child: Text(l10n.pwAny)),
        for (final (id, name) in options)
          DropdownMenuItem(value: id, child: Text(name)),
      ],
      onChanged: onChanged,
    );

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.all(20),
        children: [
          OutlinedButton.icon(
            onPressed: _pickRange,
            icon: const Icon(Icons.date_range_rounded),
            label: Text(
              _from == null
                  ? l10n.pwAllDates
                  : '${context.formats.date(_from!)} – '
                        '${context.formats.date(_to!)}',
            ),
          ),
          Wrap(
            spacing: 8,
            children: [
              for (final type in TxnType.values)
                FilterChip(
                  label: Text(txnTypeLabel(l10n, type)),
                  selected: _types.contains(type),
                  onSelected: (on) => setState(
                    () => on ? _types.add(type) : _types.remove(type),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          dropdown(
            l10n.pwAccount,
            _account,
            accounts.map((a) => (a.id, a.name)),
            (v) => _account = v,
          ),
          const SizedBox(height: 12),
          dropdown(
            l10n.pwCategory,
            _category,
            categories.map((c) => (c.id, c.name)),
            (v) => _category = v,
          ),
          const SizedBox(height: 12),
          dropdown(
            l10n.pwTag,
            _tag,
            tags.map((t) => (t.id, t.name)),
            (v) => _tag = v,
          ),
          const SizedBox(height: 12),
          Row(
            spacing: 8,
            children: [
              for (final (controller, label) in [
                (_min, l10n.pwMinAmount),
                (_max, l10n.pwMaxAmount),
              ])
                Expanded(
                  child: TextField(
                    controller: controller,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: amountFormatters(context),
                    decoration: InputDecoration(
                      labelText: label,
                      errorText: _error,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _payee,
            decoration: InputDecoration(labelText: l10n.pwPayeeContains),
          ),
          const SizedBox(height: 16),
          PwButton(label: l10n.pwApply, onPressed: _apply),
        ],
      ),
    );
  }
}
