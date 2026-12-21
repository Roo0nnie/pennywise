@Timeout(Duration(seconds: 150))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/data/database.dart';
import 'package:mobile/data/database_store.dart';

import 'support.dart';

/// RL-3: a writer process is killed in the middle of repeated writes, again
/// and again, and the database must come back whole. "Whole" means the
/// integrity checks pass and every write is all-or-nothing: no transaction
/// without its audit entry, no half a split, no one-legged transfer.
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  test('killing the writer never leaves a partial row', () async {
    final temporary = temporaryStore();
    final store = DatabaseStore(file: temporary.file, keys: temporary.keys);
    var db = await store.open();
    final fx = await Fixture.create(db);
    final bank = await fx.bank();
    final food = fx.category('food');
    final key = (await store.keys.read())!;
    await db.close();

    var acknowledged = 0;
    var hotJournals = 0;
    // Different amounts of work before each kill, so it lands at different
    // places in the three kinds of write.
    for (final (cycle, delay) in [(1, 40), (2, 5), (3, 120), (4, 17)]) {
      final before = await _auditCount(store);
      final run = await _killAfter(
        file: store.file,
        key: key,
        accounts: (fx.wallet, bank),
        category: food,
        seed: cycle,
        after: delay,
      );
      acknowledged += run.acknowledged;
      // A leftover rollback journal means the kill landed inside a write and
      // reopening had to undo it.
      if (File('${store.file.path}-journal').existsSync()) hotJournals++;

      // Reopening runs the same cipher and integrity checks as app start.
      db = await store.open();
      final audits = await _count(db, 'SELECT COUNT(*) AS n FROM audit_log');
      // Every acknowledged write is on disk, and at most one more finished
      // before the kill without its line being printed.
      expect(
        audits - before,
        inInclusiveRange(run.acknowledged, run.acknowledged + 1),
        reason:
            'cycle $cycle: ${run.acknowledged} acknowledged, '
            '${audits - before} on disk',
      );
      await _expectConsistent(db);
      await db.close();
    }
    // ignore: avoid_print
    print(
      'BENCH crash: 4 kills, $acknowledged acknowledged writes, '
      '$hotJournals hot journals found, all intact',
    );
    expect(acknowledged, greaterThan(100));
    await store.erase();
  });
}

/// Audit rows before a writer starts, read with a short-lived connection.
Future<int> _auditCount(DatabaseStore store) async {
  final db = await store.open();
  try {
    return await _count(db, 'SELECT COUNT(*) AS n FROM audit_log');
  } finally {
    await db.close();
  }
}

Future<int> _count(AppDatabase db, String sql) async =>
    (await db.customSelect(sql).getSingle()).read<int>('n');

Future<void> _expectConsistent(AppDatabase db) async {
  Future<void> none(String what, String sql) async =>
      expect(await db.customSelect(sql).get(), isEmpty, reason: what);

  expect(
    (await db.customSelect('PRAGMA integrity_check').getSingle())
        .data
        .values
        .single,
    'ok',
  );
  await none('cipher integrity', 'PRAGMA cipher_integrity_check');
  await none('foreign keys', 'PRAGMA foreign_key_check');
  await none(
    'a transaction with no audit entry',
    "SELECT t.id FROM txn t WHERE t.transfer_group_id IS NULL AND NOT EXISTS ("
        "SELECT 1 FROM audit_log a WHERE a.entity_type = 'txn' "
        "AND a.action = 'create' AND a.entity_id = CAST(t.id AS TEXT))",
  );
  await none(
    'an audit entry with no transaction',
    "SELECT a.id FROM audit_log a WHERE a.entity_type = 'txn' "
        "AND a.action = 'create' AND a.entity_id NOT IN (SELECT CAST(id AS TEXT) "
        'FROM txn)',
  );
  await none(
    'a transfer without exactly two legs, or without its audit entry',
    'SELECT g FROM (SELECT transfer_group_id AS g, COUNT(*) AS legs, '
        "SUM(flow = 'in') AS ins, SUM(flow = 'out') AS outs FROM txn "
        'WHERE transfer_group_id IS NOT NULL GROUP BY g) '
        'WHERE legs <> 2 OR ins <> 1 OR outs <> 1 OR g NOT IN '
        "(SELECT entity_id FROM audit_log WHERE entity_type = 'transfer')",
  );
  await none(
    'an audit entry for a transfer that is missing',
    "SELECT entity_id FROM audit_log WHERE entity_type = 'transfer' "
        'AND entity_id NOT IN (SELECT transfer_group_id FROM txn '
        'WHERE transfer_group_id IS NOT NULL)',
  );
  await none(
    'a split that does not add up, or has fewer than two lines',
    'SELECT t.id FROM txn t JOIN txn_split s ON s.txn_id = t.id '
        'GROUP BY t.id HAVING SUM(s.amount_centavos) <> t.amount_centavos '
        'OR COUNT(*) < 2',
  );
  await none(
    'a split transaction that lost its lines',
    'SELECT id FROM txn WHERE category_id IS NULL '
        "AND transfer_group_id IS NULL AND type = 'expense' "
        'AND id NOT IN (SELECT txn_id FROM txn_split)',
  );
  await none(
    'a split transaction that lost its tags',
    "SELECT t.id FROM txn t WHERE t.id IN (SELECT txn_id FROM txn_split) "
        'AND NOT EXISTS (SELECT 1 FROM txn_tag x WHERE x.txn_id = t.id)',
  );
  // Counting: the audit log and the data move together.
  final txns = await _count(db, 'SELECT COUNT(*) AS n FROM txn');
  final groups = await _count(
    db,
    'SELECT COUNT(DISTINCT transfer_group_id) AS n FROM txn',
  );
  final creates = await _count(
    db,
    "SELECT COUNT(*) AS n FROM audit_log WHERE entity_type = 'txn' "
    "AND action = 'create'",
  );
  expect(txns - 2 * groups, creates);
}

class _Run {
  _Run(this.acknowledged);

  final int acknowledged;
}

/// Starts the writer, waits until it has acknowledged [after] writes, then
/// kills it without warning. Returns how many writes it acknowledged,
/// counting lines still in the pipe.
Future<_Run> _killAfter({
  required File file,
  required String key,
  required (int, int) accounts,
  required int category,
  required int seed,
  required int after,
}) async {
  final process = await Process.start(
    Platform.resolvedExecutable.contains('flutter_tester')
        ? 'dart'
        : Platform.resolvedExecutable,
    [
      'run',
      'test/pw/tool/crash_writer.dart',
      file.path,
      key,
      '${accounts.$1}',
      '${accounts.$2}',
      '$category',
      '$seed',
    ],
    runInShell: Platform.isWindows,
  );
  final lines = process.stdout
      .transform(utf8.decoder)
      .transform(const LineSplitter());
  var acknowledged = 0;
  int? writerPid;
  final reached = Completer<void>();
  final done = lines.listen((line) {
    if (line.startsWith('PID ')) writerPid = int.parse(line.substring(4));
    if (line.startsWith('ACK ')) {
      acknowledged = int.parse(line.substring(4));
      if (acknowledged >= after && !reached.isCompleted) reached.complete();
    }
  }).asFuture<void>();
  final errors = StringBuffer();
  process.stderr.transform(utf8.decoder).listen(errors.write);
  await reached.future.timeout(
    const Duration(seconds: 60),
    onTimeout: () {
      process.kill(ProcessSignal.sigkill);
      throw StateError('the writer never reached $after writes: $errors');
    },
  );
  // `dart run` starts the real writer as a child, so kill that one too.
  if (writerPid != null) Process.killPid(writerPid!, ProcessSignal.sigkill);
  process.kill(ProcessSignal.sigkill);
  await done.timeout(const Duration(seconds: 20));
  await process.exitCode;
  return _Run(acknowledged);
}
