import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/data/database.dart';
import 'package:mobile/data/database_store.dart';

import 'support.dart';
import 'synthetic.dart';

/// Rows in the scale dataset (the PRD target).
const scaleRows = 50000;

/// Targets from the PRD. They are for a mid-range phone; a PC is far faster,
/// so these are a floor of what a phone must do, not a phone measurement.
const saveTarget = Duration(milliseconds: 300);
const filterTarget = Duration(seconds: 1);
const dashboardTarget = Duration(seconds: 2);
const coldStartTarget = Duration(seconds: 3);

/// A 50,000-row encrypted database in a temporary folder, with the clock
/// pinned to [scaleToday].
class ScaleDb {
  ScaleDb._(this.store, this.db, this.fx, this.bank, this.generated);

  final DatabaseStore store;
  final AppDatabase db;
  final Fixture fx;
  final int bank;
  final Duration generated;

  static Future<ScaleDb> create({int rows = scaleRows}) async {
    final temporary = temporaryStore();
    final store = DatabaseStore(
      file: temporary.file,
      keys: temporary.keys,
      build: (e) => AppDatabase(e, now: () => scaleToday),
    );
    final db = await store.open();
    final fx = await Fixture.create(db, profile: true);
    final bank = await fx.bank();
    final watch = Stopwatch()..start();
    await insertScaleDataset(db, fx, rows, bank: bank);
    return ScaleDb._(store, db, fx, bank, watch.elapsed);
  }

  Future<void> dispose() async {
    await db.close();
    await store.erase();
    try {
      store.file.parent.deleteSync(recursive: true);
    } catch (_) {}
  }
}

/// Runs [body] [runs] times, prints `BENCH name: best ms (all runs; limit)`
/// and fails when even the best run took longer than [limit]. The best run is
/// used because a busy CI runner slows single runs for reasons that have
/// nothing to do with the query; a query that is really too slow is slow in
/// every run. Returns the best time.
Future<Duration> bench(
  String name,
  Duration limit,
  Future<void> Function() body, {
  int runs = 3,
}) async {
  final times = <Duration>[];
  for (var i = 0; i < runs; i++) {
    final watch = Stopwatch()..start();
    await body();
    times.add(watch.elapsed);
  }
  final best = times.reduce((a, b) => a < b ? a : b);
  // ignore: avoid_print
  print(
    'BENCH $name: ${best.inMilliseconds} ms '
    '(runs ${times.map((t) => t.inMilliseconds).join('/')}; '
    'limit ${limit.inMilliseconds} ms)',
  );
  expect(best, lessThan(limit), reason: '$name took ${best.inMilliseconds} ms');
  return best;
}

/// A file or folder size in bytes, for the report.
int sizeOf(File file) => file.existsSync() ? file.lengthSync() : 0;
