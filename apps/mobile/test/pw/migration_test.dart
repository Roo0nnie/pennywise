import 'package:drift/drift.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/data/database.dart';
import 'package:mobile/data/database_store.dart';

import 'schema/schema.dart';
import 'schema/schema_v1.dart' as v1;
import 'support.dart';

const _seed = [
  "INSERT INTO account (id, name, type, opening_balance_centavos) "
      "VALUES (1, 'Wallet', 'cash', 500)",
  'INSERT INTO txn (id, type, flow, amount_centavos, occurred_at, account_id, '
      "payee, created_at, updated_at) VALUES (1, 'expense', 'out', 100, 0, 1, "
      "'Cafe', 0, 0)",
];

class _FailingDatabase extends AppDatabase {
  _FailingDatabase(super.executor);

  @override
  Future<void> upgrade(Migrator m, int from, int to) async {
    await super.upgrade(m, from, to);
    throw StateError('step failed');
  }
}

void main() {
  final verifier = SchemaVerifier(GeneratedHelper());
  final current = GeneratedHelper.versions.last;

  test('every prior version upgrades to the current one', () async {
    final fresh = AppDatabase(await verifier.startAt(current));
    expect(fresh.schemaVersion, current, reason: 'dump the new schema');
    await fresh.close();
    for (final from in GeneratedHelper.versions.where((v) => v < current)) {
      final db = AppDatabase(await verifier.startAt(from));
      await verifier.migrateAndValidate(db, current);
      await db.close();
    }
  });

  test('existing rows survive the upgrade', () async {
    final schema = await verifier.schemaAt(1);
    _seed.forEach(schema.rawDatabase.execute);
    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, current);

    final row = await db.select(db.txns).getSingle();
    expect((row.amountCentavos, row.payee), (100, 'Cafe'));
    expect(row.payeeNormalized, 'cafe');
    expect((await db.select(db.accounts).getSingle()).name, 'Wallet');
    await db.close();
  });

  test('every wallet saved before cards gets its own card details', () async {
    final schema = await verifier.schemaAt(4);
    for (final statement in [
      "INSERT INTO account (id, name, type, opening_balance_centavos) "
          "VALUES (1, 'Cash', 'cash', 0)",
      "INSERT INTO account (id, name, type, opening_balance_centavos) "
          "VALUES (2, 'BPI', 'bank', 0)",
      "INSERT INTO account (id, name, type, opening_balance_centavos) "
          "VALUES (3, 'Card', 'creditCard', 0)",
    ]) {
      schema.rawDatabase.execute(statement);
    }
    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, current);

    final rows = await db.select(db.accounts).get();
    expect(rows, hasLength(3));
    for (final row in rows) {
      expect(row.cardNumber, matches(RegExp(r'^[45]\d{15}$')));
      expect(row.cardExpiry, matches(RegExp(r'^(0[1-9]|1[0-2])/\d{2}$')));
      expect(row.cardCvv, matches(RegExp(r'^\d{3}$')));
      expect(row.cardHolder == null, isTrue);
    }
    expect(rows.map((r) => r.cardBrand), ['none', 'mastercard', 'visa']);
    expect(rows.map((r) => r.cardNumber).toSet(), hasLength(3));
    await db.close();
  });

  test('a failed upgrade keeps the old version and data', () async {
    final store = temporaryStore();
    final key = 'ab' * 32;
    await store.keys.write(key);
    final old = v1.DatabaseAtV1(
      DatabaseStore.encryptedExecutor(store.file, key),
    );
    for (final statement in _seed) {
      await old.customStatement(statement);
    }
    await old.close();

    final failing = DatabaseStore(
      file: store.file,
      keys: store.keys,
      build: _FailingDatabase.new,
    );
    await expectLater(failing.open(), throwsA(isA<MigrationFailed>()));

    final check = v1.DatabaseAtV1(
      DatabaseStore.encryptedExecutor(store.file, key),
    );
    final version = await check.customSelect('PRAGMA user_version').getSingle();
    expect(version.data.values.single, 1);
    final columns = await check.customSelect('PRAGMA table_info(txn)').get();
    expect(
      columns.map((c) => c.data['name']),
      isNot(contains('transfer_group_id')),
    );
    expect(await check.customSelect('SELECT * FROM txn').get(), hasLength(1));
    await check.close();

    // The same file then upgrades normally.
    final db = await store.open();
    expect(await db.select(db.txns).get(), hasLength(1));
    await db.close();
    await store.erase();
  });
}
