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

/// The day the scale dataset ends. Benchmarks pin the clock here, so the
/// "current month" always has data.
final scaleToday = DateTime(2026, 6, 15, 12);

/// A fuller made-up dataset for the scale benchmarks: [count] transactions
/// ending at [scaleToday], mostly expenses over every default expense
/// category, about 6% income, 4% splits, 10% tagged, a few transfers, and one
/// audit entry per transaction as the real save path writes. All names are
/// invented. The same seed gives the same rows.
///
/// Expects a database with no transactions yet (ids start at 1).
Future<void> insertScaleDataset(
  AppDatabase db,
  Fixture fx,
  int count, {
  int? bank,
}) async {
  final random = Random(7);
  final end = scaleToday.toUtc().millisecondsSinceEpoch;
  const step = 1200000; // 20 minutes: 50,000 rows span about 23 months
  final categories = await db.select(db.categories).get();
  final expense = [
    for (final c in categories)
      if (c.kind == 'expense') c.id,
  ];
  final income = [
    for (final c in categories)
      if (c.kind == 'income') c.id,
  ];
  final accounts = [fx.wallet, ?bank];
  await db.batch((batch) {
    for (final tag in ['sample', 'trip', 'gift']) {
      batch.insert(db.tags, TagsCompanion.insert(name: tag, nameKey: tag));
    }
    for (var i = 1; i <= count; i++) {
      final at = end - (count - i) * step;
      final payee = 'shop ${random.nextInt(500)}';
      final isIncome = i % 16 == 0;
      final isTransfer = bank != null && i % 200 == 0;
      final isSplit = !isIncome && !isTransfer && i % 25 == 0;
      final amount = 2 + random.nextInt(100000);
      final account = accounts[random.nextInt(accounts.length)];
      final category = isIncome
          ? income[random.nextInt(income.length)]
          : expense[random.nextInt(expense.length)];
      batch.insert(
        db.txns,
        TxnsCompanion.insert(
          type: isTransfer ? 'transfer' : (isIncome ? 'income' : 'expense'),
          flow: isIncome ? 'in' : 'out',
          amountCentavos: amount,
          occurredAt: at,
          accountId: account,
          categoryId: isSplit || isTransfer
              ? const Value.absent()
              : Value(category),
          payee: Value(payee),
          payeeNormalized: Value(payee),
          transferGroupId: Value(isTransfer ? 'g$i' : null),
          createdAt: at,
          updatedAt: at,
        ),
      );
      if (isSplit) {
        final first = amount ~/ 2 == 0 ? 1 : amount ~/ 2;
        for (final (cat, part) in [
          (category, first),
          (expense[random.nextInt(expense.length)], amount - first),
        ]) {
          // A zero line is invalid; keep both positive.
          batch.insert(
            db.txnSplits,
            TxnSplitsCompanion.insert(
              txnId: i,
              categoryId: cat,
              amountCentavos: part < 1 ? 1 : part,
            ),
          );
        }
      }
      if (i % 10 == 0) {
        batch.insert(
          db.txnTags,
          TxnTagsCompanion.insert(txnId: i, tagId: 1 + random.nextInt(3)),
        );
      }
      batch.insert(
        db.auditLogs,
        AuditLogsCompanion.insert(
          ts: at,
          action: 'create',
          entityType: 'txn',
          entityId: '$i',
          newJson: Value(
            '{"type":"expense","amount_centavos":$amount,"account_id":$account,'
            '"category_id":$category,"payee":"$payee","tags":[],"splits":[]}',
          ),
        ),
      );
    }
  });
}
