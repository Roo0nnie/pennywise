import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/application/account_service.dart';
import 'package:mobile/application/goal_service.dart';
import 'package:mobile/application/transaction_service.dart';
import 'package:mobile/data/database.dart';
import 'package:mobile/data/database_store.dart';

import 'goal_support.dart';
import 'support.dart';

void main() {
  late DatabaseStore store;
  late AppDatabase db;
  late Fixture fx;
  late FakeNotifications notes;
  late GoalService goals;
  late int savings;
  final at = DateTime(2026, 3, 10, 9);

  setUp(() async {
    store = temporaryStore();
    db = await store.open();
    fx = await Fixture.create(db);
    notes = FakeNotifications();
    goals = GoalService(
      db,
      notifications: notes,
      achievedMessage: (name) => (title: 'Goal achieved', body: name),
    );
    savings = await AccountService(db).create(
      name: 'Stash',
      type: AccountType.savings,
      openingBalanceCentavos: 0,
    );
  });

  tearDown(() async {
    await db.close();
    await store.erase();
  });

  Future<GoalView> view(int id) async =>
      (await goals.watch().first).singleWhere((g) => g.id == id);
  Future<GoalRow> row(int id) =>
      (db.select(db.goals)..where((g) => g.id.equals(id))).getSingle();
  Future<List<AuditRow>> audits(String entity) async => [
    for (final a in await db.select(db.auditLogs).get())
      if (a.entityType == entity) a,
  ];
  Future<List<GoalEntryRow>> entries() => db.select(db.goalEntries).get();
  Future<List<TxnRow>> txns() => db.select(db.txns).get();
  Future<int> balance(int account) => TransactionService(db).balanceOf(account);

  Future<int> goal({int target = 1000, int? link}) =>
      goals.create(name: 'Trip', targetCentavos: target, linkedAccountId: link);
  Future<void> give(int id, int amount, {int? from, DateTime? when}) =>
      goals.contribute(
        id,
        amountCentavos: amount,
        occurredAt: when ?? at,
        fromAccountId: from,
      );
  Future<void> take(int id, int amount, {int? to}) => goals.withdraw(
    id,
    amountCentavos: amount,
    occurredAt: at,
    toAccountId: to,
  );

  group('create, edit, delete', () {
    test('a new goal is listed at 0% and audited', () async {
      final id = await goals.create(
        name: '  Trip ',
        targetCentavos: 5000,
        targetDate: DateTime(2027, 1, 5, 18),
        linkedAccountId: savings,
      );
      final goal = await view(id);
      expect(goal.name, 'Trip');
      expect(goal.percent, 0);
      expect(goal.remainingCentavos, 5000);
      expect(goal.targetDate, DateTime(2027, 1, 5));
      expect(goal.linkedAccountName, 'Stash');
      expect((await audits('goal')).single.action, 'create');
    });

    test('rejects a blank name, a target of zero or less', () async {
      for (final (name, target) in [(' ', 100), ('A', 0), ('A', -5)]) {
        await expectLater(
          goals.create(name: name, targetCentavos: target),
          throwsArgumentError,
        );
      }
      final id = await goal();
      await expectLater(
        goals.update(id, name: 'Trip', targetCentavos: 0),
        throwsArgumentError,
      );
      expect((await view(id)).targetCentavos, 1000);
    });

    test('only an active savings account can be linked', () async {
      await expectLater(goal(link: fx.wallet), throwsArgumentError);
      await AccountService(db).setArchived(savings, true);
      await expectLater(goal(link: savings), throwsArgumentError);
      expect(await db.select(db.goals).get(), isEmpty);
    });

    test('an edit persists, keeps an old link and is audited', () async {
      final id = await goal(link: savings);
      await AccountService(db).setArchived(savings, true);
      await goals.update(
        id,
        name: 'Car',
        targetCentavos: 2000,
        linkedAccountId: savings,
      );
      expect((await view(id)).name, 'Car');
      final audit = (await audits('goal')).last;
      expect(audit.action, 'update');
      expect(audit.oldJson, contains('Trip'));
      expect(audit.newJson, contains('Car'));
    });

    test('delete removes the entries, keeps transfers and audits', () async {
      final id = await goal(link: savings);
      await give(id, 300, from: fx.wallet);
      await goals.delete(id);
      expect(await db.select(db.goals).get(), isEmpty);
      expect(await entries(), isEmpty);
      expect(await txns(), hasLength(2));
      expect((await audits('goal')).last.oldJson, contains('contribution'));
      expect(notes.cancelled, [goalNotificationIdBase + id]);
    });
  });

  group('contribute and withdraw', () {
    test('update balance, percent and remaining; audited', () async {
      final id = await goal();
      await give(id, 400);
      await take(id, 150);
      final goalView = await view(id);
      expect(goalView.balanceCentavos, 250);
      expect(goalView.percent, 25);
      expect(goalView.remainingCentavos, 750);
      expect(await audits('goal_entry'), hasLength(2));
      expect(await txns(), isEmpty);
    });

    test('history is newest first', () async {
      final id = await goal();
      await give(id, 1, when: DateTime(2026, 2));
      await give(id, 2, when: DateTime(2026, 3));
      await give(id, 3, when: DateTime(2026, 1));
      final list = await goals.watchEntries(id).first;
      expect([for (final e in list) e.amountCentavos], [2, 1, 3]);
    });

    test('an overdraw or a zero amount saves nothing', () async {
      final id = await goal();
      await give(id, 100);
      await expectLater(take(id, 101), throwsA(isA<GoalOverdrawn>()));
      await expectLater(give(id, 0), throwsArgumentError);
      expect(await entries(), hasLength(1));
      await take(id, 100);
      expect((await view(id)).balanceCentavos, 0);
    });
  });

  group('linked account', () {
    test('a contribution posts a transfer into the linked account', () async {
      final id = await goal(link: savings);
      await give(id, 300, from: fx.wallet);
      expect(await balance(savings), 300);
      expect(await balance(fx.wallet), 9700);
      final legs = await txns();
      expect(legs.map((t) => t.type), everyElement('transfer'));
      final entry = (await entries()).single;
      expect(entry.transferGroupId, legs.first.transferGroupId);
    });

    test('a withdrawal posts a transfer to the destination', () async {
      final id = await goal(link: savings);
      final bank = await fx.bank();
      await give(id, 300, from: fx.wallet);
      await take(id, 100, to: bank);
      expect(await balance(savings), 200);
      expect(await balance(bank), 100);
      expect((await view(id)).balanceCentavos, 200);
    });

    test('rejects the linked account or no account as the other', () async {
      final id = await goal(link: savings);
      await expectLater(
        give(id, 1, from: savings),
        throwsA(isA<GoalSameAccount>()),
      );
      await expectLater(give(id, 1), throwsArgumentError);
      await AccountService(db).setArchived(savings, true);
      await expectLater(
        give(id, 1, from: fx.wallet),
        throwsA(isA<GoalAccountArchived>()),
      );
      expect(await entries(), isEmpty);
      expect(await txns(), isEmpty);
    });

    test('an unlinked goal takes no account', () async {
      final id = await goal();
      await expectLater(give(id, 1, from: fx.wallet), throwsArgumentError);
      expect(await txns(), isEmpty);
    });

    for (final table in ['goal_entry', 'txn']) {
      test('a failing $table insert saves nothing', () async {
        final id = await goal(link: savings);
        await db.customStatement(
          'CREATE TRIGGER fail BEFORE INSERT ON $table '
          "BEGIN SELECT RAISE(ABORT, 'boom'); END",
        );
        final before = (await db.select(db.auditLogs).get()).length;
        await expectLater(give(id, 300, from: fx.wallet), throwsA(anything));
        expect(await entries(), isEmpty);
        expect(await txns(), isEmpty);
        expect(await db.select(db.auditLogs).get(), hasLength(before));
      });
    }

    test('deleting the account moves or clears the link', () async {
      final accounts = AccountService(db);
      final other = await accounts.create(
        name: 'Other',
        type: AccountType.savings,
        openingBalanceCentavos: 0,
      );
      final id = await goal(link: savings);
      await accounts.delete(savings, reassignTo: other);
      expect((await row(id)).linkedAccountId, other);
      await accounts.delete(other);
      expect((await row(id)).linkedAccountId, isNull);
    });
  });

  group('achieved', () {
    test('notifies once and returns to active below target', () async {
      final id = await goal();
      await give(id, 999);
      expect((await view(id)).achieved, isFalse);
      expect(notes.shown, isEmpty);

      await give(id, 1);
      expect((await view(id)).achieved, isTrue);
      expect(notes.shown.single.id, goalNotificationIdBase + id);
      expect(notes.shown.single.body, 'Trip');
      expect((await row(id)).achievedNotifiedAt, isNotNull);

      await take(id, 500);
      expect((await view(id)).achieved, isFalse);
      await give(id, 600);
      expect((await view(id)).achieved, isTrue);
      expect(notes.shown, hasLength(1));
    });

    test('lowering the target to the balance also achieves', () async {
      final id = await goal();
      await give(id, 500);
      await goals.update(id, name: 'Trip', targetCentavos: 500);
      expect(notes.shown, hasLength(1));
    });

    test('without permission the status still shows', () async {
      notes.allowed = false;
      final id = await goal();
      await give(id, 1000);
      expect((await view(id)).achieved, isTrue);
      expect(notes.shown, isEmpty);
      expect((await row(id)).achievedNotifiedAt, isNull);
    });

    test('a failing notification keeps the contribution', () async {
      notes.failing = true;
      final id = await goal();
      await give(id, 1000);
      expect((await view(id)).balanceCentavos, 1000);
    });

    test('a rolled back contribution notifies nothing', () async {
      final id = await goal(link: savings);
      await db.customStatement(
        'CREATE TRIGGER fail BEFORE INSERT ON goal_entry '
        "BEGIN SELECT RAISE(ABORT, 'boom'); END",
      );
      await expectLater(give(id, 1000, from: fx.wallet), throwsA(anything));
      expect(notes.shown, isEmpty);
    });
  });
}
