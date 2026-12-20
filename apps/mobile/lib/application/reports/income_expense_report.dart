import 'report.dart';
import 'report_support.dart';

/// Total income, expenses by category and net cash flow (RP-5). Transfers and
/// adjustments are left out, and a split counts under its own categories.
class IncomeExpenseStatement implements ReportDefinition {
  IncomeExpenseStatement(this.env);

  final ReportEnv env;

  @override
  Future<ReportData> build(ReportFilter filter) async {
    final l10n = env.l10n;
    Future<List<dynamic>> side(String type) => env.queries
        .byCategory(
          type,
          from: filter.from,
          to: filter.to,
          accountId: filter.accountId,
          categoryId: filter.categoryId,
        );
    final income = await side('income');
    final expense = await side('expense');
    int sum(List<dynamic> list) =>
        list.fold<int>(0, (s, c) => s + (c.centavos as int));
    final totalIncome = sum(income), totalExpense = sum(expense);

    return ReportData(
      title: l10n.pwRptIncomeExpense,
      slug: 'income-expense-statement',
      username: await env.username(),
      period: env.period(filter.from, filter.to),
      filters: env.filters(filter),
      header: [
        (l10n.pwPeriod, env.period(filter.from, filter.to)),
        (l10n.pwRptTotalIncome, env.formats.money(totalIncome)),
        (l10n.pwRptTotalExpenses, env.formats.money(totalExpense)),
        (l10n.pwRptNet, env.formats.money(totalIncome - totalExpense)),
      ],
      keys: const ['section', 'category', 'amount', 'share'],
      columns: [
        l10n.pwRptSection,
        l10n.pwCategory,
        l10n.pwAmount,
        l10n.pwRptShare,
      ],
      rows: [
        for (final c in income)
          [
            l10n.pwRptIncome,
            c.name,
            Amount(c.centavos),
            env.percent(c.centavos, totalIncome),
          ],
        for (final c in expense)
          [
            l10n.pwRptExpenses,
            c.name,
            Amount(c.centavos),
            env.percent(c.centavos, totalExpense),
          ],
      ],
    );
  }
}
