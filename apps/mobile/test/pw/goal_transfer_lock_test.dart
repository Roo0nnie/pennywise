import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/application/account_service.dart';
import 'package:mobile/application/goal_service.dart';
import 'package:mobile/application/transaction_service.dart';

import 'support.dart';

void main() {
  test('a goal transfer cannot be deleted from the transaction side', () async {
    final store = temporaryStore();
    final db = await store.open();
    addTearDown(() async {
      await db.close();
      await store.erase();
    });
    final accounts = AccountService(db);
    final wallet = await accounts.create(
      name: 'Wallet',
      type: AccountType.cash,
      openingBalanceCentavos: 10000,
    );
    final savings = await accounts.create(
      name: 'Savings',
      type: AccountType.savings,
      openingBalanceCentavos: 0,
    );
    final txns = TransactionService(db);
    final group = await txns.createTransfer(
      TransferDraft(
        fromAccountId: wallet,
        toAccountId: savings,
        amountCentavos: 500,
        occurredAt: DateTime(2026, 12, 1),
      ),
    );
    final goal = await db.customInsert(
      "INSERT INTO goal (name, target_centavos) VALUES ('Trip', 1000)",
    );
    await db.customStatement(
      'INSERT INTO goal_entry (goal_id, kind, amount_centavos, occurred_at, '
      "transfer_group_id) VALUES (?, 'contribution', 500, 0, ?)",
      [goal, group],
    );
    final leg = (await db.select(db.txns).get()).first;

    await expectLater(txns.delete(leg.id), throwsA(isA<GoalTransferLocked>()));
    expect(await db.select(db.txns).get(), hasLength(2));

    // Deleting the goal frees its transfers.
    await GoalService(db).delete(goal);
    await txns.delete(leg.id);
    expect(await db.select(db.txns).get(), isEmpty);
  });
}
