import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/application/account_service.dart';
import 'package:mobile/application/category_service.dart';
import 'package:mobile/application/transaction_service.dart';
import 'package:mobile/data/database.dart';
import 'package:mobile/data/database_store.dart';

import 'support.dart';

void main() {
  late DatabaseStore store;
  late AppDatabase db;
  late AccountService accounts;
  late TransactionService txns;

  setUp(() async {
    store = temporaryStore();
    db = await store.open();
    accounts = AccountService(db);
    txns = TransactionService(db);
  });

  tearDown(() async {
    await db.close();
    await store.erase();
  });

  Future<(int, int, int)> fixture() async {
    final account = await accounts.create(
      name: 'Wallet',
      type: AccountType.cash,
      openingBalanceCentavos: 10000,
    );
    await CategoryService(db).seedDefaults();
    final all = await db.select(db.categories).get();
    int id(String slug) => all.firstWhere((c) => c.slug == slug).id;
    return (account, id('food'), id('salary'));
  }

  test('balance and month totals follow the transactions', () async {
    final (account, food, salary) = await fixture();
    final now = DateTime.now();
    for (final (kind, amount, category) in [
      (CategoryKind.expense, 2500, food),
      (CategoryKind.income, 100000, salary),
    ]) {
      await txns.create(
        TxnDraft(
          kind: kind,
          amountCentavos: amount,
          accountId: account,
          categoryId: category,
          occurredAt: now,
        ),
      );
    }

    final balance = (await accounts.watchBalances().first).single;
    expect(balance.balanceCentavos, 107500);
    final totals = await txns.watchMonthTotals(now).first;
    expect(totals.incomeCentavos, 100000);
    expect(totals.expenseCentavos, 2500);
  });

  test('a rejected transaction saves neither row nor audit entry', () async {
    final (account, food, _) = await fixture();
    final before = (await db.select(db.auditLogs).get()).length;

    await expectLater(
      txns.create(
        TxnDraft(
          kind: CategoryKind.income,
          amountCentavos: 100,
          accountId: account,
          categoryId: food,
          occurredAt: DateTime.now(),
        ),
      ),
      throwsArgumentError,
    );

    expect(await db.select(db.txns).get(), isEmpty);
    expect((await db.select(db.auditLogs).get()).length, before);
  });

  test('a failure after the write rolls the whole mutation back', () async {
    await expectLater(
      db.runMutation<void>('create', 'account', () async {
        await db.customStatement(
          "INSERT INTO account (name, type, opening_balance_centavos) "
          "VALUES ('x', 'cash', 0)",
        );
        throw StateError('boom');
      }),
      throwsStateError,
    );
    expect(await db.select(db.accounts).get(), isEmpty);
  });

  test('the audit log cannot be changed or deleted', () async {
    await fixture();
    await expectLater(
      db.customStatement("UPDATE audit_log SET action = 'x'"),
      throwsA(anything),
    );
    await expectLater(
      db.customStatement('DELETE FROM audit_log'),
      throwsA(anything),
    );
  });

  test('seeding twice adds no duplicates', () async {
    await CategoryService(db).seedDefaults();
    await CategoryService(db).seedDefaults();
    expect(
      await db.select(db.categories).get(),
      hasLength(defaultCategories.length),
    );
  });

  test('the file is encrypted and unreadable with another key', () async {
    await fixture();
    await db.close();
    final header = String.fromCharCodes(store.file.readAsBytesSync().take(15));
    expect(header, isNot('SQLite format 3'));

    final right = await store.keys.read();
    await store.keys.write('0' * 64);
    await expectLater(store.open(), throwsA(isA<DatabaseUnreadable>()));

    await store.keys.write(right!);
    db = await store.open();
    expect(await db.select(db.accounts).get(), hasLength(1));
  });

  test('erase leaves no file and no key', () async {
    await fixture();
    await db.close();
    await store.erase();
    expect(store.file.existsSync(), isFalse);
    expect(await store.keys.read(), isNull);
    db = await store.open();
  });
}
