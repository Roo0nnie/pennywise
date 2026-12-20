import '../recurring_service.dart';
import 'report.dart';
import 'report_support.dart';

/// Scheduled items due in the next 30 days (RP-10). Skipped occurrences and
/// ended schedules are left out. It reads occurrences from
/// [RecurringService.upcoming], which understands skips and edits and ignores
/// the service's own bookkeeping rows.
class UpcomingBills implements ReportDefinition {
  UpcomingBills(this.env);

  final ReportEnv env;

  static const days = 30;

  @override
  Future<ReportData> build(ReportFilter filter) async {
    final l10n = env.l10n;
    final f = env.formats;
    final service = RecurringService(env.db);
    final today = env.today;
    final end = DateTime(today.year, today.month, today.day + days);
    final accounts = {
      for (final a in await env.db.select(env.db.accounts).get())
        a.id: a.name,
    };
    final categories = {
      for (final c in await env.db.select(env.db.categories).get())
        c.id: c.name,
    };
    final items = <({DateTime date, List<Object?> row})>[];
    for (final schedule in await env.db.select(env.db.recurringSchedules).get()) {
      if (filter.accountId != null && schedule.accountId != filter.accountId) {
        continue;
      }
      for (final o in await service.upcoming(schedule, until: end)) {
        if (o.skipped) continue;
        final due = DateTime(o.date.year, o.date.month, o.date.day);
        if (due.isBefore(today)) continue;
        final expense = schedule.kind == 'expense';
        final reminder = schedule.reminderDaysBefore;
        items.add((
          date: due,
          row: [
            due,
            schedule.payee ?? categories[o.categoryId] ?? '',
            expense ? l10n.pwRptExpenses : l10n.pwRptIncome,
            Amount(expense ? -o.amountCentavos : o.amountCentavos),
            accounts[schedule.accountId] ?? '',
            reminder == null
                ? ReportEnv.dash
                : f.date(
                    DateTime(due.year, due.month, due.day - reminder),
                  ),
          ],
        ));
      }
    }
    items.sort((a, b) => a.date.compareTo(b.date));
    return ReportData(
      title: l10n.pwRptBills,
      slug: 'upcoming-bills',
      username: await env.username(),
      period: '${f.date(today)} – ${f.date(end)}',
      filters: {'account_id': filter.accountId, 'days': days},
      header: [(l10n.pwPeriod, '${f.date(today)} – ${f.date(end)}')],
      keys: const ['due_date', 'name', 'type', 'amount', 'account', 'reminder'],
      columns: [
        l10n.pwRptDue,
        l10n.pwRptName,
        l10n.pwRptType,
        l10n.pwAmount,
        l10n.pwAccount,
        l10n.pwRptReminder,
      ],
      rows: [for (final i in items) i.row],
    );
  }
}
