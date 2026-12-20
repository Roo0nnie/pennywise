import 'dart:convert';

import 'package:drift/drift.dart';

import 'app_log.dart';
import 'schema_versions.dart';

part 'database.g.dart';

@DataClassName('ProfileRow')
class Profiles extends Table {
  @override
  String get tableName => 'profile';

  IntColumn get id => integer()();
  TextColumn get username => text()();
  IntColumn get createdAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('SettingRow')
class AppSettings extends Table {
  @override
  String get tableName => 'app_setting';

  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

@DataClassName('AuditRow')
class AuditLogs extends Table {
  @override
  String get tableName => 'audit_log';

  IntColumn get id => integer().autoIncrement()();
  IntColumn get ts => integer()();
  TextColumn get action => text()();
  TextColumn get entityType => text()();
  TextColumn get entityId => text()();
  TextColumn get oldJson => text().nullable()();
  TextColumn get newJson => text().nullable()();
}

@DataClassName('AccountRow')
class Accounts extends Table {
  @override
  String get tableName => 'account';

  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get type => text()();
  IntColumn get openingBalanceCentavos => integer()();
  IntColumn get archivedAt => integer().nullable()();
}

@DataClassName('CategoryRow')
class Categories extends Table {
  @override
  String get tableName => 'category';

  IntColumn get id => integer().autoIncrement()();

  /// Stable key of a default category, so seeding twice adds nothing.
  TextColumn get slug => text().nullable().unique()();
  TextColumn get name => text()();
  TextColumn get kind => text()();
  IntColumn get parentId => integer().nullable().references(Categories, #id)();
  IntColumn get color => integer()();
  TextColumn get icon => text()();
  IntColumn get sortOrder => integer()();
  IntColumn get archivedAt => integer().nullable()();
}

@DataClassName('TxnRow')
@TableIndex(name: 'txn_occurred_at', columns: {#occurredAt})
@TableIndex(name: 'txn_account', columns: {#accountId})
@TableIndex(name: 'txn_category', columns: {#categoryId})
@TableIndex(name: 'txn_payee', columns: {#payeeNormalized})
@TableIndex(name: 'txn_amount', columns: {#amountCentavos})
@TableIndex(name: 'txn_group', columns: {#transferGroupId})
@TableIndex(name: 'txn_entered', columns: {#accountId, #createdAt})
class Txns extends Table {
  @override
  String get tableName => 'txn';

  IntColumn get id => integer().autoIncrement()();
  TextColumn get type => text()();
  TextColumn get flow => text()();
  IntColumn get amountCentavos =>
      integer().check(const CustomExpression<bool>('amount_centavos > 0'))();
  IntColumn get occurredAt => integer()();
  IntColumn get accountId => integer().references(Accounts, #id)();
  IntColumn get categoryId =>
      integer().nullable().references(Categories, #id)();
  TextColumn get payee => text().nullable()();
  TextColumn get note => text().nullable()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  /// Shared by the two legs of a transfer.
  TextColumn get transferGroupId => text().nullable()();

  /// Lower-cased payee, so search can use an index.
  TextColumn get payeeNormalized => text().nullable()();
}

/// A portion of one transaction assigned to a category.
@DataClassName('SplitRow')
@TableIndex(name: 'txn_split_txn', columns: {#txnId})
@TableIndex(name: 'txn_split_category', columns: {#categoryId})
class TxnSplits extends Table {
  @override
  String get tableName => 'txn_split';

  IntColumn get id => integer().autoIncrement()();
  IntColumn get txnId => integer().references(Txns, #id)();
  IntColumn get categoryId => integer().references(Categories, #id)();
  IntColumn get amountCentavos =>
      integer().check(const CustomExpression<bool>('amount_centavos > 0'))();
}

@DataClassName('TagRow')
class Tags extends Table {
  @override
  String get tableName => 'tag';

  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();

  /// Lower-cased name: tags are unique regardless of case.
  TextColumn get nameKey => text().unique()();
}

@DataClassName('TxnTagRow')
@TableIndex(name: 'txn_tag_tag', columns: {#tagId})
class TxnTags extends Table {
  @override
  String get tableName => 'txn_tag';

  IntColumn get txnId => integer().references(Txns, #id)();
  IntColumn get tagId => integer().references(Tags, #id)();

  @override
  Set<Column> get primaryKey => {txnId, tagId};
}

/// What a mutation hands back for its audit entry.
class Change<T> {
  const Change(this.value, {required this.entityId, this.before, this.after});

  final T value;
  final Object entityId;
  final Map<String, Object?>? before;
  final Map<String, Object?>? after;
}

@DriftDatabase(
  tables: [
    Profiles,
    AppSettings,
    AuditLogs,
    Accounts,
    Categories,
    Txns,
    TxnSplits,
    Tags,
    TxnTags,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor, {this.now = DateTime.now});

  final DateTime Function() now;

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      // The audit log is append-only, enforced by the database itself.
      for (final verb in ['UPDATE', 'DELETE']) {
        await customStatement(
          'CREATE TRIGGER audit_log_no_${verb.toLowerCase()} '
          'BEFORE $verb ON audit_log '
          "BEGIN SELECT RAISE(ABORT, 'audit_log is append-only'); END",
        );
      }
    },
    onUpgrade: (m, from, to) async {
      // One transaction: a failed step leaves the old version and data.
      try {
        await transaction(() => upgrade(m, from, to));
      } catch (_) {
        throw MigrationFailed();
      }
    },
    beforeOpen: (_) => customStatement('PRAGMA foreign_keys = ON'),
  );

  /// Additive steps only: add tables and columns, never drop or rewrite.
  Future<void> upgrade(Migrator m, int from, int to) => stepByStep(
    from1To2: (m, schema) async {
      await m.addColumn(schema.txn, schema.txn.transferGroupId);
      await m.addColumn(schema.txn, schema.txn.payeeNormalized);
      await m.createTable(schema.txnSplit);
      await m.createTable(schema.tag);
      await m.createTable(schema.txnTag);
      for (final index in [
        schema.txnPayee,
        schema.txnAmount,
        schema.txnGroup,
        schema.txnEntered,
        schema.txnSplitTxn,
        schema.txnSplitCategory,
        schema.txnTagTag,
      ]) {
        await m.createIndex(index);
      }
      await customStatement('UPDATE txn SET payee_normalized = lower(payee)');
    },
  )(m, from, to);

  /// The only write path: the domain write and its audit entry commit
  /// together or not at all.
  Future<T> runMutation<T>(
    String action,
    String entityType,
    Future<Change<T>> Function() body,
  ) => transaction(() async {
    final change = await body();
    await into(auditLogs).insert(
      AuditLogsCompanion.insert(
        ts: now().toUtc().millisecondsSinceEpoch,
        action: action,
        entityType: entityType,
        entityId: '${change.entityId}',
        oldJson: Value(_encode(change.before)),
        newJson: Value(_encode(change.after)),
      ),
    );
    return change.value;
  });

  static String? _encode(Map<String, Object?>? map) =>
      map == null ? null : jsonEncode(redact(map));
}

/// The upgrade could not run. The data is unchanged, not damaged.
class MigrationFailed implements Exception {}
