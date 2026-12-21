@Timeout(Duration(seconds: 120))
library;

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/application/budget_service.dart';
import 'package:mobile/application/insights_service.dart';
import 'package:mobile/application/transaction_service.dart';
import 'package:mobile/data/database.dart';
import 'package:mobile/data/database_store.dart';

import 'bench_support.dart';
import 'synthetic.dart';

/// RL-3: speed at 50,000 transactions on a real encrypted database. Run it
/// alone with `flutter test --no-pub test/pw/scale_benchmark_test.dart`.
/// Reading all 50,000 rows into objects (the report path) has no PRD target.
const allRowsTarget = Duration(seconds: 5);

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late ScaleDb scale;
  late AppDatabase db;
  late TransactionService txns;

  setUpAll(() async {
    scale = await ScaleDb.create();
    db = scale.db;
    txns = TransactionService(db);
    final budgets = BudgetService(db);
    await budgets.create(
      categoryId: null,
      type: PeriodType.monthly,
      limitCentavos: 50000000,
    );
    await budgets.create(
      categoryId: scale.fx.category('food'),
      type: PeriodType.monthly,
      limitCentavos: 2000000,
    );
    // ignore: avoid_print
    print(
      'BENCH generate $scaleRows rows: ${scale.generated.inMilliseconds} ms, '
      'file ${(sizeOf(scale.store.file) / 1048576).toStringAsFixed(1)} MB',
    );
  });

  tearDownAll(() => scale.dispose());

  test('dataset is the right size and synthetic', () async {
    final row = await db
        .customSelect('SELECT COUNT(*) AS n FROM txn')
        .getSingle();
    expect(row.read<int>('n'), scaleRows);
    final payees = await db
        .customSelect(
          "SELECT COUNT(*) AS n FROM txn WHERE payee NOT LIKE 'shop %'",
        )
        .getSingle();
    expect(payees.read<int>('n'), 0);
  });

  test('cold open and the first dashboard query', () async {
    // A fresh handle on the same file, as at app start: key, cipher check,
    // integrity check and migration check, then the Home queries.
    await bench(
      'cold open + first dashboard query',
      coldStartTarget,
      runs: 1,
      () async {
        final reopened = await DatabaseStore(
          file: scale.store.file,
          keys: scale.store.keys,
          build: (e) => AppDatabase(e, now: () => scaleToday),
        ).open();
        final insights = InsightsService(reopened);
        final period = (await insights.resolver()).month(scaleToday);
        await insights.totals(period);
        await reopened.close();
      },
    );
  });

  test('saving one transaction stays under 300 ms', () async {
    final times = <int>[];
    for (var i = 0; i < 20; i++) {
      final watch = Stopwatch()..start();
      await txns.create(
        scale.fx.expense(
          amount: 1000 + i,
          payee: 'bench $i',
          at: scaleToday,
          tags: i.isEven ? ['sample'] : const [],
        ),
      );
      times.add(watch.elapsedMilliseconds);
    }
    times.sort();
    // ignore: avoid_print
    print(
      'BENCH save: median ${times[10]} ms, max ${times.last} ms '
      '(limit ${saveTarget.inMilliseconds} ms)',
    );
    // The typical save must meet the target; no save may be wildly slower.
    expect(times[10], lessThan(saveTarget.inMilliseconds), reason: 'median');
    expect(times.last, lessThan(saveTarget.inMilliseconds * 4), reason: 'max');
    // The balance is derived from the rows, so it must be fast as well.
    await bench(
      'account balance at 50k',
      filterTarget,
      () => txns.balanceOf(scale.fx.wallet),
    );
  });

  group('filters', () {
    int food() => scale.fx.category('food');
    final cases = <String, TransactionQuery Function()>{
      'none': () => const TransactionQuery(),
      'date range (one month)': () =>
          TransactionQuery(from: DateTime(2026, 3), to: DateTime(2026, 3, 31)),
      'date range (all)': () =>
          TransactionQuery(from: DateTime(2024), to: DateTime(2027)),
      'type income': () => const TransactionQuery(types: {TxnType.income}),
      'type expense': () => const TransactionQuery(types: {TxnType.expense}),
      'account': () => TransactionQuery(accountId: scale.fx.wallet),
      'category': () => TransactionQuery(categoryId: food()),
      'amount range': () =>
          const TransactionQuery(minCentavos: 100, maxCentavos: 200),
      'amount min only': () => const TransactionQuery(minCentavos: 90000),
      'tag': () => const TransactionQuery(tagId: 1),
      'payee': () => const TransactionQuery(payee: 'shop 7'),
      'payee no match': () => const TransactionQuery(payee: 'nothing here'),
      'combined: category+payee+amount+tag': () => TransactionQuery(
        categoryId: food(),
        payee: 'shop',
        minCentavos: 1000,
        tagId: 1,
      ),
      'combined: everything': () => TransactionQuery(
        from: DateTime(2025),
        to: DateTime(2026, 6, 30),
        types: {TxnType.expense},
        accountId: scale.fx.wallet,
        categoryId: food(),
        minCentavos: 500,
        maxCentavos: 90000,
        tagId: 1,
        payee: 'shop',
      ),
    };
    for (final entry in cases.entries) {
      test(entry.key, () async {
        final query = entry.value();
        // Screen path (first page) and the report path (everything).
        await bench(
          'filter "${entry.key}" first page',
          filterTarget,
          () => txns.find(query, limit: 200),
        );
        // Reports read every match; no screen does. A looser limit.
        await bench(
          'filter "${entry.key}" all rows',
          allRowsTarget,
          () => txns.find(query),
        );
      });
    }
  });

  group('dashboard and insights', () {
    late InsightsService insights;
    setUp(() => insights = InsightsService(db));

    test('Home totals, balances and budgets', () async {
      final resolver = await insights.resolver();
      final month = resolver.month(scaleToday);
      await bench(
        'period totals',
        dashboardTarget,
        () => insights.totals(month),
      );
      await bench(
        'account balances',
        dashboardTarget,
        () async => (await _firstBalances(db)),
      );
      await bench(
        'budget progress',
        dashboardTarget,
        () => BudgetService(db).progress(activeOn: scaleToday),
      );
      await bench(
        'month totals stream',
        dashboardTarget,
        () => txns.watchMonthTotals(scaleToday).first,
      );
    });

    test('whole Home screen load', () async {
      final resolver = await insights.resolver();
      final month = resolver.month(scaleToday);
      await bench('home: all queries together', dashboardTarget, () async {
        await Future.wait([
          insights.totals(month),
          _firstBalances(db),
          BudgetService(db).progress(activeOn: scaleToday),
          insights.insights(),
          insights.savings(),
          txns.find(const TransactionQuery(), limit: 20),
        ]);
      });
    });

    test('charts: spend by category, trend, savings, insights', () async {
      final resolver = await insights.resolver();
      final month = resolver.month(scaleToday);
      await bench(
        'spend by category (month)',
        dashboardTarget,
        () => insights.spendByCategory(month),
      );
      await bench(
        'spend by category (all 2 years)',
        dashboardTarget,
        () => insights.spendByCategory(
          Period(DateTime(2024), DateTime(2026, 12, 31)),
        ),
      );
      final buckets = [
        for (var m = 0; m < 24; m++) resolver.month(DateTime(2024, 7 + m, 15)),
      ];
      await bench(
        'trend, 24 months',
        dashboardTarget,
        () => insights.trend(buckets),
      );
      await bench('savings summary', dashboardTarget, insights.savings);
      await bench('insights', dashboardTarget, insights.insights);
    });
  });
}

Future<Object> _firstBalances(AppDatabase db) => db
    .customSelect(
      'SELECT a.id, a.opening_balance_centavos + '
      "COALESCE(SUM(CASE t.flow WHEN 'in' THEN t.amount_centavos "
      'ELSE -t.amount_centavos END), 0) AS balance '
      'FROM account a LEFT JOIN txn t ON t.account_id = a.id '
      'GROUP BY a.id ORDER BY a.id',
    )
    .get();
