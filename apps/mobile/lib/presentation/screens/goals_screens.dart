import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/account_service.dart';
import '../../application/goal_providers.dart';
import '../../application/goal_service.dart';
import '../../application/providers.dart';
import '../../core/theme/app_styles.dart';
import '../../l10n/l10n.dart';
import '../formats_scope.dart';
import '../theme.dart';
import '../widgets.dart';
import '../amount_input.dart';
import '../toast.dart';

/// The Goals tab: the total saved, then every goal with its progress, the
/// most urgent first.
class GoalsScreen extends ConsumerStatefulWidget {
  const GoalsScreen({super.key});

  @override
  ConsumerState<GoalsScreen> createState() => _GoalsState();
}

class _GoalsState extends ConsumerState<GoalsScreen> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final goals = ref.watch(goalsProvider).value;
    final all = goals ?? const <GoalView>[];
    final today = ref.watch(databaseProvider).now();
    final query = _search.text.trim().toLowerCase();
    final shown = [
      for (final goal in all)
        if (goal.name.toLowerCase().contains(query) ||
            (goal.linkedAccountName?.toLowerCase().contains(query) ?? false))
          goal,
    ]..sort((a, b) => _byUrgency(a, b, today));

    return PwList(
      children: [
        PwTitleBar(
          title: l10n.pwGoals,
          actionLabel: l10n.pwGoalNew,
          onAction: () => pwPush(context, const GoalEditScreen()),
        ),
        if (all.isNotEmpty)
          PwSearchField(
            controller: _search,
            hint: l10n.pwGoalSearch,
            onChanged: (_) => setState(() {}),
          ),
        // With one goal its own card already says all of this.
        if (query.isEmpty && all.length > 1) _GoalsTotal(all, today),
        if (goals != null && goals.isEmpty)
          PwPanel(child: Text(l10n.pwGoalEmpty))
        else if (goals != null && shown.isEmpty)
          PwPanel(child: Text(l10n.pwSearchEmpty(_search.text.trim()))),
        for (final goal in shown)
          MergeSemantics(
            child: Semantics(
              button: true,
              child: InkWell(
                borderRadius: BorderRadius.circular(22),
                onTap: () => pwPush(context, GoalScreen(id: goal.id)),
                child: PwPanel(child: _GoalSummary(goal, today)),
              ),
            ),
          ),
      ],
    );
  }

  /// Overdue first, then the nearest target date, then undated, then reached.
  static int _byUrgency(GoalView a, GoalView b, DateTime today) {
    int rank(GoalView g) => g.achieved
        ? 3
        : g.isOverdue(today)
        ? 0
        : g.targetDate != null
        ? 1
        : 2;
    final byRank = rank(a).compareTo(rank(b));
    if (byRank != 0) return byRank;
    final (x, y) = (a.targetDate, b.targetDate);
    return x != null && y != null ? x.compareTo(y) : 0;
  }
}

/// What is saved across all goals and what to put aside this month.
class _GoalsTotal extends StatelessWidget {
  const _GoalsTotal(this.goals, this.today);

  final List<GoalView> goals;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final formats = context.formats;
    final muted = TextStyle(fontSize: 12, color: context.pw.muted);
    var saved = 0, target = 0, monthly = 0;
    for (final goal in goals) {
      saved += goal.balanceCentavos;
      target += goal.targetCentavos;
      monthly += goal.requiredMonthly(today) ?? 0;
    }
    return PwPanel(
      child: MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpacing.label,
          children: [
            Text(l10n.pwGoalTotalSaved, style: muted),
            PwAmount(saved, size: 34),
            Text(
              l10n.pwGoalTotalTarget(formats.money(target), goals.length),
              style: muted,
            ),
            if (monthly > 0)
              Text(
                l10n.pwGoalTotalMonthly(formats.money(monthly)),
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: context.pw.accent,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Name, progress and what is left. Shared by the list and the detail.
class _GoalSummary extends StatelessWidget {
  const _GoalSummary(this.goal, this.today);

  final GoalView goal;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final pw = context.pw;
    final formats = context.formats;
    final muted = TextStyle(fontSize: 12, color: pw.muted);
    final monthly = goal.requiredMonthly(today);
    final overdue = goal.isOverdue(today);
    final color = goal.achieved
        ? pw.up
        : overdue
        ? pw.over
        : pw.accent;
    return Column(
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
              goal.name,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            if (goal.achieved)
              PwPill(l10n.pwGoalAchieved, color: pw.up)
            else if (overdue)
              PwPill(l10n.pwGoalOverdue, color: pw.over),
          ],
        ),
        Text(
          l10n.pwGoalSavedOf(
            formats.money(goal.balanceCentavos),
            formats.money(goal.targetCentavos),
          ),
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
        ),
        ExcludeSemantics(
          child: LinearProgressIndicator(
            value: (goal.balanceCentavos / goal.targetCentavos).clamp(0, 1),
            minHeight: 8,
            borderRadius: BorderRadius.circular(4),
            color: color,
            backgroundColor: pw.glassLine,
          ),
        ),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: AppSpacing.item,
          children: [
            Text(l10n.pwGoalPercent(goal.percent), style: muted),
            if (!goal.achieved)
              Text(
                l10n.pwGoalRemaining(formats.money(goal.remainingCentavos)),
                style: muted,
              ),
          ],
        ),
        if (monthly != null)
          Text(
            l10n.pwGoalMonthly(formats.money(monthly)),
            style: TextStyle(fontWeight: FontWeight.w600, color: pw.accent),
          ),
        if (goal.targetDate case final date?)
          Text(l10n.pwGoalByDate(formats.date(date)), style: muted),
      ],
    );
  }
}

/// One goal: progress, actions and history.
class GoalScreen extends ConsumerWidget {
  const GoalScreen({super.key, required this.id});

  final int id;

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final service = ref.read(goalServiceProvider);
    final navigator = Navigator.of(context);
    if (!await pwConfirm(
      context,
      title: l10n.pwGoalDeleteTitle,
      body: l10n.pwGoalDeleteBody,
      action: l10n.pwDelete,
    )) {
      return;
    }
    await service.delete(id);
    navigator.pop();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final goal = (ref.watch(goalsProvider).value ?? const <GoalView>[])
        .where((g) => g.id == id)
        .firstOrNull;
    if (goal == null) return const PwScreen(child: SizedBox());
    final entries = ref.watch(goalEntriesProvider(id)).value ?? const [];
    final today = ref.watch(databaseProvider).now();
    final formats = context.formats;

    void move(GoalEntryKind kind) =>
        pwPush(context, GoalMovementScreen(goal: goal, kind: kind));

    return PwScreen(
      child: PwList(
        children: [
          PwHeader(goal.name),
          PwPanel(child: _GoalSummary(goal, today)),
          if (goal.linkedAccountName case final account?)
            Text(l10n.pwGoalLinkedTo(account), textAlign: TextAlign.center),
          PwButton(
            label: l10n.pwGoalContribute,
            icon: Icons.add_rounded,
            onPressed: () => move(GoalEntryKind.contribution),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              PwSurface(
                onTap: goal.balanceCentavos > 0
                    ? () => move(GoalEntryKind.withdrawal)
                    : null,
                child: Text(l10n.pwGoalWithdraw),
              ),
              PwSurface(
                onTap: () => pwPush(context, GoalEditScreen(goal: goal)),
                child: Text(l10n.pwEdit),
              ),
              PwSurface(
                onTap: () => _delete(context, ref),
                child: Text(l10n.pwDelete),
              ),
            ],
          ),
          if (entries.isNotEmpty)
            PwPanel(
              child: Column(
                children: [
                  for (final entry in entries)
                    PwRow(
                      icon: entry.kind == GoalEntryKind.contribution.name
                          ? Icons.south_west_rounded
                          : Icons.north_east_rounded,
                      title: entry.kind == GoalEntryKind.contribution.name
                          ? l10n.pwGoalContribution
                          : l10n.pwGoalWithdrawal,
                      subtitle: [
                        formats.date(
                          DateTime.fromMillisecondsSinceEpoch(entry.occurredAt),
                        ),
                        ?entry.note,
                      ].join(' · '),
                      amount:
                          '${entry.kind == GoalEntryKind.contribution.name ? '+' : '−'}'
                          '${formats.money(entry.amountCentavos)}',
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Create or edit a goal.
class GoalEditScreen extends ConsumerStatefulWidget {
  const GoalEditScreen({super.key, this.goal});

  final GoalView? goal;

  @override
  ConsumerState<GoalEditScreen> createState() => _GoalEditState();
}

class _GoalEditState extends ConsumerState<GoalEditScreen> {
  late final _name = TextEditingController(text: widget.goal?.name);
  final _target = TextEditingController();
  late DateTime? _date = widget.goal?.targetDate;
  late int? _account = widget.goal?.linkedAccountId;
  String? _nameError;
  String? _targetError;
  bool _busy = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final goal = widget.goal;
    if (_target.text.isEmpty && goal != null) {
      _target.text = context.formats.number(goal.targetCentavos);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _target.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final today = ref.read(databaseProvider).now();
    final date = await showDatePicker(
      context: context,
      initialDate: _date ?? today,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (date != null && mounted) setState(() => _date = date);
  }

  Future<void> _save() async {
    final l10n = context.l10n;
    final target = context.formats.parse(_target.text);
    final valid = target != null && target > 0;
    setState(() {
      _nameError = _name.text.trim().isEmpty ? l10n.pwRequired : null;
      _targetError = valid ? null : l10n.pwAmountRequired;
    });
    if (_nameError != null || !valid) return;
    setState(() => _busy = true);
    final service = ref.read(goalServiceProvider);
    final navigator = Navigator.of(context);
    if (widget.goal case final goal?) {
      await service.update(
        goal.id,
        name: _name.text,
        targetCentavos: target,
        targetDate: _date,
        linkedAccountId: _account,
      );
    } else {
      await service.create(
        name: _name.text,
        targetCentavos: target,
        targetDate: _date,
        linkedAccountId: _account,
      );
    }
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final savings = [
      for (final a
          in ref.watch(accountsProvider).value ?? const <AccountBalance>[])
        if (a.type == AccountType.savings) a,
    ];
    return PwScreen(
      child: PwList(
        children: [
          PwHeader(widget.goal == null ? l10n.pwGoalNew : l10n.pwGoalEdit),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: l10n.pwGoalName,
              errorText: _nameError,
            ),
          ),
          TextField(
            controller: _target,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: amountFormatters(context),
            decoration: InputDecoration(
              labelText: l10n.pwGoalTarget,
              prefixText: '₱ ',
              errorText: _targetError,
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              PwSurface(
                onTap: _pickDate,
                child: Text(
                  _date == null
                      ? l10n.pwGoalSetDate
                      : l10n.pwGoalByDate(context.formats.date(_date!)),
                ),
              ),
              if (_date != null)
                PwSurface(
                  onTap: () => setState(() => _date = null),
                  child: Text(l10n.pwGoalClearDate),
                ),
            ],
          ),
          Text(l10n.pwGoalLinkedAccount),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              PwSurface(
                onTap: () => setState(() => _account = null),
                selected: _account == null,
                child: Text(l10n.pwGoalNoAccount),
              ),
              for (final a in savings)
                PwSurface(
                  onTap: () => setState(() => _account = a.id),
                  selected: _account == a.id,
                  child: Text(a.name),
                ),
            ],
          ),
          PwButton(label: l10n.pwSave, onPressed: _busy ? null : _save),
        ],
      ),
    );
  }
}

/// Contribute to or withdraw from a goal.
class GoalMovementScreen extends ConsumerStatefulWidget {
  const GoalMovementScreen({super.key, required this.goal, required this.kind});

  final GoalView goal;
  final GoalEntryKind kind;

  @override
  ConsumerState<GoalMovementScreen> createState() => _MovementState();
}

class _MovementState extends ConsumerState<GoalMovementScreen> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  late DateTime _when = ref.read(databaseProvider).now();
  int? _account;
  String? _amountError;
  String? _accountError;
  bool _busy = false;

  bool get _adding => widget.kind == GoalEntryKind.contribution;
  bool get _linked => widget.goal.linkedAccountId != null;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _when,
      firstDate: DateTime(2000),
      lastDate: ref.read(databaseProvider).now(),
    );
    if (date == null || !mounted) return;
    setState(
      () => _when = DateTime(
        date.year,
        date.month,
        date.day,
        _when.hour,
        _when.minute,
      ),
    );
  }

  Future<void> _save() async {
    final l10n = context.l10n;
    final amount = context.formats.parse(_amount.text);
    final valid = amount != null && amount > 0;
    setState(() {
      _amountError = valid ? null : l10n.pwAmountRequired;
      _accountError = _linked && _account == null
          ? l10n.pwGoalChooseAccount
          : null;
    });
    if (!valid || _accountError != null) return;
    setState(() => _busy = true);
    final service = ref.read(goalServiceProvider);
    final navigator = Navigator.of(context);
    try {
      if (_adding) {
        await service.contribute(
          widget.goal.id,
          amountCentavos: amount,
          occurredAt: _when,
          note: _note.text,
          fromAccountId: _account,
        );
      } else {
        await service.withdraw(
          widget.goal.id,
          amountCentavos: amount,
          occurredAt: _when,
          note: _note.text,
          toAccountId: _account,
        );
      }
    } on GoalOverdrawn {
      if (mounted) {
        setState(() {
          _busy = false;
          _amountError = l10n.pwGoalOverdrawn;
        });
      }
      return;
    } on GoalAccountArchived {
      if (mounted) {
        setState(() => _busy = false);
        pwMessage(context, l10n.pwGoalAccountArchived, tone: PwTone.error);
      }
      return;
    }
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // The linked account is never offered as its own source or destination.
    final others = [
      for (final a
          in ref.watch(accountsProvider).value ?? const <AccountBalance>[])
        if (a.id != widget.goal.linkedAccountId) a,
    ];
    return PwScreen(
      child: PwList(
        children: [
          PwHeader(_adding ? l10n.pwGoalContribute : l10n.pwGoalWithdraw),
          TextField(
            controller: _amount,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: amountFormatters(context),
            decoration: InputDecoration(
              labelText: l10n.pwAmount,
              prefixText: '₱ ',
              errorText: _amountError,
            ),
          ),
          if (_linked) ...[
            Text(_adding ? l10n.pwGoalFrom : l10n.pwGoalTo),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final a in others)
                  PwSurface(
                    onTap: () => setState(() {
                      _account = a.id;
                      _accountError = null;
                    }),
                    selected: _account == a.id,
                    child: Text(a.name),
                  ),
              ],
            ),
            if (_accountError != null)
              Text(_accountError!, style: TextStyle(color: context.pw.over)),
          ],
          PwSurface(onTap: _pickDate, child: Text(context.formats.date(_when))),
          TextField(
            controller: _note,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: l10n.pwNote),
          ),
          PwButton(label: l10n.pwSave, onPressed: _busy ? null : _save),
        ],
      ),
    );
  }
}
