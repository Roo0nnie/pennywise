import 'package:drift/drift.dart';

import '../data/database.dart';

/// One page of the audit log, newest first.
class AuditPage {
  const AuditPage(this.rows, {this.next});

  final List<AuditRow> rows;

  /// Pass as `before` to get the following page. Null on the last page.
  final int? next;
}

/// Reads `audit_log`. There is no write method: the table is append-only and
/// only `runMutation` appends to it.
class AuditService {
  AuditService(this.db);

  final AppDatabase db;

  static const pageSize = 50;

  /// Keyset pagination on the id, which grows with time, so a new entry never
  /// shifts the pages already loaded. [from] and [to] are whole local days,
  /// both included.
  Future<AuditPage> page({
    int? before,
    String? entityType,
    DateTime? from,
    DateTime? to,
    int size = pageSize,
  }) async {
    final query = db.select(db.auditLogs)
      ..where((a) {
        Expression<bool> all = const Constant(true);
        if (before != null) all &= a.id.isSmallerThanValue(before);
        if (entityType != null) all &= a.entityType.equals(entityType);
        if (from != null) {
          all &= a.ts.isBiggerOrEqualValue(
            DateTime(
              from.year,
              from.month,
              from.day,
            ).toUtc().millisecondsSinceEpoch,
          );
        }
        if (to != null) {
          all &= a.ts.isSmallerThanValue(
            DateTime(
              to.year,
              to.month,
              to.day + 1,
            ).toUtc().millisecondsSinceEpoch,
          );
        }
        return all;
      })
      ..orderBy([(a) => OrderingTerm.desc(a.id)])
      ..limit(size + 1);
    final rows = await query.get();
    return rows.length > size
        ? AuditPage(rows.take(size).toList(), next: rows[size - 1].id)
        : AuditPage(rows);
  }

  Future<List<String>> entityTypes() async {
    final rows = await db
        .customSelect(
          'SELECT DISTINCT entity_type AS t FROM audit_log ORDER BY t',
          readsFrom: {db.auditLogs},
        )
        .get();
    return [for (final row in rows) row.read<String>('t')];
  }
}
