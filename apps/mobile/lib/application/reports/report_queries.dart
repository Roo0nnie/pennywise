import 'dart:convert';

import 'package:drift/drift.dart';

import '../../data/app_log.dart';
import '../../data/database.dart';

/// Income or expense of one category over a period.
class CategoryTotal {
  const CategoryTotal(this.name, this.centavos);

  /// `Parent / Sub` for a subcategory.
  final String name;
  final int centavos;
}

/// What one account did during a period.
class AccountMovement {
  const AccountMovement({
    required this.id,
    required this.name,
    required this.archived,
    required this.opening,
    required this.inflows,
    required this.outflows,
    required this.adjustments,
  });

  final int id;
  final String name;
  final bool archived;
  final int opening;

  /// Money in, transfers included, adjustments not.
  final int inflows;
  final int outflows;

  /// Signed: reconciliation entries that raised or lowered the balance.
  final int adjustments;

  int get closing => opening + inflows - outflows + adjustments;
  bool get quiet =>
      opening == 0 && inflows == 0 && outflows == 0 && adjustments == 0;
}

class AuditEntry {
  const AuditEntry({
    required this.at,
    required this.action,
    required this.entityType,
    required this.entityId,
    this.oldValues,
    this.newValues,
  });

  final DateTime at;
  final String action;
  final String entityType;
  final String entityId;
  final String? oldValues;
  final String? newValues;
}

/// Read-only aggregations that several reports share. Every total runs in
/// SQL. Transfers and adjustments are never income or expense.
class ReportQueries {
  const ReportQueries(this.db);

  final AppDatabase db;

  static int _stamp(DateTime d) => d.toUtc().millisecondsSinceEpoch;

  /// Whole local days, both included.
  static DateTime _start(DateTime d) => DateTime(d.year, d.month, d.day);
  static DateTime _after(DateTime d) => DateTime(d.year, d.month, d.day + 1);

  /// Income (`income`) or expense (`expense`) per category. A split counts
  /// under each of its categories. [category] keeps that category, its
  /// subcategories and their lines.
  Future<List<CategoryTotal>> byCategory(
    String type, {
    DateTime? from,
    DateTime? to,
    int? accountId,
    int? categoryId,
  }) async {
    final vars = <Variable>[Variable<String>(type)];
    final where = StringBuffer('l.type = ?');
    if (from != null) {
      where.write(' AND l.at >= ?');
      vars.add(Variable<int>(_stamp(_start(from))));
    }
    if (to != null) {
      where.write(' AND l.at < ?');
      vars.add(Variable<int>(_stamp(_after(to))));
    }
    if (accountId != null) {
      where.write(' AND l.account = ?');
      vars.add(Variable<int>(accountId));
    }
    if (categoryId != null) {
      where.write(
        ' AND l.cat IN (SELECT id FROM category WHERE id = ? OR parent_id = ?)',
      );
      vars
        ..add(Variable<int>(categoryId))
        ..add(Variable<int>(categoryId));
    }
    final rows = await db
        .customSelect(
          'WITH l AS ('
          'SELECT t.type AS type, t.occurred_at AS at, t.account_id AS account, '
          't.category_id AS cat, t.amount_centavos AS amt FROM txn t '
          "WHERE t.type IN ('income', 'expense') AND t.category_id IS NOT NULL "
          'UNION ALL '
          'SELECT t.type, t.occurred_at, t.account_id, s.category_id, '
          's.amount_centavos FROM txn_split s JOIN txn t ON t.id = s.txn_id '
          "WHERE t.type IN ('income', 'expense')) "
          "SELECT CASE WHEN p.name IS NULL THEN c.name "
          "ELSE p.name || ' / ' || c.name END AS name, SUM(l.amt) AS total "
          'FROM l JOIN category c ON c.id = l.cat '
          'LEFT JOIN category p ON p.id = c.parent_id '
          'WHERE $where GROUP BY l.cat ORDER BY total DESC, name',
          variables: vars,
          readsFrom: {db.txns, db.txnSplits, db.categories},
        )
        .get();
    return [
      for (final r in rows)
        CategoryTotal(r.read<String>('name'), r.read<int>('total')),
    ];
  }

  /// Total of [byCategory], which is what the dashboard shows when no
  /// category is chosen.
  Future<int> total(
    String type, {
    DateTime? from,
    DateTime? to,
    int? accountId,
    int? categoryId,
  }) async => (await byCategory(
    type,
    from: from,
    to: to,
    accountId: accountId,
    categoryId: categoryId,
  )).fold<int>(0, (sum, c) => sum + c.centavos);

  /// The first and last day with an expense, or null without any.
  Future<(DateTime, DateTime)?> expenseSpan() async {
    final row = await db
        .customSelect(
          'SELECT MIN(occurred_at) AS a, MAX(occurred_at) AS b FROM txn '
          "WHERE type = 'expense'",
          readsFrom: {db.txns},
        )
        .getSingle();
    final a = row.readNullable<int>('a'), b = row.readNullable<int>('b');
    if (a == null || b == null) return null;
    DateTime at(int ms) =>
        DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true).toLocal();
    return (at(a), at(b));
  }

  /// Every account with its movement in [from]..[to]. Opening is the opening
  /// balance plus everything before [from], so closing is the derived balance
  /// at the end of the period.
  Future<List<AccountMovement>> accountMovements({
    DateTime? from,
    DateTime? to,
    int? accountId,
  }) async {
    final fromMs = from == null ? null : _stamp(_start(from));
    final toMs = to == null ? null : _stamp(_after(to));
    String signed(String extra) =>
        "COALESCE(SUM(CASE t.flow WHEN 'in' THEN t.amount_centavos "
        'ELSE -t.amount_centavos END) FILTER (WHERE $extra), 0)';
    String sum(String flow, String extra) =>
        'COALESCE(SUM(t.amount_centavos) FILTER (WHERE t.flow = \'$flow\' '
        "AND t.type != 'adjustment' AND $extra), 0)";
    const before = 't.occurred_at < ?1';
    final during =
        '(?1 IS NULL OR t.occurred_at >= ?1) AND (?2 IS NULL OR '
        't.occurred_at < ?2)';
    final rows = await db
        .customSelect(
          'SELECT a.id, a.name, a.archived_at, a.opening_balance_centavos + '
          '${signed('?1 IS NOT NULL AND $before')} AS opening, '
          "${sum('in', during)} AS inflows, ${sum('out', during)} AS outflows, "
          "${signed("t.type = 'adjustment' AND $during")} AS adjustments "
          'FROM account a LEFT JOIN txn t ON t.account_id = a.id '
          '${accountId == null ? '' : 'WHERE a.id = ?3 '}'
          'GROUP BY a.id ORDER BY a.id',
          variables: [
            Variable<int>(fromMs),
            Variable<int>(toMs),
            if (accountId != null) Variable<int>(accountId),
          ],
          readsFrom: {db.accounts, db.txns},
        )
        .get();
    return [
      for (final r in rows)
        AccountMovement(
          id: r.read<int>('id'),
          name: r.read<String>('name'),
          archived: r.readNullable<int>('archived_at') != null,
          opening: r.read<int>('opening'),
          inflows: r.read<int>('inflows'),
          outflows: r.read<int>('outflows'),
          adjustments: r.read<int>('adjustments'),
        ),
    ];
  }

  /// Audit entries, oldest first, read [page] rows at a time so a long log is
  /// never held by the database layer in one piece. Secrets are masked.
  Future<List<AuditEntry>> audit({
    DateTime? from,
    DateTime? to,
    int page = 1000,
  }) async {
    final entries = <AuditEntry>[];
    var after = 0;
    while (true) {
      final rows = await db
          .customSelect(
            'SELECT id, ts, action, entity_type, entity_id, old_json, '
            'new_json FROM audit_log WHERE id > ?1 '
            'AND (?2 IS NULL OR ts >= ?2) AND (?3 IS NULL OR ts < ?3) '
            'ORDER BY id LIMIT ?4',
            variables: [
              Variable<int>(after),
              Variable<int>(from == null ? null : _stamp(_start(from))),
              Variable<int>(to == null ? null : _stamp(_after(to))),
              Variable<int>(page),
            ],
            readsFrom: {db.auditLogs},
          )
          .get();
      for (final r in rows) {
        final entityId = r.read<String>('entity_id');
        final entityType = r.read<String>('entity_type');
        final secret = _isSecretKey(entityId);
        entries.add(
          AuditEntry(
            at: DateTime.fromMillisecondsSinceEpoch(
              r.read<int>('ts'),
              isUtc: true,
            ).toLocal(),
            action: r.read<String>('action'),
            entityType: entityType,
            entityId: entityId,
            oldValues: _scrub(r.readNullable<String>('old_json'), secret),
            newValues: _scrub(r.readNullable<String>('new_json'), secret),
          ),
        );
        after = r.read<int>('id');
      }
      if (rows.length < page) return entries;
    }
  }

  /// `pin`, `pin_hash`, `salt`, `db_key` and the like, by name.
  static bool _isSecretKey(String key) {
    final k = key.toLowerCase();
    return secretKeys.contains(k) ||
        RegExp(
          r'(^|[._:-])(pin|pin_hash|salt|secret|password|hash|token)$',
        ).hasMatch(k);
  }

  /// The JSON text with every secret value replaced, at any depth. A whole
  /// entry is masked when it belongs to a secret setting.
  static String? _scrub(String? json, bool wholeEntry) {
    if (json == null) return null;
    Object? walk(Object? node, bool mask) => switch (node) {
      Map() => {
        for (final e in node.entries)
          e.key: mask || _isSecretKey('${e.key}')
              ? '***'
              : walk(e.value, false),
      },
      List() => [for (final v in node) walk(v, mask)],
      _ => mask ? '***' : node,
    };
    try {
      return jsonEncode(walk(jsonDecode(json), wholeEntry));
    } catch (_) {
      // Not JSON: never show it.
      return '***';
    }
  }
}
