import 'report.dart';
import 'report_support.dart';

/// Opening, inflows, outflows, adjustments and closing balance per account
/// (RP-8), with a total row. Transfers are inflow and outflow of their own
/// accounts.
class AccountBalanceSummary implements ReportDefinition {
  AccountBalanceSummary(this.env);

  final ReportEnv env;

  @override
  Future<ReportData> build(ReportFilter filter) async {
    final l10n = env.l10n;
    final moves = [
      for (final m in await env.queries.accountMovements(
        from: filter.from,
        to: filter.to,
        accountId: filter.accountId,
      ))
        // An archived account with nothing in it is only noise.
        if (!(m.archived && m.quiet)) m,
    ];
    int total(int Function(dynamic) pick) =>
        moves.fold<int>(0, (s, m) => s + pick(m));
    final opening = total((m) => m.opening as int);
    final inflows = total((m) => m.inflows as int);
    final outflows = total((m) => m.outflows as int);
    final adjustments = total((m) => m.adjustments as int);
    return ReportData(
      title: l10n.pwRptAccounts,
      slug: 'account-balance-summary',
      username: await env.username(),
      period: env.period(filter.from, filter.to),
      filters: env.filters(filter),
      header: [(l10n.pwPeriod, env.period(filter.from, filter.to))],
      keys: const [
        'account',
        'opening',
        'inflows',
        'outflows',
        'adjustments',
        'closing',
      ],
      columns: [
        l10n.pwAccount,
        l10n.pwRptOpening,
        l10n.pwRptInflows,
        l10n.pwRptOutflows,
        l10n.pwRptAdjustments,
        l10n.pwRptClosing,
      ],
      rows: [
        for (final m in moves)
          [
            m.name,
            Amount(m.opening),
            Amount(m.inflows),
            Amount(m.outflows),
            Amount(m.adjustments),
            Amount(m.closing),
          ],
        if (moves.length > 1)
          [
            l10n.pwRptTotal,
            Amount(opening),
            Amount(inflows),
            Amount(outflows),
            Amount(adjustments),
            Amount(opening + inflows - outflows + adjustments),
          ],
      ],
    );
  }
}
