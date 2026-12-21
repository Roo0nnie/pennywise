import 'report.dart';
import 'report_support.dart';

/// The audit log, oldest first, with old and new values (RP-11). It only
/// reads. Values of secrets are masked before they reach the report.
class AuditTrail implements ReportDefinition {
  AuditTrail(this.env);

  final ReportEnv env;

  static String stamp(DateTime d) =>
      '${'${d.year}'.padLeft(4, '0')}-${'${d.month}'.padLeft(2, '0')}-'
      '${'${d.day}'.padLeft(2, '0')} ${'${d.hour}'.padLeft(2, '0')}:'
      '${'${d.minute}'.padLeft(2, '0')}:${'${d.second}'.padLeft(2, '0')}';

  @override
  Future<ReportData> build(ReportFilter filter) async {
    final l10n = env.l10n;
    final entries = await env.queries.audit(from: filter.from, to: filter.to);
    return ReportData(
      title: l10n.pwRptAudit,
      slug: 'audit-trail',
      username: await env.username(),
      period: env.period(filter.from, filter.to),
      filters: {
        'from': env.filters(filter)['from'],
        'to': env.filters(filter)['to'],
      },
      header: [(l10n.pwPeriod, env.period(filter.from, filter.to))],
      keys: const [
        'timestamp',
        'action',
        'entity',
        'entity_id',
        'old_values',
        'new_values',
      ],
      columns: [
        l10n.pwRptTime,
        l10n.pwRptAction,
        l10n.pwRptEntity,
        l10n.pwRptEntityId,
        l10n.pwRptOld,
        l10n.pwRptNew,
      ],
      rows: [
        for (final e in entries)
          [
            stamp(e.at),
            e.action,
            e.entityType,
            e.entityId,
            e.oldValues,
            e.newValues,
          ],
      ],
    );
  }
}
