// A separate process for the crash test. It writes made-up transactions as
// fast as it can until the test kills it, and prints one line after each
// finished write so the test knows what was acknowledged.
//
//   dart run test/pw/tool/crash_writer.dart <db file> <hex key> <account>
//       <second account> <expense category> <seed>
//
// It uses only the Dart libraries (no Flutter), as the background worker does.
import 'dart:io';
import 'dart:math';

import 'package:drift/native.dart';
import 'package:mobile/application/category_service.dart';
import 'package:mobile/application/transaction_service.dart';
import 'package:mobile/data/database.dart';

Future<void> main(List<String> args) async {
  final [path, key, wallet, bank, food, seed] = args;
  final account = int.parse(wallet), other = int.parse(bank);
  final category = int.parse(food);
  final db = AppDatabase(
    NativeDatabase(
      File(path),
      setup: (raw) {
        raw.execute('PRAGMA key = "x\'$key\'"');
        raw.execute('PRAGMA busy_timeout = 2000');
      },
    ),
  );
  final txns = TransactionService(db);
  final random = Random(int.parse(seed));
  stdout.writeln('PID $pid');
  await stdout.flush();
  for (var n = 1; ; n++) {
    final at = DateTime(2026, 1, 1).add(Duration(minutes: n));
    // Three shapes, so a kill can land inside a multi-row write.
    switch (n % 3) {
      case 0:
        await txns.createTransfer(
          TransferDraft(
            fromAccountId: account,
            toAccountId: other,
            amountCentavos: 100 + random.nextInt(9000),
            occurredAt: at,
          ),
        );
      case 1:
        final first = 100 + random.nextInt(5000);
        final second = 100 + random.nextInt(5000);
        await txns.create(
          TxnDraft(
            kind: CategoryKind.expense,
            amountCentavos: first + second,
            accountId: account,
            occurredAt: at,
            splits: [SplitLine(category, first), SplitLine(category, second)],
            payee: 'shop ${random.nextInt(50)}',
            tags: ['crash', 'tag${random.nextInt(5)}'],
          ),
        );
      default:
        await txns.create(
          TxnDraft(
            kind: CategoryKind.expense,
            amountCentavos: 100 + random.nextInt(9000),
            accountId: other,
            categoryId: category,
            occurredAt: at,
            payee: 'shop ${random.nextInt(50)}',
          ),
        );
    }
    stdout.writeln('ACK $n');
    await stdout.flush();
  }
}
