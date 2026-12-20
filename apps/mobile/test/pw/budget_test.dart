import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/application/budget_alerts.dart';
import 'package:mobile/application/budget_service.dart';
import 'package:mobile/application/category_service.dart';
import 'package:mobile/application/settings_service.dart';
import 'package:mobile/application/transaction_service.dart';
import 'package:mobile/data/database.dart';
import 'package:mobile/data/database_store.dart';

import 'budget_support.dart';
import 'support.dart';

void main() {
  late DatabaseStore store;
  late AppDatabase db;
  late Fixture fx;
  late TransactionService txns;
  late BudgetService budgets;
  late SettingsService settings;
  late DateTime clock;

  setUp(() async {
    // A Sunday.
    clock = DateTime(2026, 12, 20, 12);
    final temporary = temporaryStore();
    store = DatabaseStore(
      file: temporary.file,
      keys: temporary.keys,
      build: (e) => AppDatabase(e, now: () => clock),
    );
    db = await store.open();
    fx = await Fixture.create(db);
    txns = TransactionService(db);
    budgets = BudgetService(db);
    settings = SettingsService(db);
  });

  tearDown(() async {
    await db.close();
    await store.erase();
  });

  Future<int> spend(
    int amount, {
    String slug = 'food',
    DateTime? at,
    List<SplitLine> splits = const [],
  }) => txns.create(
    fx.expense(amount: amount, slug: slug, at: at ?? clock, splits: splits),
  );

  Future<int> budget({
    String? slug = 'food',
    PeriodType type = PeriodType.monthly,
    int limit = 10000,
    int warn = 80,
    bool rollover = false,
    Period? custom,
  }) => budgets.create(
    categoryId: slug == null ? null : fx.category(slug),
    type: type,
    limitCentavos: limit,
    warnPct: warn,
    rollover: rollover,
    custom: custom,
  );

  Future<BudgetProgress> progress(int id) async =>
      (await budgets.progress()).singleWhere((b) => b.row.id == id);

  Future<List<AuditRow>> audit() async => [
    for (final row in await db.select(db.auditLogs).get())
      if (row.entityType == 'budget') row,
  ];

  Period days(int fromMonth, int from, int toMonth, int to) =>
      Period(DateTime(2026, fromMonth, from), DateTime(2026, toMonth, to));

  group('PeriodResolver', () {
    test('months start on the chosen day', () {
      const resolver = PeriodResolver(monthStartDay: 15);
      expect(
        resolver.month(DateTime(2026, 12, 20)),
        Period(DateTime(2026, 12, 15), DateTime(2027, 1, 14)),
      );
      expect(resolver.month(DateTime(2026, 12, 14)), days(11, 15, 12, 14));
      expect(resolver.month(DateTime(2026, 12, 15)).start.day, 15);
      expect(
        const PeriodResolver().month(DateTime(2028, 2, 29)),
        Period(DateTime(2028, 2), DateTime(2028, 2, 29)),
      );
    });

    test('weeks start on the chosen weekday', () {
      final sunday = DateTime(2026, 12, 20);
      expect(const PeriodResolver().week(sunday), days(12, 14, 12, 20));
      expect(
        const PeriodResolver(firstDayOfWeek: DateTime.sunday).week(sunday),
        days(12, 20, 12, 26),
      );
    });
  });

  group('BG-1 monthly budgets', () {
    test('counts this month\'s expenses, splits and subcategories', () async {
      final id = await budget();
      final meals = await CategoryService(db).create(
        name: 'Meals',
        kind: CategoryKind.expense,
        color: 0,
        icon: 'food',
        parentId: fx.category('food'),
      );
      await spend(2000);
      await spend(
        1000,
        splits: [
          SplitLine(fx.category('food'), 300),
          SplitLine(fx.category('transport'), 700),
        ],
      );
      await txns.create(
        TxnDraft(
          kind: CategoryKind.expense,
          amountCentavos: 500,
          accountId: fx.wallet,
          categoryId: meals,
          occurredAt: clock,
        ),
      );
      // None of these count: other month, category, transfer, adjustment.
      await spend(9000, at: DateTime(2026, 11, 30, 23, 59));
      await spend(9000, at: DateTime(2027));
      await spend(9000, slug: 'transport');
      await txns.createTransfer(
        TransferDraft(
          fromAccountId: fx.wallet,
          toAccountId: await fx.bank(),
          amountCentavos: 100,
          occurredAt: clock,
        ),
      );
      await txns.reconcile(fx.wallet, -500000);

      final result = await progress(id);
      expect(result.period, days(12, 1, 12, 31));
      expect(result.spentCentavos, 2800);
      expect(result.remainingCentavos, 7200);
      expect(result.percent, 28);
      expect((await audit()).single.action, 'create');
    });

    test('progress follows edits and goes negative above the limit', () async {
      final id = await budget();
      final seen = <int>[];
      final sub = budgets.watch().listen(
        (all) => seen.add(all.single.spentCentavos),
      );
      Future<void> until(int value) async {
        for (var i = 0; i < 200 && (seen.isEmpty || seen.last != value); i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
        expect(seen.last, value);
      }

      await until(0);
      final txn = await spend(4000);
      await until(4000);
      await txns.update(txn, fx.expense(amount: 12500, at: clock));
      await until(12500);
      expect((await progress(id)).remainingCentavos, -2500);
      expect((await progress(id)).isOver, isTrue);
      await sub.cancel();
    });
  });

  group('BG-2 weekly, custom and overall', () {
    test('a weekly budget follows the first day of the week', () async {
      await settings.setFirstDayOfWeek(DateTime.sunday);
      final id = await budget(type: PeriodType.weekly);
      expect((await progress(id)).period, days(12, 20, 12, 26));
    });

    test('a custom range and an overall budget', () async {
      final custom = await budget(
        slug: null,
        type: PeriodType.custom,
        custom: days(12, 10, 12, 12),
      );
      await spend(100, at: DateTime(2026, 12, 9, 23, 59));
      await spend(200, at: DateTime(2026, 12, 10));
      await spend(300, slug: 'transport', at: DateTime(2026, 12, 12, 23, 59));
      await spend(
        400,
        at: DateTime(2026, 12, 11),
        splits: [
          SplitLine(fx.category('food'), 100),
          SplitLine(fx.category('rent'), 300),
        ],
      );
      await spend(500, at: DateTime(2026, 12, 13));
      expect((await progress(custom)).spentCentavos, 900);
    });

    test('overlap is rejected, edit and delete are audited', () async {
      final id = await budget();
      await expectLater(budget(), throwsA(isA<BudgetOverlap>()));
      await expectLater(
        budget(type: PeriodType.weekly),
        throwsA(isA<BudgetOverlap>()),
      );
      await budget(slug: 'transport');
      await budget(slug: null);
      await expectLater(budget(slug: null), throwsA(isA<BudgetOverlap>()));

      await budgets.update(id, limitCentavos: 500, warnPct: 50, rollover: true);
      var last = (await audit()).last;
      expect(last.action, 'update');
      expect(jsonDecode(last.oldJson!)['limit_centavos'], 10000);
      expect(jsonDecode(last.newJson!)['limit_centavos'], 500);
      await budgets.delete(id);
      last = (await audit()).last;
      expect(last.action, 'delete');
      expect(await budgets.progress(), hasLength(2));
    });

    test('moving custom dates cannot create an overlap', () async {
      await budget(type: PeriodType.custom, custom: days(12, 1, 12, 5));
      final other = await budget(
        type: PeriodType.custom,
        custom: days(12, 6, 12, 9),
      );
      await expectLater(
        budgets.update(
          other,
          limitCentavos: 1,
          warnPct: 80,
          rollover: false,
          custom: days(12, 5, 12, 9),
        ),
        throwsA(isA<BudgetOverlap>()),
      );
    });

    test('a category with a budget cannot be deleted', () async {
      await budget();
      await spend(100);
      final categories = CategoryService(db);
      await expectLater(
        categories.delete(
          fx.category('food'),
          reassignTo: fx.category('transport'),
        ),
        throwsA(isA<CategoryHasBudgets>()),
      );
      expect(await txns.countForCategory(fx.category('food')), 1);
      await categories.delete(fx.category('rent'));
    });
  });

  group('ST-3 month start day', () {
    test('is audited and only changes new periods', () async {
      final old = await budget();
      await settings.setMonthStartDay(15);
      expect((await settings.watch().first).monthStartDay, 15);
      final entry = (await db.select(db.auditLogs).get()).last;
      expect((entry.action, entry.entityId), ('settings', 'month_start_day'));
      expect((await progress(old)).period, days(12, 1, 12, 31));
      final fresh = await budget(slug: 'transport');
      expect(
        (await progress(fresh)).period,
        Period(DateTime(2026, 12, 15), DateTime(2027, 1, 14)),
      );
    });

    test('accepts only 1 to 28', () {
      for (final day in [0, 29, 31]) {
        expect(() => settings.setMonthStartDay(day), throwsArgumentError);
      }
    });

    test('month totals follow the cycle', () async {
      await spend(100, at: DateTime(2026, 12, 14, 23));
      await spend(200, at: DateTime(2026, 12, 15));
      await spend(400, at: DateTime(2027, 1, 14, 23));
      final totals = await txns
          .watchMonthTotals(clock, monthStartDay: 15)
          .first;
      expect(totals.expenseCentavos, 600);
    });
  });

  group('BG-3 alerts', () {
    late FakeNotifications notifications;
    late BudgetAlerts alerts;

    setUp(() {
      notifications = FakeNotifications();
      alerts = BudgetAlerts(
        budgets,
        notifications,
        (a) async => (a.exceeded ? 'exceeded' : 'warn', 'body'),
      );
    });

    test('each threshold fires once and resets when spending drops', () async {
      final id = await budget();
      await spend(7999);
      await alerts.evaluate();
      expect(notifications.titles, isEmpty);
      final second = await spend(1);
      await alerts.evaluate();
      await alerts.evaluate();
      expect(notifications.titles, ['warn']);
      expect(notifications.shown.single.payload, 'budget:$id');
      final third = await spend(2000);
      await alerts.evaluate();
      await alerts.evaluate();
      expect(notifications.titles, ['warn', 'exceeded']);
      expect((await progress(id)).row.exceededNotifiedAt, isNotNull);

      await txns.delete(third);
      await alerts.evaluate();
      expect((await progress(id)).row.exceededNotifiedAt, isNull);
      expect((await progress(id)).row.warnNotifiedAt, isNotNull);
      await txns.delete(second);
      await alerts.evaluate();
      expect((await progress(id)).row.warnNotifiedAt, isNull);
      expect((await audit()).where((a) => a.action == 'update'), hasLength(4));
      await spend(5000);
      await alerts.evaluate();
      expect(notifications.titles, ['warn', 'exceeded', 'exceeded']);
    });

    test(
      'jumping past both gives one notice; past budgets give none',
      () async {
        await budget(type: PeriodType.custom, custom: days(11, 1, 11, 2));
        await spend(20000, at: DateTime(2026, 11));
        await budget(slug: 'transport', warn: 50);
        await spend(10000, slug: 'transport');
        await alerts.evaluate();
        expect(notifications.titles, ['exceeded']);
      },
    );

    test('the rolled-over amount raises the threshold', () async {
      final id = await budget(rollover: true);
      await (db.update(db.budgets)..where((b) => b.id.equals(id))).write(
        const BudgetsCompanion(rolloverInCentavos: Value(10000)),
      );
      await spend(15999);
      await alerts.evaluate();
      expect(notifications.titles, isEmpty);
      await spend(1);
      await alerts.evaluate();
      expect(notifications.titles, ['warn']);
    });

    test('runs by itself after a commit, not after a rollback', () async {
      await budget();
      final sub = alerts.start();
      await expectLater(
        db.runMutation<void>('create', 'txn', () async {
          await spend(10000);
          throw StateError('rolled back');
        }),
        throwsStateError,
      );
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(notifications.titles, isEmpty);
      await spend(10000);
      for (var i = 0; i < 200 && notifications.titles.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      await sub.cancel();
      expect(notifications.titles, ['exceeded']);
    });

    test('a failing notification does not break anything', () async {
      await budget();
      await spend(10000);
      notifications.fail = true;
      await alerts.evaluate();
    });
  });

  group('BG-4 copy and BG-5 rollover', () {
    test('says when there is nothing to copy', () async {
      await budget();
      final result = await budgets.copyPrevious();
      expect((result.created, result.found), (0, 0));
    });

    test('copies limits and thresholds once, in one audit entry', () async {
      await budget(limit: 500, warn: 60);
      await budget(slug: null, limit: 900);
      await budget(slug: 'transport');
      clock = DateTime(2027, 1, 5);
      await budget(slug: 'transport', limit: 1);
      final before = (await audit()).length;

      final result = await budgets.copyPrevious();
      expect((result.created, result.found), (2, 3));
      final entries = (await audit()).skip(before).toList();
      expect(entries.single.action, 'create');
      expect(jsonDecode(entries.single.newJson!)['created'], hasLength(2));
      final january = [
        for (final b in await budgets.progress())
          if (b.period.contains(clock)) b,
      ];
      expect(january, hasLength(3));
      final food = january.singleWhere(
        (b) => b.row.categoryId == fx.category('food'),
      );
      expect((food.row.limitCentavos, food.row.warnPct), (500, 60));
      expect((await budgets.copyPrevious()).created, 0);
      expect((await audit()).length, before + 1);
    });

    test('carries unused amounts, never negative, snapshotted', () async {
      await budget(rollover: true);
      await budget(slug: 'transport', rollover: true);
      await budget(slug: 'rent');
      await spend(3000);
      await spend(15000, slug: 'transport');
      clock = DateTime(2027, 1, 5);
      await budgets.copyPrevious();

      Future<BudgetProgress> current(String slug) async =>
          (await budgets.progress()).singleWhere(
            (b) =>
                b.row.categoryId == fx.category(slug) &&
                b.period.contains(clock),
          );
      final food = await current('food');
      expect(food.row.rolloverInCentavos, 7000);
      expect(food.limitCentavos, 17000);
      expect((await current('transport')).row.rolloverInCentavos, 0);
      expect((await current('rent')).row.rolloverInCentavos, 0);

      // A late entry in December leaves January's snapshot alone.
      await spend(5000, at: DateTime(2026, 12, 31));
      expect((await current('food')).row.rolloverInCentavos, 7000);

      clock = DateTime(2027, 2, 5);
      await budgets.copyPrevious();
      expect((await current('food')).row.rolloverInCentavos, 17000);
    });

    test('weekly and custom copy to the next equivalent period', () async {
      await budget(type: PeriodType.weekly);
      await budget(
        slug: 'transport',
        type: PeriodType.custom,
        custom: days(12, 11, 12, 20),
      );
      clock = DateTime(2026, 12, 23);
      expect((await budgets.copyPrevious()).created, 2);
      final current = [
        for (final b in await budgets.progress())
          if (b.period.contains(clock)) b.period,
      ];
      expect(
        current,
        unorderedEquals([days(12, 21, 12, 27), days(12, 21, 12, 30)]),
      );
    });

    test('after a month start change the copy fills the gap', () async {
      await budget();
      await settings.setMonthStartDay(15);
      // December is still running, so there is nothing to copy yet.
      expect((await budgets.copyPrevious()).created, 0);
      clock = DateTime(2027, 1, 3);
      expect((await budgets.copyPrevious()).created, 1);
      expect(
        (await budgets.progress()).first.period,
        Period(DateTime(2027), DateTime(2027, 1, 14)),
      );
      clock = DateTime(2027, 1, 20);
      expect((await budgets.copyPrevious()).created, 1);
      expect(
        (await budgets.progress()).first.period,
        Period(DateTime(2027, 1, 15), DateTime(2027, 2, 14)),
      );
    });
  });
}
