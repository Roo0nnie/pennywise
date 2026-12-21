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

enum SpendingPeriod { thisMonth, lastMonth, thisWeek, lastWeek, custom }

/// IN-3: where the money went in a chosen period, as a donut and a ranked
/// list. A tap on a category opens its transactions for the same period.
class SpendingScreen extends ConsumerStatefulWidget {
  const SpendingScreen({super.key});

  @override
  ConsumerState<SpendingScreen> createState() => _SpendingState();
}

class _SpendingState extends ConsumerState<SpendingScreen> {
  var _choice = SpendingPeriod.thisMonth;
  Period? _custom;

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
                    height: 220,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        PieChart(
                          duration: Duration.zero,
                          PieChartData(
                            sectionsSpace: 2,
                            centerSpaceRadius: 70,
                            sections: [
                              for (final c in spend)
                                PieChartSectionData(
                                  value: c.centavos.toDouble(),
                                  color: Color(c.color),
                                  radius: 34,
                                  showTitle: false,
                                ),
                            ],
                          ),
                        ),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              l10n.pwInsSpent,
                              style: TextStyle(fontSize: 12, color: pw.dim),
                            ),
                            Text(
                              formats.money(total),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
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
                    PwSurface(
                      key: ValueKey(('category', c.categoryId)),
                      onTap: () => pwPush(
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
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 10,
                      ),
                      child: Row(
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
                              crossAxisAlignment: WrapCrossAlignment.center,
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
