import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/category_service.dart';
import '../../application/providers.dart';
import '../../application/recurring_service.dart';
import '../../data/database.dart';
import '../../l10n/l10n.dart';
import '../formats_scope.dart';
import '../recurring_startup.dart';
import '../theme.dart';
import '../toast.dart';
import '../widgets.dart';
import '../amount_input.dart';

String _frequencyLabel(
  AppLocalizations l10n,
  Frequency frequency,
  int interval,
) => switch (frequency) {
  Frequency.daily => l10n.pwRecDaily,
  Frequency.weekly => l10n.pwRecWeekly,
  Frequency.monthly => l10n.pwRecMonthly,
  Frequency.yearly => l10n.pwRecYearly,
  Frequency.custom => l10n.pwRecEveryDays(interval),
};

/// Shown where reminders are set up, when the permission was refused.
class ReminderBlockedBanner extends ConsumerWidget {
  const ReminderBlockedBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(remindersBlockedProvider).value != true) {
      return const SizedBox.shrink();
    }
    final l10n = context.l10n;
    return PwPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.pwRecBlocked),
          TextButton(
            onPressed: () =>
                ref.read(reminderSchedulerProvider).requestPermission(),
            child: Text(l10n.pwRecAllow),
          ),
        ],
      ),
    );
  }
}

/// Every schedule with its next due date.
class RecurringScreen extends ConsumerWidget {
  const RecurringScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final all = ref.watch(schedulesProvider).value ?? const <ScheduleView>[];

    Widget tile(ScheduleView s) => InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: () => pwPush(context, ScheduleScreen(id: s.id)),
      child: PwPanel(
        child: PwRow(
          icon: Icons.event_repeat_rounded,
          title: s.title,
          subtitle: [
            _frequencyLabel(l10n, s.frequency, s.row.intervalN),
            if (s.ended)
              l10n.pwRecEnded
            else if (s.nextDue case final next?)
              l10n.pwRecNext(context.formats.date(next))
            else
              l10n.pwRecNoMore,
          ].join(' · '),
          amount: context.formats.money(s.row.amountCentavos),
          amountColor: s.row.kind == CategoryKind.income.name
              ? context.pw.up
              : null,
        ),
      ),
    );

    return PwScreen(
      child: PwList(
        children: [
          PwHeader(l10n.pwRecTitle),
          if (all.any((s) => !s.ended && s.row.reminderDaysBefore != null))
            const ReminderBlockedBanner(),
          if (all.isEmpty) PwPanel(child: Text(l10n.pwRecEmpty)),
          for (final s in all.where((s) => !s.ended)) tile(s),
          for (final s in all.where((s) => s.ended)) tile(s),
          PwButton(
            label: l10n.pwRecNew,
            icon: Icons.add_rounded,
            onPressed: () => pwPush(context, const ScheduleFormScreen()),
          ),
        ],
      ),
    );
  }
}

/// One schedule: its upcoming occurrences and what can be done to them.
class ScheduleScreen extends ConsumerWidget {
  const ScheduleScreen({super.key, required this.id});

  final int id;

  Future<void> _run(
    BuildContext context,
    WidgetRef ref,
    Future<void> Function() action,
  ) async {
    final failed = context.l10n.pwSaveFailed;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
    } catch (_) {
      messenger.showSnackBar(pwToast(failed, tone: PwTone.error));
      return;
    }
    if (context.mounted) await refreshRecurring(ref);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final schedule = (ref.watch(schedulesProvider).value ?? const [])
        .where((s) => s.id == id)
        .firstOrNull;
    if (schedule == null) return const PwScreen(child: SizedBox());
    final service = ref.read(recurringServiceProvider);
    final row = schedule.row;

    Widget occurrence(Occurrence o) => PwPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PwRow(
            icon: o.skipped ? Icons.event_busy_rounded : Icons.event_rounded,
            title: context.formats.date(o.date),
            subtitle: o.skipped
                ? l10n.pwRecSkipped
                : o.edited
                ? l10n.pwRecEdited
                : l10n.pwRecScheduled,
            amount: context.formats.money(o.amountCentavos),
          ),
          Wrap(
            spacing: 8,
            alignment: WrapAlignment.end,
            children: [
              if (o.skipped || o.edited)
                TextButton(
                  onPressed: () =>
                      _run(context, ref, () => service.restore(id, o.date)),
                  child: Text(l10n.pwRecRestore),
                ),
              if (!o.skipped) ...[
                TextButton(
                  onPressed: () => pwPush(
                    context,
                    OccurrenceScreen(schedule: row, occurrence: o),
                  ),
                  child: Text(l10n.pwRecEditOne),
                ),
                TextButton(
                  onPressed: () =>
                      _run(context, ref, () => service.skip(id, o.date)),
                  child: Text(l10n.pwRecSkip),
                ),
              ],
            ],
          ),
        ],
      ),
    );

    return PwScreen(
      child: PwList(
        children: [
          PwHeader(schedule.title),
          Center(child: PwAmount(row.amountCentavos)),
          PwPanel(
            child: Text(
              [
                _frequencyLabel(l10n, schedule.frequency, row.intervalN),
                schedule.categoryName,
                schedule.accountName,
                l10n.pwRecFrom(
                  context.formats.date(parseDateKey(row.startDate)),
                ),
                if (row.endDate case final end?)
                  l10n.pwRecUntil(context.formats.date(parseDateKey(end))),
                if (row.reminderDaysBefore case final days?)
                  l10n.pwRecReminderDays(days),
              ].join('\n'),
            ),
          ),
          if (schedule.ended)
            PwPanel(child: Text(l10n.pwRecEnded))
          else ...[
            if (row.reminderDaysBefore != null) const ReminderBlockedBanner(),
            Text(
              l10n.pwRecUpcoming,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            for (final o in schedule.upcoming) occurrence(o),
            PwButton(
              label: l10n.pwRecEditSchedule,
              onPressed: () =>
                  pwPush(context, ScheduleFormScreen(schedule: row)),
            ),
            PwSurface(
              onTap: () async {
                if (await pwConfirm(
                      context,
                      title: l10n.pwRecEndTitle,
                      body: l10n.pwRecEndBody,
                      action: l10n.pwRecEnd,
                    ) &&
                    context.mounted) {
                  await _run(context, ref, () => service.end(id));
                }
              },
              child: Text(l10n.pwRecEnd),
            ),
          ],
        ],
      ),
    );
  }
}

/// Create a schedule, or change its future occurrences.
class ScheduleFormScreen extends ConsumerStatefulWidget {
  const ScheduleFormScreen({super.key, this.schedule});

  final ScheduleRow? schedule;

  @override
  ConsumerState<ScheduleFormScreen> createState() => _ScheduleFormState();
}

class _ScheduleFormState extends ConsumerState<ScheduleFormScreen> {
  late final ScheduleRow? _old = widget.schedule;
  late CategoryKind _kind = _old == null
      ? CategoryKind.expense
      : CategoryKind.values.byName(_old.kind);
  late Frequency _frequency = _old == null
      ? Frequency.monthly
      : Frequency.values.byName(_old.frequency);
  late int? _account = _old?.accountId;
  late int? _category = _old?.categoryId;
  late DateTime _start = _old == null
      ? ref.read(recurringServiceProvider).today
      : parseDateKey(_old.startDate);
  late DateTime? _end = _old?.endDate == null
      ? null
      : parseDateKey(_old!.endDate!);
  late int _reminder =
      _old?.reminderDaysBefore ??
      ref.read(preferencesProvider).value?.notifications.defaultLeadDays ??
      0;
  late final _payee = TextEditingController(text: _old?.payee);
  late final _note = TextEditingController(text: _old?.note);
  late final _interval = TextEditingController(text: '${_old?.intervalN ?? 2}');
  final _amount = TextEditingController();
  String? _amountError;
  String? _intervalError;
  bool _busy = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_old != null && _amount.text.isEmpty) {
      _amount.text = context.formats.number(_old.amountCentavos);
    }
  }

  @override
  void dispose() {
    _payee.dispose();
    _note.dispose();
    _interval.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<DateTime?> _pick(DateTime initial) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(initial.year, initial.month, initial.day),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    return picked == null ? null : dateOnly(picked);
  }

  Future<void> _save(int? account, int? category) async {
    final l10n = context.l10n;
    final amount = context.formats.parse(_amount.text);
    final interval = int.tryParse(_interval.text.trim());
    final badInterval =
        _frequency == Frequency.custom &&
        (interval == null || interval < 1 || interval > 3650);
    setState(() {
      _amountError = amount == null || amount <= 0 ? l10n.pwAmountError : null;
      _intervalError = badInterval ? l10n.pwRecIntervalError : null;
    });
    if (_amountError != null || badInterval) return;
    if (account == null || category == null) {
      pwMessage(context, l10n.pwAccountCategoryRequired, tone: PwTone.error);
      return;
    }
    if (_end != null && _end!.isBefore(_start)) {
      pwMessage(context, l10n.pwRecEndBeforeStart, tone: PwTone.error);
      return;
    }
    setState(() => _busy = true);
    final service = ref.read(recurringServiceProvider);
    final draft = ScheduleDraft(
      kind: _kind,
      amountCentavos: amount!,
      accountId: account,
      categoryId: category,
      frequency: _frequency,
      interval: interval ?? 1,
      startDate: _start,
      endDate: _end,
      payee: _payee.text,
      note: _note.text,
      reminderDaysBefore: _reminder == 0 ? null : _reminder,
    );
    try {
      _old == null
          ? await service.create(draft)
          : await service.update(_old.id, draft);
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      pwMessage(context, l10n.pwSaveFailed, tone: PwTone.error);
      return;
    }
    if (!mounted) return;
    if (_reminder != 0) {
      try {
        await ref.read(reminderSchedulerProvider).requestPermission();
      } catch (_) {}
    }
    if (!mounted) return;
    await refreshRecurring(ref);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final accounts = [
      for (final a in ref.watch(allAccountsProvider).value ?? const [])
        if (!a.archived || a.id == _account) a,
    ];
    final categories = [
      for (final c
          in ref.watch(categoriesProvider).value ?? const <CategoryRow>[])
        if (c.kind == _kind.name && (c.archivedAt == null || c.id == _category))
          c,
    ];
    final account = accounts.any((a) => a.id == _account)
        ? _account
        : accounts.firstOrNull?.id;
    final category = categories.any((c) => c.id == _category)
        ? _category
        : categories.firstOrNull?.id;

    Widget chips<T>(
      List<(T, String)> options,
      T? selected,
      void Function(T) f,
    ) => Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (value, label) in options)
          PwSurface(
            onTap: () => setState(() => f(value)),
            selected: value == selected,
            child: Text(label),
          ),
      ],
    );
    Widget label(String text) =>
        Text(text, style: TextStyle(color: context.pw.muted));

    return PwScreen(
      child: PwList(
        children: [
          PwHeader(_old == null ? l10n.pwRecNew : l10n.pwRecEditSchedule),
          if (_old != null) PwPanel(child: Text(l10n.pwRecFutureOnly)),
          chips<CategoryKind>(
            [
              (CategoryKind.expense, l10n.pwExpense),
              (CategoryKind.income, l10n.pwIncome),
            ],
            _kind,
            (v) => _kind = v,
          ),
          TextField(
            key: const Key('recAmount'),
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: amountFormatters(context),
            decoration: InputDecoration(
              labelText: l10n.pwRecAmount,
              prefixText: '₱ ',
              errorText: _amountError,
            ),
          ),
          TextField(
            key: const Key('recPayee'),
            controller: _payee,
            decoration: InputDecoration(labelText: l10n.pwPayee),
          ),
          label(l10n.pwRecAccount),
          chips<int>(
            [for (final a in accounts) (a.id, a.name)],
            account,
            (v) => _account = v,
          ),
          label(l10n.pwRecCategory),
          chips<int>(
            [for (final c in categories) (c.id, c.name)],
            category,
            (v) => _category = v,
          ),
          label(l10n.pwRecRepeats),
          chips<Frequency>(
            [
              for (final f in Frequency.values)
                (
                  f,
                  f == Frequency.custom
                      ? l10n.pwRecCustom
                      : _frequencyLabel(l10n, f, 1),
                ),
            ],
            _frequency,
            (v) => _frequency = v,
          ),
          if (_frequency == Frequency.custom)
            TextField(
              key: const Key('recInterval'),
              controller: _interval,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: l10n.pwRecIntervalDays,
                errorText: _intervalError,
              ),
            ),
          OutlinedButton.icon(
            onPressed: () async {
              final date = await _pick(_start);
              if (date != null && mounted) setState(() => _start = date);
            },
            icon: const Icon(Icons.event_rounded),
            label: Text(l10n.pwRecFrom(context.formats.date(_start))),
          ),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final date = await _pick(_end ?? _start);
                    if (date != null && mounted) setState(() => _end = date);
                  },
                  icon: const Icon(Icons.event_busy_rounded),
                  label: Text(
                    _end == null
                        ? l10n.pwRecNoEndDate
                        : l10n.pwRecUntil(context.formats.date(_end!)),
                  ),
                ),
              ),
              if (_end != null)
                IconButton(
                  tooltip: l10n.pwRecClearEndDate,
                  onPressed: () => setState(() => _end = null),
                  icon: const Icon(Icons.close_rounded),
                ),
            ],
          ),
          DropdownButtonFormField<int>(
            initialValue: _reminder,
            isExpanded: true,
            decoration: InputDecoration(labelText: l10n.pwRecReminder),
            items: [
              DropdownMenuItem(value: 0, child: Text(l10n.pwRecNoReminder)),
              for (var days = 1; days <= maxReminderDays; days++)
                DropdownMenuItem(
                  value: days,
                  child: Text(l10n.pwRecReminderDays(days)),
                ),
            ],
            onChanged: (v) => setState(() => _reminder = v ?? 0),
          ),
          if (_reminder != 0) ...[
            label(l10n.pwRecInexact),
            const ReminderBlockedBanner(),
          ],
          TextField(
            controller: _note,
            decoration: InputDecoration(labelText: l10n.pwNote),
          ),
          PwButton(
            label: l10n.pwSave,
            onPressed: _busy ? null : () => _save(account, category),
          ),
        ],
      ),
    );
  }
}

/// Changes one upcoming occurrence and leaves the schedule alone.
class OccurrenceScreen extends ConsumerStatefulWidget {
  const OccurrenceScreen({
    super.key,
    required this.schedule,
    required this.occurrence,
  });

  final ScheduleRow schedule;
  final Occurrence occurrence;

  @override
  ConsumerState<OccurrenceScreen> createState() => _OccurrenceState();
}

class _OccurrenceState extends ConsumerState<OccurrenceScreen> {
  late int _category = widget.occurrence.categoryId;
  late final _note = TextEditingController(text: widget.occurrence.note);
  final _amount = TextEditingController();
  String? _amountError;
  bool _busy = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_amount.text.isEmpty) {
      _amount.text = context.formats.number(widget.occurrence.amountCentavos);
    }
  }

  @override
  void dispose() {
    _note.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = context.l10n;
    final amount = context.formats.parse(_amount.text);
    if (amount == null || amount <= 0) {
      setState(() => _amountError = l10n.pwAmountError);
      return;
    }
    setState(() => _busy = true);
    try {
      await ref
          .read(recurringServiceProvider)
          .editOccurrence(
            widget.schedule.id,
            widget.occurrence.date,
            amountCentavos: amount,
            categoryId: _category,
            note: _note.text,
          );
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      pwMessage(context, l10n.pwSaveFailed, tone: PwTone.error);
      return;
    }
    if (!mounted) return;
    await refreshRecurring(ref);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final categories = [
      for (final c
          in ref.watch(categoriesProvider).value ?? const <CategoryRow>[])
        if (c.kind == widget.schedule.kind &&
            (c.archivedAt == null || c.id == _category))
          c,
    ];
    return PwScreen(
      child: PwList(
        children: [
          PwHeader(context.formats.date(widget.occurrence.date)),
          PwPanel(child: Text(l10n.pwRecOnlyThis)),
          TextField(
            key: const Key('recAmount'),
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: amountFormatters(context),
            decoration: InputDecoration(
              labelText: l10n.pwRecAmount,
              prefixText: '₱ ',
              errorText: _amountError,
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in categories)
                PwSurface(
                  onTap: () => setState(() => _category = c.id),
                  selected: c.id == _category,
                  child: Text(c.name),
                ),
            ],
          ),
          TextField(
            controller: _note,
            decoration: InputDecoration(labelText: l10n.pwNote),
          ),
          PwButton(label: l10n.pwSave, onPressed: _busy ? null : _save),
        ],
      ),
    );
  }
}
