import 'dart:math';

import 'package:drift/drift.dart';
import 'package:mobile/data/database.dart';

import 'support.dart';

/// Made-up data only. The same seed gives the same rows.
Future<void> insertSyntheticTransactions(
  AppDatabase db,
  Fixture fx,
  int count,
) async {
  final random = Random(1);
  final start = DateTime(2024).millisecondsSinceEpoch;
  await db.batch((batch) {
    batch.insert(
      db.tags,
      TagsCompanion.insert(name: 'sample', nameKey: 'sample'),
    );
    for (var i = 1; i <= count; i++) {
      final at = start + i * 1200000;
      final payee = 'shop ${random.nextInt(500)}';
      batch.insert(
        db.txns,
        TxnsCompanion.insert(
          type: 'expense',
          flow: 'out',
          amountCentavos: 1 + random.nextInt(100000),
          occurredAt: at,
          accountId: fx.wallet,
          categoryId: Value(fx.category('food')),
          payee: Value(payee),
          payeeNormalized: Value(payee),
          createdAt: at,
          updatedAt: at,
        ),
      );
      if (i % 10 == 0) {
        batch.insert(db.txnTags, TxnTagsCompanion.insert(txnId: i, tagId: 1));
      }
    }
  });
}
