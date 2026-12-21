import '../../l10n/l10n.dart';
import '../transaction_service.dart';
import 'account_summary_report.dart';
import 'audit_report.dart';
import 'budget_report.dart';
import 'goal_report.dart';
import 'income_expense_report.dart';
import 'report.dart';
import 'report_support.dart';
import 'spending_trend_report.dart';
import 'transaction_register.dart';
import 'upcoming_bills_report.dart';

/// The reports on the Reports screen, and which filters each one takes.
enum ReportKind {
  register(dates: true, account: true, category: true),
  incomeExpense(dates: true, account: true, category: true),
  budget(dates: true, account: false, category: false),
  goals(dates: false, account: false, category: false),
  accounts(dates: true, account: true, category: false),
  trend(dates: true, account: true, category: true),
  bills(dates: false, account: true, category: false),
  audit(dates: true, account: false, category: false);

  const ReportKind({
    required this.dates,
    required this.account,
    required this.category,
  });

  final bool dates;
  final bool account;
  final bool category;

  String title(AppLocalizations l10n) => switch (this) {
    register => l10n.pwRegister,
    incomeExpense => l10n.pwRptIncomeExpense,
    budget => l10n.pwRptBudgetActual,
    goals => l10n.pwRptGoals,
    accounts => l10n.pwRptAccounts,
    trend => l10n.pwRptTrend,
    bills => l10n.pwRptBills,
    audit => l10n.pwRptAudit,
  };

  /// What to say when the report has no rows.
  String empty(AppLocalizations l10n) => switch (this) {
    budget => l10n.pwRptEmptyBudgets,
    goals => l10n.pwRptEmptyGoals,
    bills => l10n.pwRptEmptyBills,
    register => l10n.pwNoMatches,
    _ => l10n.pwRptEmpty,
  };

  /// The filter with only the parts this report uses.
  ReportFilter filter({
    DateTime? from,
    DateTime? to,
    int? accountId,
    int? categoryId,
  }) => ReportFilter(
    from: dates ? from : null,
    to: dates ? to : null,
    accountId: account ? accountId : null,
    categoryId: category ? categoryId : null,
  );

  ReportDefinition definition(ReportEnv env, TransactionService transactions) {
    final l10n = env.l10n;
    return switch (this) {
      register => TransactionRegister(
        transactions: transactions,
        profiles: env.profiles,
        formatDate: env.formats.date,
        labels: RegisterLabels(
          title: l10n.pwRegister,
          user: l10n.pwUsername,
          period: l10n.pwPeriod,
          allDates: l10n.pwAllDates,
          columns: [
            l10n.pwDate,
            l10n.pwAccount,
            l10n.pwCategory,
            l10n.pwColumnPayee,
            l10n.pwAmount,
            l10n.pwTags,
            l10n.pwColumnNote,
          ],
          transfer: l10n.pwTransfer,
          adjustment: l10n.pwAdjustment,
          split: l10n.pwSplit,
        ),
      ),
      incomeExpense => IncomeExpenseStatement(env),
      budget => BudgetVsActual(env),
      goals => GoalProgress(env),
      accounts => AccountBalanceSummary(env),
      trend => SpendingTrend(env),
      bills => UpcomingBills(env),
      audit => AuditTrail(env),
    };
  }
}
