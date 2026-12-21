import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/application/account_service.dart';
import 'package:mobile/application/category_service.dart';
import 'package:mobile/application/transaction_service.dart';
import 'package:mobile/data/app_log.dart';
import 'package:mobile/data/database.dart';
import 'package:mobile/data/database_store.dart';

import 'support.dart';

void main() {
  late DatabaseStore store;
  late AppDatabase db;
  late Fixture fx;
  late TransactionService txns;
  late DateTime? clock;

  setUp(() async {
    clock = null;
    final temporary = temporaryStore();
    store = DatabaseStore(
      file: temporary.file,
      keys: temporary.keys,
      build: (e) => AppDatabase(e, now: () => clock ?? DateTime.now()),
    );
    db = await store.open();
    fx = await Fixture.create(db);
    txns = TransactionService(db);
  });

  tearDown(() async {
    await db.close();
    await store.erase();
  });

  Future<AuditRow> lastAudit() async =>
      (await db.select(db.auditLogs).get()).last;

  test('a crash in the middle of a mutation leaves no partial rows', () async {
    final copy = Directory.systemTemp.createTempSync('pw_crash');
    // Small cache, so uncommitted pages reach the file before the "crash".
    await db.customStatement('PRAGMA cache_size = 1');
    await db.runMutation<void>('create', 'account', () async {
      for (var i = 0; i < 2000; i++) {
        await db.customStatement(
          'INSERT INTO account (name, type, opening_balance_centavos) '
          "VALUES ('partial $i', 'cash', 0)",
        );
      }
      // What a killed process would leave on disk.
      for (final file in store.file.parent.listSync().whereType<File>()) {
        file.copySync('${copy.path}/${file.uri.pathSegments.last}');
      }
      return const Change(null, entityId: 0);
    });

    expect(
      copy.listSync().any((f) => f.path.endsWith('-journal')),
      isTrue,
      reason: 'the write must be in flight',
    );
    final after = await DatabaseStore(
      file: File('${copy.path}/pennywise.db'),
      keys: store.keys,
    ).open();
    expect(await after.select(after.accounts).get(), hasLength(1));
    await after.close();
  });

  test('secrets never reach the audit log or the logger', () async {
    await db.runMutation(
      'settings',
      'setting',
      () async => const Change(
        null,
        entityId: 'lock',
        after: {'enabled': true, 'pin': '1234'},
      ),
    );
    expect((await lastAudit()).newJson, isNot(contains('1234')));

    final lines = <String>[];
    final log = AppLog(lines.add);
    log.event('opened', {'schema': 2});
    for (final key in ['username', 'amount', 'payee', 'pin']) {
      expect(() => log.event('x', {key: 1}), throwsArgumentError);
    }
    expect(lines, ['opened {schema: 2}']);
  });

  test('edit and delete update balances and keep old values', () async {
    final id = await txns.create(fx.expense(payee: 'Cafe'));
    await txns.update(id, fx.expense(amount: 4000, payee: 'Diner'));
    expect(await txns.balanceOf(fx.wallet), 6000);
    var entry = await lastAudit();
    expect(entry.oldJson, contains('Cafe'));
    expect(entry.newJson, contains('Diner'));

    await txns.delete(id);
    expect(await txns.balanceOf(fx.wallet), 10000);
    entry = await lastAudit();
    expect(entry.action, 'delete');
    expect(entry.oldJson, contains('Diner'));
  });

  test('transfers move money without income or expense', () async {
    final bank = await fx.bank();
    TransferDraft draft(int amount, {int? to}) => TransferDraft(
      fromAccountId: fx.wallet,
      toAccountId: to ?? bank,
      amountCentavos: amount,
      occurredAt: DateTime.now(),
    );
    expect(
      () => txns.createTransfer(draft(100, to: fx.wallet)),
      throwsArgumentError,
    );
    final group = await txns.createTransfer(draft(3000));
    expect(await txns.balanceOf(fx.wallet), 7000);
    expect(await txns.balanceOf(bank), 3000);

    await txns.updateTransfer(group, draft(5000));
    expect(await txns.balanceOf(bank), 5000);
    final totals = await txns.watchMonthTotals(DateTime.now()).first;
    expect(totals.incomeCentavos + totals.expenseCentavos, 0);

    final leg = (await db.select(db.txns).get()).first;
    await txns.delete(leg.id);
    expect(await db.select(db.txns).get(), isEmpty);
  });

  test('reconciling writes one labelled adjustment, or nothing', () async {
    expect(await txns.reconcile(fx.wallet, 10000), isNull);
    expect(await db.select(db.txns).get(), isEmpty);

    final id = await txns.reconcile(fx.wallet, 8000);
    expect(await txns.balanceOf(fx.wallet), 8000);
    final row = (await txns.detail(id!)).row;
    expect((row.type, row.flow), ('adjustment', 'out'));
    expect(row.note, 'Reconciliation adjustment');
    final totals = await txns.watchMonthTotals(DateTime.now()).first;
    expect(totals.expenseCentavos, 0);
  });

  test('accounts: edit, archive and guarded delete', () async {
    final accounts = AccountService(db);
    final bank = await fx.bank();
    await accounts.update(
      bank,
      name: 'Rainy day',
      type: AccountType.savings,
      openingBalanceCentavos: 500,
    );
    expect((await lastAudit()).oldJson, contains('Bank'));
    await accounts.setArchived(bank, true);
    var list = await accounts.watchBalances().first;
    expect(list.last.archived, isTrue);
    expect(list.last.balanceCentavos, 500);
    await accounts.setArchived(bank, false);

    await txns.create(fx.expense());
    await expectLater(accounts.delete(fx.wallet), throwsA(isA<AccountInUse>()));
    await expectLater(
      accounts.delete(fx.wallet, reassignTo: fx.wallet),
      throwsArgumentError,
    );
    await accounts.delete(fx.wallet, reassignTo: bank);
    list = await accounts.watchBalances().first;
    expect(list.single.balanceCentavos, -2000);
  });

  test('reassigning cannot put both transfer legs on one account', () async {
    final bank = await fx.bank();
    await txns.createTransfer(
      TransferDraft(
        fromAccountId: fx.wallet,
        toAccountId: bank,
        amountCentavos: 100,
        occurredAt: DateTime.now(),
      ),
    );
    await expectLater(
      AccountService(db).delete(fx.wallet, reassignTo: bank),
      throwsA(isA<TransferConflict>()),
    );
    expect(await db.select(db.accounts).get(), hasLength(2));
  });

  test('categories: create, nest, reorder and guarded delete', () async {
    final categories = CategoryService(db);
    final food = fx.category('food');
    Future<int> add(String name, {int? parent}) => categories.create(
      name: name,
      kind: CategoryKind.expense,
      color: 1,
      icon: 'food',
      parentId: parent,
    );
    final snacks = await add('Snacks', parent: food);
    await expectLater(
      add('snacks', parent: food),
      throwsA(isA<DuplicateCategory>()),
    );
    await expectLater(add('Chips', parent: snacks), throwsArgumentError);
    await expectLater(
      categories.delete(food),
      throwsA(isA<CategoryHasChildren>()),
    );

    final transport = fx.category('transport');
    await categories.reorder([transport, food]);
    final order = (await categories.watchAll().first).map((c) => c.id);
    expect(order.take(2), [transport, food]);

    final rent = fx.category('rent');
    await txns.create(fx.expense(slug: 'rent'));
    await expectLater(categories.delete(rent), throwsA(isA<CategoryInUse>()));
    await expectLater(
      categories.delete(rent, reassignTo: fx.category('salary')),
      throwsArgumentError,
    );
    await categories.delete(rent, reassignTo: transport);
    expect((await db.select(db.txns).get()).single.categoryId, transport);
  });

  test('tags are counted, unique without case, and deletable unused', () async {
    final id = await txns.create(fx.expense(tags: ['Trip', ' trip ', 'work']));
    var tags = await txns.watchTags().first;
    expect({for (final t in tags) t.name: t.count}, {'Trip': 1, 'work': 1});
    final trip = tags.firstWhere((t) => t.name == 'Trip');
    await expectLater(txns.deleteTag(trip.id), throwsStateError);
    expect((await lastAudit()).newJson, contains('Trip'));

    await txns.update(id, fx.expense(tags: ['work']));
    tags = await txns.watchTags().first;
    expect(tags.firstWhere((t) => t.id == trip.id).count, 0);
    await txns.deleteTag(trip.id);
    expect(await txns.watchTags().first, hasLength(1));
  });

  test('a split must add up, and edits keep old and new lines', () async {
    final food = fx.category('food'), health = fx.category('health');
    await expectLater(
      txns.create(
        fx.expense(splits: [SplitLine(food, 1000), SplitLine(health, 1000)]),
      ),
      throwsArgumentError,
    );
    final id = await txns.create(
      fx.expense(splits: [SplitLine(food, 1500), SplitLine(health, 1000)]),
    );
    expect((await txns.detail(id)).row.categoryId, isNull);
    final found = await txns.find(TransactionQuery(categoryId: health));
    expect(found.single.isSplit, isTrue);

    await txns.update(
      id,
      fx.expense(splits: [SplitLine(food, 500), SplitLine(health, 2000)]),
    );
    final entry = await lastAudit();
    expect(entry.oldJson, contains('1500'));
    expect(entry.newJson, contains('2000'));
  });

  test('filters combine', () async {
    final bank = await fx.bank();
    await txns.create(
      fx.expense(at: DateTime(2026, 1, 10, 9), payee: 'Jollibee'),
    );
    await txns.create(
      fx.expense(account: bank, amount: 9000, payee: '100% Juice', tags: ['x']),
    );
    Future<int> count(TransactionQuery q) async => (await txns.find(q)).length;

    expect(await count(const TransactionQuery()), 2);
    expect(await count(TransactionQuery(to: DateTime(2026, 1, 10))), 1);
    expect(await count(TransactionQuery(from: DateTime(2026, 1, 11))), 1);
    expect(await count(TransactionQuery(accountId: bank)), 1);
    expect(await count(const TransactionQuery(types: {TxnType.income})), 0);
    expect(await count(const TransactionQuery(payee: 'JOLLI')), 1);
    expect(await count(const TransactionQuery(payee: '%')), 1);
    expect(await count(const TransactionQuery(minCentavos: 5000)), 1);
    expect(await count(const TransactionQuery(maxCentavos: 2500)), 1);
    final tag = (await txns.watchTags().first).single.id;
    expect(await count(TransactionQuery(tagId: tag)), 1);
    expect(await count(TransactionQuery(accountId: fx.wallet, tagId: tag)), 0);
  });

  test('a repeat within five minutes looks like a duplicate', () async {
    clock = DateTime(2026, 3, 1, 12);
    await txns.create(fx.expense());
    Future<bool> check({int amount = 2500}) => txns.looksDuplicate(
      amountCentavos: amount,
      accountId: fx.wallet,
      categoryId: fx.category('food'),
    );
    clock = DateTime(2026, 3, 1, 12, 4);
    expect(await check(), isTrue);
    expect(await check(amount: 2600), isFalse);
    clock = DateTime(2026, 3, 1, 12, 6);
    expect(await check(), isFalse);
  });

  test('erase cancels scheduled jobs', () async {
    var cancelled = false;
    final other = temporaryStore();
    await DatabaseStore(
      file: other.file,
      keys: other.keys,
      onErase: [() async => cancelled = true],
    ).erase();
    expect(cancelled, isTrue);
  });

  test('archiving a category keeps history and is audited', () async {
    final categories = CategoryService(db);
    final food = fx.category('food');
    await txns.create(fx.expense());
    await categories.setArchived(food, true);
    Future<CategoryRow> row() async =>
        (await categories.watchAll().first).firstWhere((c) => c.id == food);
    expect((await row()).archivedAt, isNotNull);
    expect((await lastAudit()).entityType, 'category');
    expect(
      (await txns.find(const TransactionQuery())).single.categoryName,
      'Food',
    );
    await categories.setArchived(food, false);
    expect((await row()).archivedAt, isNull);
  });
}
