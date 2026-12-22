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
import 'spending_screen.dart';

/// This month's spending as a donut with its biggest categories beside it.
/// Hidden until there is something spent; a tap opens the full breakdown.
class SpendingDonutCard extends ConsumerWidget {
  const SpendingDonutCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final pw = context.pw;
    final formats = context.formats;
    final today = dayOf(ref.read(databaseProvider).now());
    final period = ref.watch(periodResolverProvider).month(today);
    final spend = ref.watch(categorySpendProvider(period)).value;
    if (spend == null || spend.isEmpty) return const SizedBox.shrink();
    final total = spend.fold(0, (sum, c) => sum + c.centavos);
    final top = spend.take(3).toList();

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
                      duration: Duration.zero,
                      PieChartData(
                        sectionsSpace: 2,
                        centerSpaceRadius: 36,
                        sections: [
                          for (final c in spend)
                            PieChartSectionData(
                              value: c.centavos.toDouble(),
                              color: Color(c.color),
                              radius: 16,
                              showTitle: false,
                            ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(34),
                    child: FittedBox(
                      child: Text(
                        formats.money(total),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 6,
                children: [
                  Text(
                    l10n.pwInsSpendingTitle,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  for (final c in top)
                    Row(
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
                          '${(c.centavos * 100 / total).round()}%',
                          style: TextStyle(fontSize: 13, color: pw.muted),
                        ),
                      ],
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
