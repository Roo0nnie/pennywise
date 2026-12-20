import 'dart:math';

import 'package:drift/drift.dart';

import '../data/database.dart';
import '../domain/money.dart';
import '../domain/period.dart';
import 'category_service.dart';
import 'transaction_query.dart';

export 'transaction_query.dart';

/// Same amount, account and category within this window looks like a repeat.
const duplicateWindow = Duration(minutes: 5);

class SplitLine {
  const SplitLine(this.categoryId, this.amountCentavos);

  final int categoryId;
  final int amountCentavos;
}

/// An income or expense as entered. Either [categoryId] or [splits] is set.
class TxnDraft {
  const TxnDraft({
    required this.kind,
    required this.amountCentavos,
    required this.accountId,
    required this.occurredAt,
    this.categoryId,
    this.splits = const [],
    this.payee,
    this.note,
    this.tags = const [],
  });

  final CategoryKind kind;
  final int amountCentavos;
  final int accountId;
  final DateTime occurredAt;
  final int? categoryId;
  final List<SplitLine> splits;
  final String? payee;
  final String? note;
  final List<String> tags;
}

class TransferDraft {
  const TransferDraft({
    required this.fromAccountId,
    required this.toAccountId,
    required this.amountCentavos,
    required this.occurredAt,
    this.note,
  });

  final int fromAccountId;
  final int toAccountId;
  final int amountCentavos;
  final DateTime occurredAt;
  final String? note;
}

class TxnView {
  const TxnView({
    required this.id,
    required this.type,
    required this.isInflow,
    required this.amountCentavos,
    required this.occurredAt,
    required this.accountName,
    this.categoryName,
    this.categoryIcon,
    this.isSplit = false,
    this.payee,
    this.note,
    this.tags = const [],
  });

  final int id;
  final TxnType type;
  final bool isInflow;
  final int amountCentavos;
  final DateTime occurredAt;
  final String accountName;
  final String? categoryName;
  final String? categoryIcon;
  final bool isSplit;
  final String? payee;
  final String? note;
  final List<String> tags;
}

/// Everything the form needs to edit a transaction.
class TxnDetail {
  const TxnDetail(this.row, this.splits, this.tags, {this.other});

  final TxnRow row;
  final List<SplitRow> splits;
  final List<String> tags;

  /// The other leg of a transfer.
  final TxnRow? other;

  TxnType get type => TxnType.values.byName(row.type);
}

class TagUsage {
  const TagUsage(this.id, this.name, this.count);

  final int id;
  final String name;
  final int count;
}

class PeriodTotals {
  const PeriodTotals({this.incomeCentavos = 0, this.expenseCentavos = 0});

  final int incomeCentavos;
  final int expenseCentavos;

  int get netCentavos => incomeCentavos - expenseCentavos;
}

/// A reassignment would put both legs of a transfer on one account.
class TransferConflict implements Exception {}

/// The only writer of `txn`, `txn_split`, `tag` and `txn_tag`.
class TransactionService {
  TransactionService(this.db);

  final AppDatabase db;

  static const adjustmentNote = 'Reconciliation adjustment';

  Future<int> create(TxnDraft draft) {
    _checkAmount(draft.amountCentavos);
    return db.runMutation('create', 'txn', () async {
      await _checkCategories(draft);
      final stamp = _now;
      final id = await db
          .into(db.txns)
          .insert(
            _row(
              draft,
            ).copyWith(createdAt: Value(stamp), updatedAt: Value(stamp)),
          );
      await _writeLines(id, draft);
      await _remember('last_account', draft.accountId);
      if (draft.categoryId case final category?) {
        await _remember('last_category_${draft.kind.name}', category);
      }
      return Change(id, entityId: id, after: await _snapshot(id));
    });
  }

  Future<void> update(int id, TxnDraft draft) {
    _checkAmount(draft.amountCentavos);
    return db.runMutation('update', 'txn', () async {
      final old = await _get(id);
      if (old.type != 'income' && old.type != 'expense') {
        throw ArgumentError('this transaction cannot be edited here');
      }
      await _checkCategories(draft);
      final before = await _snapshot(id);
      await _clearLines(id);
      await (db.update(db.txns)..where((t) => t.id.equals(id))).write(
        _row(draft).copyWith(updatedAt: Value(_now)),
      );
      await _writeLines(id, draft);
      return Change(
        null,
        entityId: id,
        before: before,
        after: await _snapshot(id),
      );
    });
  }

  /// Deleting one leg of a transfer deletes both.
  Future<void> delete(int id) => db.runMutation('delete', 'txn', () async {
    final row = await _get(id);
    final ids = row.transferGroupId == null
        ? [id]
        : [for (final leg in await _legs(row.transferGroupId!)) leg.id];
    final before = await _snapshot(id);
    for (final each in ids) {
      await _clearLines(each);
      await (db.delete(db.txns)..where((t) => t.id.equals(each))).go();
    }
    return Change(null, entityId: row.transferGroupId ?? id, before: before);
  });

  /// Two linked rows that count as neither income nor expense.
  Future<String> createTransfer(TransferDraft draft) {
    _checkTransfer(draft);
    final random = Random.secure();
    final group = List.generate(
      16,
      (_) => random.nextInt(16).toRadixString(16),
    ).join();
    return db.runMutation('create', 'transfer', () async {
      final stamp = _now;
      for (final (account, flow) in [
        (draft.fromAccountId, 'out'),
        (draft.toAccountId, 'in'),
      ]) {
        await db
            .into(db.txns)
            .insert(
              TxnsCompanion.insert(
                type: 'transfer',
                flow: flow,
                amountCentavos: draft.amountCentavos,
                occurredAt: draft.occurredAt.toUtc().millisecondsSinceEpoch,
                accountId: account,
                note: Value(_clean(draft.note)),
                transferGroupId: Value(group),
                createdAt: stamp,
                updatedAt: stamp,
              ),
            );
      }
      return Change(group, entityId: group, after: _transferValues(draft));
    });
  }

  Future<void> updateTransfer(String group, TransferDraft draft) {
    _checkTransfer(draft);
    return db.runMutation('update', 'transfer', () async {
      final legs = await _legs(group);
      final before = await _snapshot(legs.first.id);
      for (final leg in legs) {
        await (db.update(db.txns)..where((t) => t.id.equals(leg.id))).write(
          TxnsCompanion(
            accountId: Value(
              leg.flow == 'out' ? draft.fromAccountId : draft.toAccountId,
            ),
            amountCentavos: Value(draft.amountCentavos),
            occurredAt: Value(draft.occurredAt.toUtc().millisecondsSinceEpoch),
            note: Value(_clean(draft.note)),
            updatedAt: Value(_now),
          ),
        );
      }
      return Change(
        null,
        entityId: group,
        before: before,
        after: _transferValues(draft),
      );
    });
  }

  Future<int> balanceOf(int accountId) async {
    final row = await db
        .customSelect(
          'SELECT a.opening_balance_centavos + COALESCE((SELECT SUM(CASE flow '
          "WHEN 'in' THEN amount_centavos ELSE -amount_centavos END) FROM txn "
          'WHERE account_id = a.id), 0) AS balance FROM account a '
          'WHERE a.id = ?',
          variables: [Variable<int>(accountId)],
        )
        .getSingle();
    return row.read<int>('balance');
  }

  /// Makes the balance equal [actualCentavos]. Returns null when it already
  /// does, and writes nothing.
  Future<int?> reconcile(int accountId, int actualCentavos) =>
      db.transaction(() async {
        final difference = actualCentavos - await balanceOf(accountId);
        if (difference == 0) return null;
        return db.runMutation('create', 'txn', () async {
          final stamp = _now;
          final id = await db
              .into(db.txns)
              .insert(
                TxnsCompanion.insert(
                  type: 'adjustment',
                  flow: difference > 0 ? 'in' : 'out',
                  amountCentavos: difference.abs(),
                  occurredAt: stamp,
                  accountId: accountId,
                  note: const Value(adjustmentNote),
                  createdAt: stamp,
                  updatedAt: stamp,
                ),
              );
          return Change(id, entityId: id, after: await _snapshot(id));
        });
      });

  Future<int> countForAccount(int accountId) =>
      _count('SELECT COUNT(*) AS n FROM txn WHERE account_id = ?1', accountId);

  Future<int> countForCategory(int categoryId) => _count(
    'SELECT (SELECT COUNT(*) FROM txn WHERE category_id = ?1) + '
    '(SELECT COUNT(*) FROM txn_split WHERE category_id = ?1) AS n',
    categoryId,
  );

  Future<void> reassignAccount(int from, int to) =>
      db.runMutation('reassign', 'txn', () async {
        final conflicts = await db
            .customSelect(
              'SELECT 1 FROM txn a JOIN txn b '
              'ON a.transfer_group_id = b.transfer_group_id AND a.id <> b.id '
              'WHERE a.account_id = ? AND b.account_id = ? LIMIT 1',
              variables: [Variable<int>(from), Variable<int>(to)],
            )
            .get();
        if (conflicts.isNotEmpty) throw TransferConflict();
        final moved =
            await (db.update(db.txns)..where((t) => t.accountId.equals(from)))
                .write(TxnsCompanion(accountId: Value(to)));
        return Change(
          null,
          entityId: from,
          before: {'account_id': from},
          after: {'account_id': to, 'transactions': moved},
        );
      });

  Future<void> reassignCategory(int from, int to) =>
      db.runMutation('reassign', 'txn', () async {
        final moved =
            await (db.update(db.txns)..where((t) => t.categoryId.equals(from)))
                .write(TxnsCompanion(categoryId: Value(to)));
        final lines =
            await (db.update(db.txnSplits)
                  ..where((s) => s.categoryId.equals(from)))
                .write(TxnSplitsCompanion(categoryId: Value(to)));
        return Change(
          null,
          entityId: from,
          before: {'category_id': from},
          after: {'category_id': to, 'transactions': moved, 'splits': lines},
        );
      });

  /// Advisory check before saving a new entry.
  Future<bool> looksDuplicate({
    required int amountCentavos,
    required int accountId,
    required int categoryId,
  }) async {
    final since = _now - duplicateWindow.inMilliseconds;
    final rows =
        await (db.select(db.txns)
              ..where(
                (t) =>
                    t.accountId.equals(accountId) &
                    t.createdAt.isBiggerOrEqualValue(since) &
                    t.amountCentavos.equals(amountCentavos) &
                    t.categoryId.equals(categoryId) &
                    t.type.isIn(['income', 'expense']),
              )
              ..limit(1))
            .get();
    return rows.isNotEmpty;
  }

  Future<TxnDetail> detail(int id) async {
    final row = await _get(id);
    final group = row.transferGroupId;
    return TxnDetail(
      row,
      await (db.select(db.txnSplits)..where((s) => s.txnId.equals(id))).get(),
      await _tagNames(id),
      other: group == null
          ? null
          : (await _legs(group)).firstWhere((leg) => leg.id != id),
    );
  }

  /// Account and category ids used last time, to prefill the form.
  Future<int?> lastUsed(String key) async {
    final row = await (db.select(
      db.appSettings,
    )..where((s) => s.key.equals(key))).getSingleOrNull();
    return row == null ? null : int.tryParse(row.value);
  }

  /// Newest first. [limit] null means everything.
  Stream<List<TxnView>> watch(TransactionQuery query, {int? limit}) =>
      _select(query, limit).watch().map(_views);

  Future<List<TxnView>> find(TransactionQuery query, {int? limit}) =>
      _select(query, limit).get().then(_views);

  /// Income and expense for the month, or payday cycle, containing [day].
  Stream<PeriodTotals> watchMonthTotals(DateTime day, {int monthStartDay = 1}) {
    final period = PeriodResolver(monthStartDay: monthStartDay).month(day);
    int stamp(DateTime d) => d.toUtc().millisecondsSinceEpoch;
    return db
        .customSelect(
          'SELECT '
          "COALESCE(SUM(CASE type WHEN 'income' THEN amount_centavos END), 0) "
          'AS income, '
          "COALESCE(SUM(CASE type WHEN 'expense' THEN amount_centavos END), 0) "
          'AS expense FROM txn WHERE occurred_at >= ? AND occurred_at < ?',
          variables: [
            Variable<int>(stamp(period.start)),
            Variable<int>(stamp(period.endExclusive)),
          ],
          readsFrom: {db.txns},
        )
        .watchSingle()
        .map(
          (row) => PeriodTotals(
            incomeCentavos: row.read<int>('income'),
            expenseCentavos: row.read<int>('expense'),
          ),
        );
  }

  Stream<List<TagUsage>> watchTags() => db
      .customSelect(
        'SELECT g.id, g.name, COUNT(t.txn_id) AS n FROM tag g '
        'LEFT JOIN txn_tag t ON t.tag_id = g.id '
        'GROUP BY g.id ORDER BY g.name_key',
        readsFrom: {db.tags, db.txnTags},
      )
      .watch()
      .map(
        (rows) => [
          for (final row in rows)
            TagUsage(
              row.read<int>('id'),
              row.read<String>('name'),
              row.read<int>('n'),
            ),
        ],
      );

  /// Only a tag on no transaction can be deleted.
  Future<void> deleteTag(int id) => db.runMutation('delete', 'tag', () async {
    final used = await (db.select(
      db.txnTags,
    )..where((t) => t.tagId.equals(id))).get();
    if (used.isNotEmpty) throw StateError('tag is in use');
    final old = await (db.select(
      db.tags,
    )..where((t) => t.id.equals(id))).getSingle();
    await (db.delete(db.tags)..where((t) => t.id.equals(id))).go();
    return Change(null, entityId: id, before: {'name': old.name});
  });

  Selectable<QueryRow> _select(TransactionQuery query, int? limit) {
    final (where, variables) = query.where();
    return db.customSelect(
      'SELECT t.id, t.type, t.flow, t.amount_centavos, t.occurred_at, t.payee, '
      't.note, a.name AS account, c.name AS category, c.icon AS icon, '
      'EXISTS (SELECT 1 FROM txn_split s WHERE s.txn_id = t.id) AS split, '
      '(SELECT GROUP_CONCAT(g.name, char(31)) FROM txn_tag x '
      'JOIN tag g ON g.id = x.tag_id WHERE x.txn_id = t.id) AS tags '
      'FROM txn t JOIN account a ON a.id = t.account_id '
      'LEFT JOIN category c ON c.id = t.category_id '
      'WHERE $where ORDER BY t.occurred_at DESC, t.id DESC LIMIT ?',
      variables: [...variables, Variable<int>(limit ?? -1)],
      readsFrom: {
        db.txns,
        db.accounts,
        db.categories,
        db.txnSplits,
        db.txnTags,
        db.tags,
      },
    );
  }

  static List<TxnView> _views(List<QueryRow> rows) => [
    for (final row in rows)
      TxnView(
        id: row.read<int>('id'),
        type: TxnType.values.byName(row.read<String>('type')),
        isInflow: row.read<String>('flow') == 'in',
        amountCentavos: row.read<int>('amount_centavos'),
        occurredAt: DateTime.fromMillisecondsSinceEpoch(
          row.read<int>('occurred_at'),
          isUtc: true,
        ).toLocal(),
        accountName: row.read<String>('account'),
        categoryName: row.readNullable<String>('category'),
        categoryIcon: row.readNullable<String>('icon'),
        isSplit: row.read<int>('split') == 1,
        payee: row.readNullable<String>('payee'),
        note: row.readNullable<String>('note'),
        tags: row.readNullable<String>('tags')?.split('\u001f') ?? const [],
      ),
  ];

  int get _now => db.now().toUtc().millisecondsSinceEpoch;

  static void _checkAmount(int centavos) {
    if (centavos <= 0 || centavos > Money.maxCentavos) {
      throw ArgumentError('amount out of range');
    }
  }

  static void _checkTransfer(TransferDraft draft) {
    _checkAmount(draft.amountCentavos);
    if (draft.fromAccountId == draft.toAccountId) {
      throw ArgumentError('choose two different accounts');
    }
  }

  Future<void> _checkCategories(TxnDraft draft) async {
    final List<int> ids;
    if (draft.splits.isEmpty) {
      final id = draft.categoryId;
      if (id == null) throw ArgumentError('a category is required');
      ids = [id];
    } else {
      if (draft.categoryId != null || draft.splits.length < 2) {
        throw ArgumentError('a split needs two or more lines');
      }
      for (final line in draft.splits) {
        _checkAmount(line.amountCentavos);
      }
      final total = draft.splits.fold(0, (sum, l) => sum + l.amountCentavos);
      if (total != draft.amountCentavos) {
        throw ArgumentError('split lines do not add up');
      }
      ids = [for (final line in draft.splits) line.categoryId];
    }
    for (final id in ids) {
      final category = await (db.select(
        db.categories,
      )..where((c) => c.id.equals(id))).getSingle();
      if (category.kind != draft.kind.name) {
        throw ArgumentError('category does not match the transaction type');
      }
    }
  }

  TxnsCompanion _row(TxnDraft draft) {
    final payee = _clean(draft.payee);
    return TxnsCompanion(
      type: Value(draft.kind.name),
      flow: Value(draft.kind == CategoryKind.income ? 'in' : 'out'),
      amountCentavos: Value(draft.amountCentavos),
      occurredAt: Value(draft.occurredAt.toUtc().millisecondsSinceEpoch),
      accountId: Value(draft.accountId),
      categoryId: Value(draft.splits.isEmpty ? draft.categoryId : null),
      payee: Value(payee),
      payeeNormalized: Value(payee?.toLowerCase()),
      note: Value(_clean(draft.note)),
    );
  }

  Future<void> _writeLines(int id, TxnDraft draft) async {
    for (final line in draft.splits) {
      await db
          .into(db.txnSplits)
          .insert(
            TxnSplitsCompanion.insert(
              txnId: id,
              categoryId: line.categoryId,
              amountCentavos: line.amountCentavos,
            ),
          );
    }
    for (final raw in draft.tags) {
      final name = raw.trim();
      if (name.isEmpty) continue;
      final key = name.toLowerCase();
      final existing = await (db.select(
        db.tags,
      )..where((t) => t.nameKey.equals(key))).getSingleOrNull();
      final tagId =
          existing?.id ??
          await db
              .into(db.tags)
              .insert(TagsCompanion.insert(name: name, nameKey: key));
      await db
          .into(db.txnTags)
          .insert(
            TxnTagsCompanion.insert(txnId: id, tagId: tagId),
            mode: InsertMode.insertOrIgnore,
          );
    }
  }

  Future<void> _clearLines(int id) async {
    await (db.delete(db.txnSplits)..where((s) => s.txnId.equals(id))).go();
    await (db.delete(db.txnTags)..where((t) => t.txnId.equals(id))).go();
  }

  Future<TxnRow> _get(int id) =>
      (db.select(db.txns)..where((t) => t.id.equals(id))).getSingle();

  Future<List<TxnRow>> _legs(String group) =>
      (db.select(db.txns)..where((t) => t.transferGroupId.equals(group))).get();

  Future<List<String>> _tagNames(int id) async {
    final query = db.select(db.txnTags).join([
      innerJoin(db.tags, db.tags.id.equalsExp(db.txnTags.tagId)),
    ])..where(db.txnTags.txnId.equals(id));
    return [for (final row in await query.get()) row.readTable(db.tags).name];
  }

  /// Audit view of a transaction.
  Future<Map<String, Object?>> _snapshot(int id) async {
    final row = await _get(id);
    final splits = await (db.select(
      db.txnSplits,
    )..where((s) => s.txnId.equals(id))).get();
    return {
      'type': row.type,
      'flow': row.flow,
      'amount_centavos': row.amountCentavos,
      'account_id': row.accountId,
      'category_id': row.categoryId,
      'occurred_at': DateTime.fromMillisecondsSinceEpoch(
        row.occurredAt,
        isUtc: true,
      ).toIso8601String(),
      'payee': row.payee,
      'note': row.note,
      'transfer_group_id': row.transferGroupId,
      'splits': [
        for (final s in splits)
          {'category_id': s.categoryId, 'amount_centavos': s.amountCentavos},
      ],
      'tags': await _tagNames(id),
    };
  }

  static Map<String, Object?> _transferValues(TransferDraft draft) => {
    'from_account_id': draft.fromAccountId,
    'to_account_id': draft.toAccountId,
    'amount_centavos': draft.amountCentavos,
    'occurred_at': draft.occurredAt.toUtc().toIso8601String(),
    'note': _clean(draft.note),
  };

  Future<void> _remember(String key, int id) => db
      .into(db.appSettings)
      .insertOnConflictUpdate(
        AppSettingsCompanion.insert(key: key, value: '$id'),
      );

  Future<int> _count(String sql, int id) async {
    final row = await db
        .customSelect(sql, variables: [Variable<int>(id)])
        .getSingle();
    return row.read<int>('n');
  }

  static String? _clean(String? text) {
    final trimmed = text?.trim() ?? '';
    return trimmed.isEmpty ? null : trimmed;
  }
}
