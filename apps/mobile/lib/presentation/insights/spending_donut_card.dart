import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/insights_providers.dart';
import '../../application/providers.dart';
import '../../domain/period.dart';
import '../../l10n/l10n.dart';
import '../formats_scope.dart';
import '../theme.dart';
import '../widgets.dart';
import 'donut.dart';
import 'spending_screen.dart';

/// This month's spending as a donut with its biggest categories beside it.
/// Hidden until there is something spent. A tap on a slice or a category name
/// highlights it; a tap elsewhere opens the full breakdown.
class SpendingDonutCard extends ConsumerStatefulWidget {
  const SpendingDonutCard({super.key});

  @override
  ConsumerState<SpendingDonutCard> createState() => _SpendingDonutCardState();
}

class _SpendingDonutCardState extends ConsumerState<SpendingDonutCard> {
  int? _selected;

  void _select(int? categoryId) =>
      setState(() => _selected = categoryId == _selected ? null : categoryId);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final pw = context.pw;
    final formats = context.formats;
    final today = dayOf(ref.read(databaseProvider).now());
    final period = ref.watch(periodResolverProvider).month(today);
    final spend = ref.watch(categorySpendProvider(period)).value;
    if (spend == null || spend.isEmpty) return const SizedBox.shrink();
    final total = spend.fold(0, (sum, c) => sum + c.centavos);
    final selected = spend.where((c) => c.categoryId == _selected).firstOrNull;
    final top = spend.take(3).toList();
    // A smaller slice picked on the ring takes the last line, to be named.
    if (selected != null && !top.contains(selected)) top.last = selected;
    String percent(int centavos) => '${(centavos * 100 / total).round()}%';

    return SizedBox(
      width: double.infinity,
      child: PwSurface(
        onTap: () => pwPush(context, const SpendingScreen()),
        child: Row(
          spacing: 16,
          children: [
            SizedBox(
              width: 112,
              height: 112,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  ExcludeSemantics(
                    child: PieChart(
                      duration: donutDuration(context),
                      PieChartData(
                        sectionsSpace: 2,
                        centerSpaceRadius: 36,
                        pieTouchData: donutTouch(spend, _select),
                        sections: donutSections(
                          spend,
                          selected: selected,
                          radius: 14,
                        ),
                      ),
                    ),
                  ),
                  IgnorePointer(
                    child: SizedBox(
                      width: 62,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              formats.money(selected?.centavos ?? total),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (selected != null)
                              Text(
                                percent(selected.centavos),
                                style: TextStyle(fontSize: 11, color: pw.muted),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.pwInsSpendingTitle,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  for (final c in top)
                    Semantics(
                      button: true,
                      selected: c == selected,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => _select(c.categoryId),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 40),
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            color: c == selected
                                ? Color(c.color).withAlpha(46)
                                : null,
                          ),
                          child: Row(
                            spacing: 8,
                            children: [
                              ExcludeSemantics(
                                child: Container(
                                  width: 10,
                                  height: 10,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Color(c.color),
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  c.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 13, color: pw.dim),
                                ),
                              ),
                              Text(
                                percent(c.centavos),
                                style: TextStyle(fontSize: 13, color: pw.muted),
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
        ),
      ),
    );
  }
}
