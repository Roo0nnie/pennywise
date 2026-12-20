import '../budget_service.dart';
import 'report.dart';
import 'report_support.dart';

/// Month-over-month spending with percent change, and the top spending
/// categories of the range (RP-9).
class SpendingTrend implements ReportDefinition {
  SpendingTrend(this.env);

  final ReportEnv env;

  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  static const topCount = 10;
  static const maxMonths = 120;

  @override
  Future<ReportData> build(ReportFilter filter) async {
    final l10n = env.l10n;
    final q = env.queries;
    final resolver = await BudgetService(env.db).resolver();
    final span = await q.expenseSpan();
    final first = filter.from ?? span?.$1;
    final last =
        filter.to ?? (span == null ? null : _later(span.$2, env.today));

    final rows = <List<Object?>>[];
    if (first != null && last != null && !last.isBefore(dayOf(first))) {
      var month = resolver.month(first);
      int? previous;
      for (var i = 0; i < maxMonths && !month.start.isAfter(last); i++) {
        // Only the days inside the chosen range count.
        final start = month.start.isBefore(dayOf(first))
            ? dayOf(first)
            : month.start;
        final end = month.end.isAfter(last) ? dayOf(last) : month.end;
        final spent = await q.total(
          'expense',
          from: start,
          to: end,
          accountId: filter.accountId,
          categoryId: filter.categoryId,
        );
        rows.add([
          l10n.pwRptMonthly,
          '${_months[month.start.month - 1]} ${month.start.year}',
          Amount(spent),
          previous == null ? ReportEnv.dash : Amount(spent - previous),
          previous == null || previous == 0
              ? ReportEnv.dash
              : env.percent(spent - previous, previous),
        ]);
        previous = spent;
        month = resolver.month(month.end.add(const Duration(days: 1)));
      }
    }
    final top = await q.byCategory(
      'expense',
      from: filter.from ?? first,
      to: filter.to ?? last,
      accountId: filter.accountId,
      categoryId: filter.categoryId,
    );
    final all = top.fold<int>(0, (s, c) => s + c.centavos);
    for (final c in top.take(topCount)) {
      rows.add([
        l10n.pwRptTopCategory,
        c.name,
        Amount(c.centavos),
        null,
        env.percent(c.centavos, all),
      ]);
    }
    return ReportData(
      title: l10n.pwRptTrend,
      slug: 'spending-trend',
      username: await env.username(),
      period: env.period(filter.from ?? first, filter.to ?? last),
      filters: env.filters(filter),
      header: [
        (l10n.pwPeriod, env.period(filter.from ?? first, filter.to ?? last)),
      ],
      keys: const ['section', 'name', 'amount', 'change', 'change_percent'],
      columns: [
        l10n.pwRptSection,
        l10n.pwRptName,
        l10n.pwAmount,
        l10n.pwRptChange,
        l10n.pwRptChangePercent,
      ],
      rows: rows,
    );
  }

  static DateTime _later(DateTime a, DateTime b) => a.isAfter(b) ? a : b;
}
