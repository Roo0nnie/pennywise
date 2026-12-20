import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/application/profile_service.dart';
import 'package:mobile/application/reports/csv_exporter.dart';
import 'package:mobile/application/reports/report.dart';
import 'package:mobile/application/reports/transaction_register.dart';
import 'package:mobile/application/transaction_service.dart';
import 'package:mobile/domain/formats.dart';

import 'support.dart';

void main() {
  test('register CSV: header block, oldest first, safe cells', () async {
    final store = temporaryStore();
    final db = await store.open();
    final fx = await Fixture.create(db, profile: true);
    final txns = TransactionService(db);
    await txns.create(
      fx.expense(at: DateTime(2026, 2, 2), payee: '=SUM(A1)', tags: ['a']),
    );
    await txns.create(
      fx.expense(at: DateTime(2026, 1, 1), payee: 'Bread, "fresh"'),
    );
    const formats = AppFormats(dateStyle: DateStyle.iso);
    final data = await TransactionRegister(
      transactions: txns,
      profiles: ProfileService(db),
      formatDate: formats.date,
      labels: const RegisterLabels(
        title: 'Transaction Register',
        user: 'User',
        period: 'Period',
        allDates: 'All dates',
        columns: [
          'Date',
          'Account',
          'Category',
          'Payee',
          'Amount',
          'Tags',
          'N',
        ],
        transfer: 'Transfer',
        adjustment: 'Adjustment',
        split: 'Split',
      ),
    ).build(const ReportFilter());
    final text = utf8.decode(const CsvExporter().export(data, formats));

    expect(text.split('\r\n'), [
      'Transaction Register',
      'User,Alex',
      'Period,All dates',
      '',
      'Date,Account,Category,Payee,Amount,Tags,N',
      '2026-01-01,Wallet,Food,"Bread, ""fresh""",-25.00,,',
      "2026-02-02,Wallet,Food,'=SUM(A1),-25.00,a,",
      '',
    ]);
    await db.close();
    await store.erase();
  });
}
