import 'package:drift/drift.dart';

enum TxnType { income, expense, transfer, adjustment }

/// Filters for the transaction list and reports. All of them must match, and
/// all of them run in SQL.
class TransactionQuery {
  const TransactionQuery({
    this.from,
    this.to,
    this.types = const {},
    this.accountId,
    this.categoryId,
    this.minCentavos,
    this.maxCentavos,
    this.tagId,
    this.payee = '',
  });

  /// Whole local days, both included.
  final DateTime? from;
  final DateTime? to;
  final Set<TxnType> types;
  final int? accountId;

  /// Includes the category's subcategories and split lines.
  final int? categoryId;
  final int? minCentavos;
  final int? maxCentavos;
  final int? tagId;
  final String payee;

  bool get isEmpty => this == const TransactionQuery();

  /// SQL condition on `txn t`, with its variables.
  (String, List<Variable>) where() {
    final parts = <String>[];
    final vars = <Variable>[];
    void add(String sql, List<Variable> values) {
      parts.add(sql);
      vars.addAll(values);
    }

    int stamp(DateTime d) => d.toUtc().millisecondsSinceEpoch;
    if (from case final from?) {
      add('t.occurred_at >= ?', [
        Variable<int>(stamp(DateTime(from.year, from.month, from.day))),
      ]);
    }
    if (to case final to?) {
      add('t.occurred_at < ?', [
        Variable<int>(stamp(DateTime(to.year, to.month, to.day + 1))),
      ]);
    }
    if (types.isNotEmpty) {
      add('t.type IN (${List.filled(types.length, '?').join(',')})', [
        for (final type in types) Variable<String>(type.name),
      ]);
    }
    if (accountId case final id?) add('t.account_id = ?', [Variable<int>(id)]);
    if (categoryId case final id?) {
      const family = '(SELECT id FROM category WHERE id = ? OR parent_id = ?)';
      add(
        '(t.category_id IN $family OR t.id IN '
        '(SELECT txn_id FROM txn_split WHERE category_id IN $family))',
        List.generate(4, (_) => Variable<int>(id)),
      );
    }
    if (minCentavos case final min?) {
      add('t.amount_centavos >= ?', [Variable<int>(min)]);
    }
    if (maxCentavos case final max?) {
      add('t.amount_centavos <= ?', [Variable<int>(max)]);
    }
    if (tagId case final id?) {
      add('t.id IN (SELECT txn_id FROM txn_tag WHERE tag_id = ?)', [
        Variable<int>(id),
      ]);
    }
    final term = payee.trim().toLowerCase();
    if (term.isNotEmpty) {
      final escaped = term.replaceAllMapped(
        RegExp(r'[\\%_]'),
        (m) => '\\${m[0]}',
      );
      add("t.payee_normalized LIKE ? ESCAPE '\\'", [
        Variable<String>('%$escaped%'),
      ]);
    }
    return (parts.isEmpty ? '1' : parts.join(' AND '), vars);
  }

  Object get _key => (
    from,
    to,
    (types.map((t) => t.name).toList()..sort()).join(),
    accountId,
    categoryId,
    minCentavos,
    maxCentavos,
    tagId,
    payee,
  );

  @override
  bool operator ==(Object other) =>
      other is TransactionQuery && other._key == _key;

  @override
  int get hashCode => _key.hashCode;
}
