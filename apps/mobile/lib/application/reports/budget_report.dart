import '../budget_service.dart';
import 'report.dart';
import 'report_support.dart';

/// Budgeted, spent, variance and percent used per budget (RP-6). A budget
/// whose spending is above its limit is marked Exceeded in every format.
class BudgetVsActual implements ReportDefinition {
  BudgetVsActual(this.env);

  final ReportEnv env;

  @override
  Future<ReportData> build(ReportFilter filter) async {
    final l10n = env.l10n;
    final from = filter.from, to = filter.to;
    final all = await BudgetService(env.db).progress();
    // Budgets whose period touches the chosen days; all when none are chosen.
    final shown = [
      for (final b in all)
        if (from == null && to == null ||
            b.period.overlaps(
              Period(from ?? DateTime(1970), to ?? DateTime(9999)),
            ))
          b,
    ]..sort((a, b) => b.period.start.compareTo(a.period.start));

    String status(BudgetProgress b) => b.isOver
        ? l10n.pwRptExceeded
        : b.row.warnPct <= b.percent
        ? l10n.pwRptNearLimit
        : l10n.pwRptWithinBudget;

    return ReportData(
      title: l10n.pwRptBudgetActual,
      slug: 'budget-vs-actual',
      username: await env.username(),
      period: env.period(from, to),
      filters: env.filters(filter),
      header: [(l10n.pwPeriod, env.period(from, to))],
      keys: const [
        'budget',
        'period',
        'budgeted',
        'spent',
        'variance',
        'percent_used',
        'status',
      ],
      columns: [
        l10n.pwRptBudget,
        l10n.pwPeriod,
        l10n.pwRptBudgeted,
        l10n.pwRptSpent,
        l10n.pwRptVariance,
        l10n.pwRptPercentUsed,
        l10n.pwRptStatus,
      ],
      rows: [
        for (final b in shown)
          [
            b.categoryName ?? l10n.pwRptOverall,
            '${env.formats.date(b.period.start)} – '
                '${env.formats.date(b.period.end)}',
            Amount(b.limitCentavos),
            Amount(b.spentCentavos),
            Amount(b.remainingCentavos),
            b.limitCentavos > 0
                ? '${b.percent}%'
                : ReportEnv.dash,
            status(b),
          ],
      ],
    );
  }
}
