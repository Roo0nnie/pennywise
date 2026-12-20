import 'dart:convert';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/application/category_service.dart';
import 'package:mobile/application/budget_service.dart';
import 'package:mobile/application/goal_service.dart';
import 'package:mobile/application/recurring_service.dart';
import 'package:mobile/application/reports/account_summary_report.dart';
import 'package:mobile/application/reports/audit_report.dart';
import 'package:mobile/application/reports/budget_report.dart';
import 'package:mobile/application/reports/csv_exporter.dart';
import 'package:mobile/application/reports/goal_report.dart';
import 'package:mobile/application/reports/income_expense_report.dart';
import 'package:mobile/application/reports/json_exporter.dart';
import 'package:mobile/application/reports/report.dart';
import 'package:mobile/application/reports/report_support.dart';
import 'package:mobile/application/reports/spending_trend_report.dart';
import 'package:mobile/application/reports/upcoming_bills_report.dart';
import 'package:mobile/application/reports/xlsx_exporter.dart';
import 'package:mobile/application/transaction_service.dart';
import 'package:mobile/data/database.dart';
import 'package:mobile/data/database_store.dart';
import 'package:mobile/domain/formats.dart';
import 'package:mobile/domain/goal_projection.dart';
import 'package:mobile/l10n/l10n.dart';

import 'support.dart';

const formats = AppFormats(dateStyle: DateStyle.iso);

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late DatabaseStore store;
  late AppDatabase db;
  late Fixture fx;
  late TransactionService txns;
  late ReportEnv env;
  late DateTime clock;

  setUp(() async {
    clock = DateTime(2026, 6, 15, 12);
    final temporary = temporaryStore();
    store = DatabaseStore(
      file: temporary.file,
      keys: temporary.keys,
      build: (e) => AppDatabase(e, now: () => clock),
    );
    db = await store.open();
    fx = await Fixture.create(db, profile: true);
    txns = TransactionService(db);
    env = ReportEnv(
      db: db,
      l10n: lookupAppLocalizations(const Locale('en')),
      formats: formats,
    );
  });

  tearDown(() async {
    await db.close();
    await store.erase();
  });

  TxnDraft income(int amount, DateTime at) => TxnDraft(
    kind: CategoryKind.income,
    amountCentavos: amount,
    accountId: fx.wallet,
    categoryId: fx.category('salary'),
    occurredAt: at,
  );

  /// Every format must produce a file that reads back.
  Future<void> expectAllFormats(ReportData data) async {
    final stamped = data.stamped(clock);
    expect(
      utf8.decode(const CsvExporter().export(stamped, formats)),
      contains(data.title),
    );
    final json = jsonDecode(
      utf8.decode(const JsonExporter().export(stamped, formats)),
    );
    expect(json['meta']['report'], data.title);
    expect(json['data'], hasLength(data.rows.length));
    expect(const XlsxExporter().export(stamped, formats), isNotEmpty);
  }

  group('RP-5 income and expense', () {
    test('totals, split categories, no transfers or adjustments', () async {
      await txns.create(income(100000, DateTime(2026, 6, 1)));
      await txns.create(fx.expense(amount: 3000, at: DateTime(2026, 6, 2)));
      await txns.create(
        fx.expense(
          amount: 5000,
          at: DateTime(2026, 6, 3),
          splits: [
            SplitLine(fx.category('food'), 2000),
            SplitLine(fx.category('transport'), 3000),
          ],
        ),
      );
      final bank = await fx.bank();
      await txns.createTransfer(
        TransferDraft(
          fromAccountId: fx.wallet,
          toAccountId: bank,
          amountCentavos: 9000,
          occurredAt: DateTime(2026, 6, 4),
        ),
      );
      await txns.reconcile(fx.wallet, 1);

      final data = await IncomeExpenseStatement(
        env,
      ).build(const ReportFilter());
      final rows = {
        for (final r in data.rows) '${r[0]}/${r[1]}': (r[2] as Amount).centavos,
      };
      expect(rows['Income/Salary'], 100000);
      expect(rows['Expenses/Food'], 5000);
      expect(rows['Expenses/Transport'], 3000);
      expect(data.rows, hasLength(3));
      expect(
        data.header.map((h) => h.$2),
        containsAll(['₱1,000.00', '₱80.00', '₱920.00']),
      );

      // The dashboard agrees for the same period.
      final totals = await txns.watchMonthTotals(clock).first;
      expect(totals.incomeCentavos, 100000);
      expect(totals.expenseCentavos, 8000);

      await expectAllFormats(data);
    });

    test('filters by account and category', () async {
      final bank = await fx.bank();
      await txns.create(fx.expense(amount: 1000, at: DateTime(2026, 6, 2)));
      await txns.create(
        fx.expense(
          amount: 4000,
          account: bank,
          slug: 'transport',
          at: DateTime(2026, 6, 2),
        ),
      );
      final byAccount = await IncomeExpenseStatement(
        env,
      ).build(ReportFilter(accountId: bank));
      expect(byAccount.rows.map((r) => r[1]), ['Transport']);
      final byCategory = await IncomeExpenseStatement(
        env,
      ).build(ReportFilter(categoryId: fx.category('food')));
      expect(byCategory.rows.map((r) => r[1]), ['Food']);
      final byDate = await IncomeExpenseStatement(env).build(
        ReportFilter(from: DateTime(2026, 7, 1), to: DateTime(2026, 7, 31)),
      );
      expect(byDate.rows, isEmpty);
      await expectAllFormats(byDate);
    });
  });

  group('RP-6 budget vs actual', () {
    test('flags exceeded budgets in every format', () async {
      final budgets = BudgetService(db);
      await budgets.create(
        categoryId: fx.category('food'),
        type: PeriodType.monthly,
        limitCentavos: 10000,
      );
      await txns.create(fx.expense(amount: 12000, at: DateTime(2026, 6, 5)));
      final data = await BudgetVsActual(env).build(const ReportFilter());
      expect(data.rows, hasLength(1));
      final row = data.rows.single;
      expect(row[0], 'Food');
      expect((row[2] as Amount).centavos, 10000);
      expect((row[3] as Amount).centavos, 12000);
      expect((row[4] as Amount).centavos, -2000);
      expect(row[5], '120%');
      expect(row[6], 'Exceeded');
      final stamped = data.stamped(clock);
      expect(
        utf8.decode(const CsvExporter().export(stamped, formats)),
        contains('Exceeded'),
      );
      expect(
        utf8.decode(const JsonExporter().export(stamped, formats)),
        contains('"status":"Exceeded"'),
      );
      await expectAllFormats(data);
    });

    test('no budgets gives no rows', () async {
      final data = await BudgetVsActual(env).build(const ReportFilter());
      expect(data.rows, isEmpty);
      await expectAllFormats(data);
    });

    test('period filter keeps overlapping budgets', () async {
      await BudgetService(db).create(
        categoryId: null,
        type: PeriodType.monthly,
        limitCentavos: 10000,
      );
      final later = await BudgetVsActual(env).build(
        ReportFilter(from: DateTime(2026, 8, 1), to: DateTime(2026, 8, 31)),
      );
      expect(later.rows, isEmpty);
      final june = await BudgetVsActual(env).build(
        ReportFilter(from: DateTime(2026, 6, 10), to: DateTime(2026, 6, 20)),
      );
      expect(june.rows.single[0], 'Overall');
    });
  });

  group('RP-7 goal progress', () {
    test('projection uses the average monthly saving', () {
      // 3 months from January to March, 30,000 saved: 10,000 a month.
      final date = GoalProjection.completion(
        targetCentavos: 100000,
        balanceCentavos: 30000,
        moves: [
          (date: DateTime(2026, 1, 10), centavos: 10000),
          (date: DateTime(2026, 2, 10), centavos: 10000),
          (date: DateTime(2026, 3, 10), centavos: 10000),
        ],
        today: DateTime(2026, 3, 31),
      );
      // 70,000 left at 10,000 a month: 7 months.
      expect(date, DateTime(2026, 10, 31));
    });

    test('no projection without savings or when reached', () {
      expect(
        GoalProjection.completion(
          targetCentavos: 100,
          balanceCentavos: 0,
          moves: const [],
          today: DateTime(2026, 1, 1),
        ),
        isNull,
      );
      expect(
        GoalProjection.completion(
          targetCentavos: 100,
          balanceCentavos: 100,
          moves: [(date: DateTime(2026, 1, 1), centavos: 100)],
          today: DateTime(2026, 1, 1),
        ),
        isNull,
      );
      expect(
        GoalProjection.completion(
          targetCentavos: 100,
          balanceCentavos: 0,
          moves: [
            (date: DateTime(2026, 1, 1), centavos: 50),
            (date: DateTime(2026, 1, 2), centavos: -50),
          ],
          today: DateTime(2026, 1, 3),
        ),
        isNull,
      );
    });

    test('report rows', () async {
      final goals = GoalService(db);
      final trip = await goals.create(name: 'Trip', targetCentavos: 100000);
      await goals.contribute(
        trip,
        amountCentavos: 20000,
        occurredAt: DateTime(2026, 5, 1),
      );
      await goals.contribute(
        trip,
        amountCentavos: 20000,
        occurredAt: DateTime(2026, 6, 1),
      );
      final done = await goals.create(name: 'Phone', targetCentavos: 5000);
      await goals.contribute(
        done,
        amountCentavos: 5000,
        occurredAt: DateTime(2026, 6, 1),
      );
      await goals.create(name: 'Empty', targetCentavos: 5000);

      final data = await GoalProgress(env).build(const ReportFilter());
      final byName = {for (final r in data.rows) r[0]: r};
      final t = byName['Trip']!;
      expect((t[2] as Amount).centavos, 40000);
      expect(t[3], '40%');
      expect(t[4], 'In progress');
      // 40,000 over 2 months, 60,000 left: 3 more months.
      expect(t[6], DateTime(2026, 9, 15));
      expect(t[7], '2026-05-01  +₱200.00\n2026-06-01  +₱200.00');
      expect(byName['Phone']![4], 'Achieved');
      expect(byName['Phone']![6], '—');
      expect(byName['Empty']![6], '—');
      expect(byName['Empty']![7], '—');
      await expectAllFormats(data);
    });
  });

  group('RP-8 account balances', () {
    test(
      'closing equals the derived balance; transfers stay on accounts',
      () async {
        final bank = await fx.bank();
        await txns.create(income(50000, DateTime(2026, 5, 10)));
        await txns.create(fx.expense(amount: 2000, at: DateTime(2026, 6, 2)));
        await txns.createTransfer(
          TransferDraft(
            fromAccountId: fx.wallet,
            toAccountId: bank,
            amountCentavos: 7000,
            occurredAt: DateTime(2026, 6, 3),
          ),
        );
        await txns.reconcile(fx.wallet, 20000);

        final all = await AccountBalanceSummary(
          env,
        ).build(const ReportFilter());
        final wallet = all.rows.firstWhere((r) => r[0] == 'Wallet');
        expect((wallet[1] as Amount).centavos, 10000);
        expect((wallet[5] as Amount).centavos, await txns.balanceOf(fx.wallet));
        expect((wallet[5] as Amount).centavos, 20000);
        final total = all.rows.last;
        expect(total[0], 'Total');

        final june = await AccountBalanceSummary(env).build(
          ReportFilter(from: DateTime(2026, 6, 1), to: DateTime(2026, 6, 30)),
        );
        final w = june.rows.firstWhere((r) => r[0] == 'Wallet');
        // Opening: 100.00 + 500.00 in May.
        expect((w[1] as Amount).centavos, 60000);
        expect((w[2] as Amount).centavos, 0);
        // The expense and the transfer out.
        expect((w[3] as Amount).centavos, 9000);
        expect((w[4] as Amount).centavos, 20000 - (60000 - 9000));
        expect((w[5] as Amount).centavos, 20000);
        final b = june.rows.firstWhere((r) => r[0] == 'Bank');
        expect((b[2] as Amount).centavos, 7000);
        expect((b[5] as Amount).centavos, 7000);

        final one = await AccountBalanceSummary(
          env,
        ).build(ReportFilter(accountId: bank));
        expect(one.rows, hasLength(1));
        await expectAllFormats(all);
      },
    );
  });

  group('RP-9 spending trend', () {
    test('month over month and top categories', () async {
      await txns.create(fx.expense(amount: 10000, at: DateTime(2026, 4, 5)));
      await txns.create(
        fx.expense(amount: 15000, at: DateTime(2026, 5, 5), slug: 'transport'),
      );
      await txns.create(fx.expense(amount: 12000, at: DateTime(2026, 6, 5)));
      final data = await SpendingTrend(env).build(const ReportFilter());
      final months = data.rows.where((r) => r[0] == 'Month').toList();
      expect(months.map((r) => r[1]), ['Apr 2026', 'May 2026', 'Jun 2026']);
      expect(months[0][3], '—');
      expect(months[0][4], '—');
      expect((months[1][3] as Amount).centavos, 5000);
      expect(months[1][4], '50.0%');
      expect(months[2][4], '-20.0%');
      final top = data.rows.where((r) => r[0] == 'Top category').toList();
      expect(top.first[1], 'Food');
      expect((top.first[2] as Amount).centavos, 22000);
      await expectAllFormats(data);
    });

    test('one month shows dashes; filters apply', () async {
      final bank = await fx.bank();
      await txns.create(fx.expense(amount: 1000, at: DateTime(2026, 6, 5)));
      await txns.create(
        fx.expense(amount: 9000, at: DateTime(2026, 6, 6), account: bank),
      );
      final data = await SpendingTrend(
        env,
      ).build(ReportFilter(accountId: bank));
      final month = data.rows.firstWhere((r) => r[0] == 'Month');
      expect((month[2] as Amount).centavos, 9000);
      expect(month[3], '—');
      expect(month[4], '—');
    });

    test('no data gives an empty report', () async {
      final data = await SpendingTrend(env).build(const ReportFilter());
      expect(data.rows, isEmpty);
      await expectAllFormats(data);
    });
  });

  group('RP-10 upcoming bills', () {
    test('next 30 days without skipped or ended schedules', () async {
      final recurring = RecurringService(db);
      ScheduleDraft draft(String payee, DateTime start, {int? reminder}) =>
          ScheduleDraft(
            kind: CategoryKind.expense,
            amountCentavos: 50000,
            accountId: fx.wallet,
            categoryId: fx.category('utilities'),
            frequency: Frequency.monthly,
            startDate: start,
            payee: payee,
            reminderDaysBefore: reminder,
          );
      final rent = await recurring.create(
        draft('Rent', DateTime(2026, 6, 20), reminder: 2),
      );
      final skipped = await recurring.create(
        draft('Gym', DateTime(2026, 6, 25)),
      );
      await recurring.skip(skipped, DateTime(2026, 6, 25));
      final ended = await recurring.create(draft('Old', DateTime(2026, 6, 22)));
      await recurring.end(ended);
      await recurring.create(draft('Far', DateTime(2026, 8, 1)));
      // The edit changes one occurrence only.
      final water = await recurring.create(
        draft('Water', DateTime(2026, 7, 1)),
      );
      await recurring.editOccurrence(
        water,
        DateTime(2026, 7, 1),
        amountCentavos: 7000,
        categoryId: fx.category('utilities'),
      );
      expect(rent, isNonZero);

      final data = await UpcomingBills(env).build(const ReportFilter());
      expect(data.rows.map((r) => r[1]), ['Rent', 'Water']);
      final first = data.rows.first;
      expect(first[0], DateTime(2026, 6, 20));
      expect((first[3] as Amount).centavos, -50000);
      expect(first[5], '2026-06-18');
      expect((data.rows.last[3] as Amount).centavos, -7000);
      expect(data.rows.last[5], '—');
      await expectAllFormats(data);
    });

    test('nothing scheduled gives an empty report', () async {
      final data = await UpcomingBills(env).build(const ReportFilter());
      expect(data.rows, isEmpty);
      await expectAllFormats(data);
    });
  });

  group('RP-11 audit trail', () {
    test('lists entries with old and new values, oldest first', () async {
      final id = await txns.create(
        fx.expense(amount: 1000, at: DateTime(2026, 6, 5)),
      );
      await txns.update(id, fx.expense(amount: 2000, at: DateTime(2026, 6, 5)));
      final data = await AuditTrail(env).build(const ReportFilter());
      final tx = data.rows.where((r) => r[2] == 'txn').toList();
      expect(tx.map((r) => r[1]), ['create', 'update']);
      expect(tx.last[4], contains('1000'));
      expect(tx.last[5], contains('2000'));
      expect(data.rows.first[0], matches(RegExp(r'^\d{4}-\d\d-\d\d \d\d:')));
      await expectAllFormats(data);

      final none = await AuditTrail(env).build(
        ReportFilter(from: DateTime(2020, 1, 1), to: DateTime(2020, 1, 2)),
      );
      expect(none.rows, isEmpty);
    });

    test('never exports PINs or secrets', () async {
      await db.runMutation('settings', 'setting', () async {
        return const Change(
          null,
          entityId: 'lock_pin_hash',
          before: {'value': 'old-hash-1234'},
          after: {'value': 'new-hash-5678'},
        );
      });
      await db.runMutation('update', 'lock', () async {
        return const Change(
          null,
          entityId: 'lock',
          after: {
            'enabled': true,
            'pin': '4821',
            'nested': {
              'salt': 'pepper',
              'list': [
                {'password': 'hunter2'},
              ],
            },
          },
        );
      });
      // Written by hand, as an older version might have.
      await db.customStatement(
        'INSERT INTO audit_log (ts, action, entity_type, entity_id, new_json) '
        "VALUES (1, 'update', 'lock', 'x', '{\"pin\":\"9999\",\"db_key\":\"k\"}')",
      );
      final data = await AuditTrail(env).build(const ReportFilter());
      final all = [
        utf8.decode(const CsvExporter().export(data, formats)),
        utf8.decode(const JsonExporter().export(data, formats)),
      ].join();
      for (final secret in [
        'old-hash-1234',
        'new-hash-5678',
        '4821',
        'pepper',
        'hunter2',
        '9999',
      ]) {
        expect(all, isNot(contains(secret)), reason: secret);
      }
      expect(all, contains('enabled'));
    });

    test('is read-only: the log refuses edits', () async {
      await txns.create(fx.expense(at: DateTime(2026, 6, 5)));
      await expectLater(
        db.customStatement('DELETE FROM audit_log'),
        throwsA(anything),
      );
    });
  });
}
