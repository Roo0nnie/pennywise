import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/insights_providers.dart';
import '../../application/providers.dart';
import '../../application/transaction_service.dart';
import '../../domain/period.dart';
import '../../l10n/l10n.dart';
import '../formats_scope.dart';
import '../screens/transactions_screen.dart';
import '../theme.dart';
import '../widgets.dart';
import 'donut.dart';

enum SpendingPeriod { thisMonth, lastMonth, thisWeek, lastWeek, custom }

/// IN-3: where the money went in a chosen period, as a donut and a ranked
/// list. A tap on a slice or a row highlights that category, which then offers
/// its transactions for the same period.
class SpendingScreen extends ConsumerStatefulWidget {
  const SpendingScreen({super.key});

  @override
  ConsumerState<SpendingScreen> createState() => _SpendingState();
}

class _SpendingState extends ConsumerState<SpendingScreen> {
  var _choice = SpendingPeriod.thisMonth;
  Period? _custom;

  /// The category picked on the chart or in the list.
  int? _selected;

  /// Picks a category; a second tap on it, or a tap beside the slices, clears.
  void _select(int? categoryId) =>
      setState(() => _selected = categoryId == _selected ? null : categoryId);

  Period _period(DateTime today) {
    final resolver = ref.watch(periodResolverProvider);
    final month = resolver.month(today);
    final week = resolver.week(today);
    return switch (_choice) {
      SpendingPeriod.thisMonth => month,
      SpendingPeriod.lastMonth => resolver.previous(PeriodType.monthly, month),
      SpendingPeriod.thisWeek => week,
      SpendingPeriod.lastWeek => resolver.previous(PeriodType.weekly, week),
      SpendingPeriod.custom => _custom ?? month,
    };
  }

  Future<void> _pickRange(DateTime today) async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(today.year + 1, 12, 31),
      initialDateRange: DateTimeRange(
        start: _period(today).start,
        end: _period(today).end,
      ),
    );
    if (range == null || !mounted) return;
    setState(() {
      _custom = Period(dayOf(range.start), dayOf(range.end));
      _choice = SpendingPeriod.custom;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final pw = context.pw;
    final formats = context.formats;
    final today = dayOf(ref.read(databaseProvider).now());
    final period = _period(today);
    final spend = ref.watch(categorySpendProvider(period)).value;
    final total = spend?.fold(0, (sum, c) => sum + c.centavos) ?? 0;
    // Null when the picked category spent nothing in the period now shown.
    final selected = spend?.where((c) => c.categoryId == _selected).firstOrNull;

    String percent(int centavos) => '${(centavos * 100 / total).round()}';
    final summary = spend == null
        ? ''
        : spend.isEmpty
        ? l10n.pwInsNoExpenses
        : l10n.pwInsSpendingSummary(
            l10n.pwBgtRange(
              formats.date(period.start),
              formats.date(period.end),
            ),
            formats.money(total),
            [
              for (final c in spend)
                l10n.pwInsSpendingItem(
                  c.name,
                  formats.money(c.centavos),
                  percent(c.centavos),
                ),
            ].join(', '),
          );

    Widget choice(SpendingPeriod value, String label) => ChoiceChip(
      label: Text(label),
      selected: _choice == value,
      onSelected: (_) => value == SpendingPeriod.custom
          ? _pickRange(today)
          : setState(() => _choice = value),
    );

    return PwScreen(
      child: PwList(
        children: [
          PwHeader(l10n.pwInsSpendingTitle),
          Wrap(
            spacing: 8,
            children: [
              choice(SpendingPeriod.thisMonth, l10n.pwInsThisMonth),
              choice(SpendingPeriod.lastMonth, l10n.pwInsLastMonth),
              choice(SpendingPeriod.thisWeek, l10n.pwInsThisWeek),
              choice(SpendingPeriod.lastWeek, l10n.pwInsLastWeek),
              choice(SpendingPeriod.custom, l10n.pwInsCustom),
            ],
          ),
          Text(
            l10n.pwBgtRange(
              formats.date(period.start),
              formats.date(period.end),
            ),
            style: TextStyle(color: pw.muted),
          ),
          if (spend != null && spend.isEmpty)
            PwPanel(child: Text(l10n.pwInsNoExpenses))
          else if (spend != null) ...[
            PwPanel(
              child: Semantics(
                label: summary,
                child: ExcludeSemantics(
                  child: SizedBox(
                    height: 230,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        PieChart(
                          duration: donutDuration(context),
                          PieChartData(
                            sectionsSpace: 2,
                            centerSpaceRadius: 70,
                            pieTouchData: donutTouch(spend, _select),
                            sections: donutSections(
                              spend,
                              selected: selected,
                              radius: 34,
                            ),
                          ),
                        ),
                        // Sized to the hole, and no bar to taps on it.
                        IgnorePointer(
                          child: SizedBox(
                            width: 120,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    selected?.name ?? l10n.pwInsSpent,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: pw.dim,
                                    ),
                                  ),
                                  Text(
                                    formats.money(selected?.centavos ?? total),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  if (selected != null)
                                    Text(
                                      '${percent(selected.centavos)}%',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: pw.muted,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            PwPanel(
              child: Column(
                // Space between the category rows, so they do not touch.
                spacing: 10,
                children: [
                  for (final c in spend)
                    Semantics(
                      selected: c.categoryId == selected?.categoryId,
                      child: DecoratedBox(
                        position: DecorationPosition.foreground,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(22),
                          border: c.categoryId == selected?.categoryId
                              ? Border.all(color: Color(c.color), width: 2)
                              : null,
                        ),
                        child: PwSurface(
                          key: ValueKey(('category', c.categoryId)),
                          onTap: () => _select(c.categoryId),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 10,
                          ),
                          child: Column(
                            children: [
                              Row(
                                spacing: 12,
                                children: [
                                  ExcludeSemantics(
                                    child: Container(
                                      width: 14,
                                      height: 14,
                                      decoration: BoxDecoration(
                                        color: Color(c.color),
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: Wrap(
                                      alignment: WrapAlignment.spaceBetween,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      spacing: 12,
                                      children: [
                                        Text(c.name),
                                        Wrap(
                                          spacing: 12,
                                          children: [
                                            Text('${percent(c.centavos)}%'),
                                            Text(
                                              formats.money(c.centavos),
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              if (c.categoryId == selected?.categoryId)
                                TextButton(
                                  onPressed: () => pwPush(
                                    context,
                                    TransactionsScreen(
                                      initial: TransactionQuery(
                                        from: period.start,
                                        to: period.end,
                                        categoryId: c.categoryId,
                                        types: const {TxnType.expense},
                                      ),
                                    ),
                                  ),
                                  child: Text(l10n.pwInsViewTransactions),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
