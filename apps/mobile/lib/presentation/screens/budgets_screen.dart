import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/budget_alerts.dart';
import '../../application/budget_service.dart';
import '../../application/category_service.dart';
import '../../application/providers.dart';
import '../../core/theme/app_styles.dart';
import '../../data/database.dart';
import '../../l10n/l10n.dart';
import '../../platform/notifications.dart';
import '../formats_scope.dart';
import '../theme.dart';
import '../widgets.dart';
import '../amount_input.dart';
import '../toast.dart';

/// False only when the OS blocks notifications.
final notificationsEnabledProvider = FutureProvider.autoDispose((ref) async {
  final service = ref.watch(notificationServiceProvider);
  return service is! NotificationStatus ||
      await (service as NotificationStatus).isEnabled();
});

/// Spending reached the budget's own warning level, or passed the limit.
bool _needsAttention(BudgetProgress b) =>
    b.isOver || b.percent >= b.row.warnPct;

/// The budgets tab: progress of every budget, current periods first and the
/// fullest at the top.
class BudgetsScreen extends ConsumerStatefulWidget {
  const BudgetsScreen({super.key});

  @override
  ConsumerState<BudgetsScreen> createState() => _BudgetsState();
}

class _BudgetsState extends ConsumerState<BudgetsScreen> {
  final _search = TextEditingController();
  bool _attentionOnly = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _copy() async {
    final l10n = context.l10n;
    await ref.read(notificationServiceProvider).requestPermission();
    ref.invalidate(notificationsEnabledProvider);
    final result = await ref.read(budgetServiceProvider).copyPrevious();
    if (!mounted) return;
    pwMessage(
      context,
      result.created > 0
          ? l10n.pwBgtCopied(result.created)
          : result.found > 0
          ? l10n.pwBgtAlreadyCopied
          : l10n.pwBgtNothingToCopy,
      tone: result.created > 0 ? PwTone.success : PwTone.info,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final budgets = ref.watch(budgetsProvider).value;
    final enabled = ref.watch(notificationsEnabledProvider).value ?? true;
    final now = ref.read(databaseProvider).now();
    final all = budgets ?? const <BudgetProgress>[];
    final attention = all
        .where((b) => b.period.contains(now) && _needsAttention(b))
        .length;
    // The filter goes away with the last budget that needed it.
    final attentionOnly = _attentionOnly && attention > 0;
    final query = _search.text.trim().toLowerCase();
    final shown = [
      for (final b in all)
        if ((b.categoryName ?? l10n.pwBgtOverall).toLowerCase().contains(
              query,
            ) &&
            (!attentionOnly || (b.period.contains(now) && _needsAttention(b))))
          b,
    ]..sort((a, b) => b.percent.compareTo(a.percent));
    final groups = [
      (l10n.pwBgtCurrent, shown.where((b) => b.period.contains(now)).toList()),
      (
        l10n.pwBgtUpcoming,
        shown.where((b) => b.period.start.isAfter(now)).toList(),
      ),
      (
        l10n.pwBgtPast,
        shown.where((b) => !b.period.endExclusive.isAfter(now)).toList(),
      ),
    ];
    return PwList(
      children: [
        PwTitleBar(
          title: l10n.pwBudgets,
          actionLabel: l10n.pwBgtNew,
          onAction: () => pwPush(context, const BudgetFormScreen()),
        ),
        if (!enabled && all.isNotEmpty)
          PwPanel(
            child: Row(
              spacing: AppSpacing.inline,
              children: [
                Icon(Icons.notifications_off_rounded, color: context.pw.over),
                Expanded(child: Text(l10n.pwBgtDenied)),
              ],
            ),
          ),
        if (all.isNotEmpty)
          PwSearchField(
            controller: _search,
            hint: l10n.pwBgtSearch,
            onChanged: (_) => setState(() {}),
          ),
        if (attention > 0)
          Wrap(
            spacing: AppSpacing.item,
            runSpacing: AppSpacing.item,
            children: [
              PwSurface(
                selected: !attentionOnly,
                onTap: () => setState(() => _attentionOnly = false),
                child: Text(l10n.pwBgtFilterAll),
              ),
              PwSurface(
                selected: attentionOnly,
                onTap: () => setState(() => _attentionOnly = true),
                child: Text(l10n.pwBgtAttention(attention)),
              ),
            ],
          ),
        if (budgets != null && budgets.isEmpty)
          PwPanel(child: Text(l10n.pwBgtEmpty))
        else if (budgets != null && shown.isEmpty)
          PwPanel(child: Text(l10n.pwSearchEmpty(_search.text.trim()))),
        for (final (title, list) in groups)
          if (list.isNotEmpty) ...[
            Text(title, style: TextStyle(color: context.pw.muted)),
            for (final budget in list) BudgetCard(budget),
          ],
        PwSurface(onTap: _copy, child: Text(l10n.pwBgtCopy)),
      ],
    );
  }
}

class BudgetCard extends StatelessWidget {
  const BudgetCard(this.budget, {super.key});

  final BudgetProgress budget;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final pw = context.pw;
    final formats = context.formats;
    final near = !budget.isOver && _needsAttention(budget);
    final color = budget.isOver
        ? pw.over
        : near
        ? pw.warn
        : pw.accent;
    final muted = TextStyle(fontSize: 12, color: pw.muted);
    return PwSurface(
      onTap: () => pwPush(context, BudgetFormScreen(budget: budget)),
      padding: AppInsets.card,
      child: SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.item,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpacing.item,
              runSpacing: AppSpacing.item,
              children: [
                Text(
                  budget.categoryName ?? l10n.pwBgtOverall,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (budget.isOver)
                  PwPill(l10n.pwBgtOver, color: pw.over)
                else if (near)
                  PwPill(l10n.pwBgtNear, color: pw.warn),
              ],
            ),
            Text(
              l10n.pwBgtRemaining(formats.money(budget.remainingCentavos)),
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: budget.isOver ? pw.over : null,
              ),
            ),
            LinearProgressIndicator(
              value: (budget.spentCentavos / budget.limitCentavos).clamp(0, 1),
              color: color,
              backgroundColor: pw.glassLine,
              minHeight: 8,
              borderRadius: BorderRadius.circular(4),
            ),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: AppSpacing.item,
              children: [
                Text(
                  l10n.pwBgtSpent(
                    formats.money(budget.spentCentavos),
                    formats.money(budget.limitCentavos),
                  ),
                  style: muted,
                ),
                Text(
                  l10n.pwBgtPercent(budget.percent),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ],
            ),
            Text(
              l10n.pwBgtRange(
                formats.date(budget.period.start),
                formats.date(budget.period.end),
              ),
              style: muted,
            ),
            if (budget.row.rolloverInCentavos > 0)
              Text(
                l10n.pwBgtRolled(formats.money(budget.row.rolloverInCentavos)),
                style: muted,
              ),
          ],
        ),
      ),
    );
  }
}

/// Create, edit or delete one budget.
class BudgetFormScreen extends ConsumerStatefulWidget {
  const BudgetFormScreen({super.key, this.budget});

  final BudgetProgress? budget;

  @override
  ConsumerState<BudgetFormScreen> createState() => _BudgetFormState();
}

class _BudgetFormState extends ConsumerState<BudgetFormScreen> {
  BudgetRow? get _row => widget.budget?.row;

  final _limit = TextEditingController();
  late final _warn = TextEditingController(text: '${_row?.warnPct ?? 80}');
  late int? _category = _row?.categoryId;
  late PeriodType _type = widget.budget?.type ?? PeriodType.monthly;
  late bool _rollover = _row?.rollover ?? false;
  late DateTime? _start = widget.budget?.period.start;
  late DateTime? _end = widget.budget?.period.end;
  String? _limitError;
  String? _warnError;
  String? _error;
  bool _busy = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_row case final row? when _limit.text.isEmpty) {
      _limit.text = context.formats.number(row.limitCentavos);
    }
  }

  @override
  void dispose() {
    _limit.dispose();
    _warn.dispose();
    super.dispose();
  }

  Future<void> _pick({required bool start}) async {
    final today = dayOf(ref.read(databaseProvider).now());
    final picked = await showDatePicker(
      context: context,
      initialDate: (start ? _start : _end ?? _start) ?? today,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    setState(() {
      _error = null;
      if (start) {
        _start = picked;
      } else {
        _end = picked;
      }
    });
  }

  Future<void> _save() async {
    final l10n = context.l10n;
    final limit = context.formats.parse(_limit.text);
    final warn = int.tryParse(_warn.text.trim());
    final custom = _type == PeriodType.custom;
    final start = _start;
    final end = _end;
    final badDates =
        custom && (start == null || end == null || end.isBefore(start));
    setState(() {
      _limitError = limit == null || limit <= 0 ? l10n.pwAmountError : null;
      _warnError = warn == null || warn < 1 || warn > 100
          ? l10n.pwBgtWarnError
          : null;
      _error = badDates ? l10n.pwBgtDatesError : null;
    });
    if (_limitError != null || _warnError != null || badDates) return;
    setState(() => _busy = true);
    final service = ref.read(budgetServiceProvider);
    final period = custom ? Period(start!, end!) : null;
    try {
      // Asked before saving, so an alert that is already due can be shown.
      await ref.read(notificationServiceProvider).requestPermission();
      ref.invalidate(notificationsEnabledProvider);
      if (_row case final row?) {
        await service.update(
          row.id,
          limitCentavos: limit!,
          warnPct: warn!,
          rollover: _rollover,
          custom: period,
        );
      } else {
        await service.create(
          categoryId: _category,
          type: _type,
          limitCentavos: limit!,
          warnPct: warn!,
          rollover: _rollover,
          custom: period,
        );
      }
    } on BudgetOverlap {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = l10n.pwBgtOverlap;
        });
      }
      return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _delete(int id) async {
    final l10n = context.l10n;
    if (!await pwConfirm(
      context,
      title: l10n.pwBgtDeleteTitle,
      body: l10n.pwCannotUndo,
      action: l10n.pwDelete,
    )) {
      return;
    }
    await ref.read(budgetServiceProvider).delete(id);
    final notifications = ref.read(notificationServiceProvider);
    for (final exceeded in [false, true]) {
      await notifications.cancel(budgetNotificationId(id, exceeded: exceeded));
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final row = _row;
    final categories =
        ref.watch(categoriesProvider).value ?? const <CategoryRow>[];
    final expenses = [
      for (final c in categories)
        if (c.kind == CategoryKind.expense.name &&
            (c.archivedAt == null || c.id == _category))
          c,
    ];
    final types = [
      (PeriodType.monthly, l10n.pwBgtMonthly),
      (PeriodType.weekly, l10n.pwBgtWeekly),
      (PeriodType.custom, l10n.pwBgtCustom),
    ];

    Widget date(String label, DateTime? value, {required bool start}) =>
        PwSurface(
          onTap: () => _pick(start: start),
          child: Row(
            children: [
              Expanded(child: Text(label)),
              if (value != null) Text(context.formats.date(value)),
              const Icon(Icons.calendar_today_rounded, size: 18),
            ],
          ),
        );

    return PwScreen(
      child: PwList(
        children: [
          PwHeader(row == null ? l10n.pwBgtNew : l10n.pwBgtEdit),
          if (row == null)
            DropdownButtonFormField<int?>(
              key: ValueKey(expenses.length),
              initialValue: _category,
              isExpanded: true,
              decoration: InputDecoration(labelText: l10n.pwBgtCategory),
              items: [
                DropdownMenuItem(value: null, child: Text(l10n.pwBgtOverall)),
                for (final c in expenses)
                  DropdownMenuItem(value: c.id, child: Text(c.name)),
              ],
              onChanged: (v) => setState(() {
                _category = v;
                _error = null;
              }),
            )
          else
            Text(
              widget.budget!.categoryName ?? l10n.pwBgtOverall,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          if (row == null)
            Row(
              spacing: 8,
              children: [
                for (final (type, label) in types)
                  Expanded(
                    child: PwSurface(
                      selected: type == _type,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      onTap: () => setState(() {
                        _type = type;
                        _error = null;
                      }),
                      child: Text(label),
                    ),
                  ),
              ],
            ),
          if (_type == PeriodType.custom) ...[
            date(l10n.pwBgtStart, _start, start: true),
            date(l10n.pwBgtEnd, _end, start: false),
          ],
          if (_error case final error?)
            Text(error, style: TextStyle(color: context.pw.over)),
          TextField(
            controller: _limit,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: amountFormatters(context),
            decoration: InputDecoration(
              labelText: l10n.pwBgtLimit,
              errorText: _limitError,
            ),
          ),
          TextField(
            controller: _warn,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: l10n.pwBgtWarn,
              errorText: _warnError,
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.pwBgtRollover),
            value: _rollover,
            onChanged: (v) => setState(() => _rollover = v),
          ),
          PwButton(label: l10n.pwSave, onPressed: _busy ? null : _save),
          if (row != null)
            PwSurface(onTap: () => _delete(row.id), child: Text(l10n.pwDelete)),
        ],
      ),
    );
  }
}
