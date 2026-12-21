import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/insights_providers.dart';
import '../../application/insights_service.dart';
import '../../application/providers.dart';
import '../../domain/period.dart';
import '../../l10n/l10n.dart';
import '../formats_scope.dart';
import '../theme.dart';
import '../widgets.dart';

/// IN-4: income against expenses per month or week, as bars or lines.
class TrendScreen extends ConsumerStatefulWidget {
  const TrendScreen({super.key});

  @override
  ConsumerState<TrendScreen> createState() => _TrendState();
}

class _TrendState extends ConsumerState<TrendScreen> {
  var _range = TrendRange.sixMonths;
  var _bars = true;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final pw = context.pw;
    final formats = context.formats;
    final material = MaterialLocalizations.of(context);
    final buckets = ref
        .watch(
          trendProvider((
            range: _range,
            resolver: ref.watch(periodResolverProvider),
            today: dayOf(ref.read(databaseProvider).now()),
          )),
        )
        .value;

    String label(TrendBucket b) => material.formatShortMonthDay(b.period.start);
    final rangeName = switch (_range) {
      TrendRange.sixMonths => l10n.pwInsRange6,
      TrendRange.twelveMonths => l10n.pwInsRange12,
      TrendRange.eightWeeks => l10n.pwInsRange8,
    };
    final summary = buckets == null
        ? ''
        : l10n.pwInsTrendSummary(
            rangeName,
            [
              for (final b in buckets)
                l10n.pwInsTrendBucket(
                  label(b),
                  formats.money(b.incomeCentavos),
                  formats.money(b.expenseCentavos),
                ),
            ].join('; '),
          );

    final top = buckets == null || buckets.isEmpty
        ? 0
        : buckets
              .expand((b) => [b.incomeCentavos, b.expenseCentavos])
              .reduce((a, b) => a > b ? a : b);
    final maxY = top == 0 ? 100.0 : top * 1.15;

    final titles = FlTitlesData(
      topTitles: const AxisTitles(),
      rightTitles: const AxisTitles(),
      leftTitles: const AxisTitles(),
      bottomTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          reservedSize: 28,
          getTitlesWidget: (value, meta) {
            final i = value.round();
            if (i < 0 || i >= (buckets?.length ?? 0) || value != i) {
              return const SizedBox.shrink();
            }
            return Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                label(buckets![i]),
                style: TextStyle(fontSize: 10, color: pw.dim),
              ),
            );
          },
        ),
      ),
    );

    Widget chart(List<TrendBucket> data) => _bars
        ? BarChart(
            duration: Duration.zero,
            BarChartData(
              maxY: maxY,
              titlesData: titles,
              gridData: const FlGridData(show: false),
              borderData: FlBorderData(show: false),
              barTouchData: BarTouchData(enabled: false),
              barGroups: [
                for (final (i, b) in data.indexed)
                  BarChartGroupData(
                    x: i,
                    barsSpace: 2,
                    barRods: [
                      BarChartRodData(
                        toY: b.incomeCentavos.toDouble(),
                        color: pw.up,
                        width: data.length > 8 ? 6 : 10,
                      ),
                      BarChartRodData(
                        toY: b.expenseCentavos.toDouble(),
                        color: pw.over,
                        width: data.length > 8 ? 6 : 10,
                      ),
                    ],
                  ),
              ],
            ),
          )
        : LineChart(
            duration: Duration.zero,
            LineChartData(
              minY: 0,
              maxY: maxY,
              minX: 0,
              maxX: (data.length - 1).toDouble(),
              titlesData: titles,
              gridData: const FlGridData(show: false),
              borderData: FlBorderData(show: false),
              lineTouchData: const LineTouchData(enabled: false),
              lineBarsData: [
                for (final (color, pick) in [
                  (pw.up, (TrendBucket b) => b.incomeCentavos),
                  (pw.over, (TrendBucket b) => b.expenseCentavos),
                ])
                  LineChartBarData(
                    color: color,
                    barWidth: 3,
                    isCurved: false,
                    spots: [
                      for (final (i, b) in data.indexed)
                        FlSpot(i.toDouble(), pick(b).toDouble()),
                    ],
                  ),
              ],
            ),
          );

    Widget choice(TrendRange value, String text) => ChoiceChip(
      label: Text(text),
      selected: _range == value,
      onSelected: (_) => setState(() => _range = value),
    );

    return PwScreen(
      child: PwList(
        children: [
          PwHeader(l10n.pwInsTrendTitle),
          Wrap(
            spacing: 8,
            children: [
              choice(TrendRange.sixMonths, l10n.pwInsRange6),
              choice(TrendRange.twelveMonths, l10n.pwInsRange12),
              choice(TrendRange.eightWeeks, l10n.pwInsRange8),
            ],
          ),
          SegmentedButton<bool>(
            segments: [
              ButtonSegment(
                value: true,
                icon: const Icon(Icons.bar_chart_rounded),
                label: Text(l10n.pwInsBars),
              ),
              ButtonSegment(
                value: false,
                icon: const Icon(Icons.show_chart_rounded),
                label: Text(l10n.pwInsLine),
              ),
            ],
            selected: {_bars},
            onSelectionChanged: (s) => setState(() => _bars = s.single),
          ),
          if (buckets != null)
            PwPanel(
              child: Column(
                spacing: 12,
                children: [
                  Semantics(
                    label: summary,
                    child: ExcludeSemantics(
                      child: SizedBox(height: 220, child: chart(buckets)),
                    ),
                  ),
                  Wrap(
                    spacing: 16,
                    children: [
                      for (final (color, name) in [
                        (pw.up, l10n.pwIncome),
                        (pw.over, l10n.pwExpenses),
                      ])
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          spacing: 6,
                          children: [
                            Icon(Icons.circle, size: 12, color: color),
                            Text(name),
                          ],
                        ),
                    ],
                  ),
                ],
              ),
            ),
          if (buckets != null)
            PwPanel(
              child: Column(
                children: [
                  for (final b in buckets.reversed)
                    MergeSemantics(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 12,
                          children: [
                            Text(label(b)),
                            Wrap(
                              spacing: 12,
                              children: [
                                // Arrows and words, not only green and red.
                                for (final (icon, color, name, value) in [
                                  (
                                    Icons.south_rounded,
                                    pw.up,
                                    l10n.pwIncome,
                                    b.incomeCentavos,
                                  ),
                                  (
                                    Icons.north_rounded,
                                    pw.over,
                                    l10n.pwExpenses,
                                    b.expenseCentavos,
                                  ),
                                ])
                                  Semantics(
                                    label: l10n.pwA11yLabelled(
                                      name,
                                      formats.money(value),
                                    ),
                                    excludeSemantics: true,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(icon, size: 14, color: color),
                                        Text(
                                          formats.money(value),
                                          style: TextStyle(color: color),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
