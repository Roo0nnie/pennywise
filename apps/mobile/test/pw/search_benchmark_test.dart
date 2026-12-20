import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/application/transaction_service.dart';

import 'support.dart';
import 'synthetic.dart';

void main() {
  test('every filter answers within a second at 50,000 rows', () async {
    final store = temporaryStore();
    final db = await store.open();
    final fx = await Fixture.create(db);
    await insertSyntheticTransactions(db, fx, 50000);
    final txns = TransactionService(db);
    final food = fx.category('food');

    final queries = <String, TransactionQuery>{
      'none': const TransactionQuery(),
      'date': TransactionQuery(
        from: DateTime(2025, 3),
        to: DateTime(2025, 3, 31),
      ),
      'type': const TransactionQuery(types: {TxnType.income}),
      'account': TransactionQuery(accountId: fx.wallet),
      'category': TransactionQuery(categoryId: food),
      'amount': const TransactionQuery(minCentavos: 100, maxCentavos: 200),
      'tag': const TransactionQuery(tagId: 1),
      'payee': const TransactionQuery(payee: 'shop 7'),
      'no match': const TransactionQuery(payee: 'nothing here'),
      'combined': TransactionQuery(
        categoryId: food,
        payee: 'shop',
        minCentavos: 1000,
        tagId: 1,
      ),
    };
    for (final MapEntry(:key, :value) in queries.entries) {
      final watch = Stopwatch()..start();
      await txns.find(value, limit: 200);
      expect(watch.elapsedMilliseconds, lessThan(1000), reason: key);
    }
    await db.close();
    await store.erase();
  });
}
