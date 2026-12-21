@Timeout(Duration(seconds: 180))
library;

import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/application/budget_service.dart';
import 'package:mobile/application/profile_service.dart';
import 'package:mobile/application/reports/account_summary_report.dart';
import 'package:mobile/application/reports/audit_report.dart';
import 'package:mobile/application/reports/budget_report.dart';
import 'package:mobile/application/reports/csv_exporter.dart';
import 'package:mobile/application/reports/export_runner.dart';
import 'package:mobile/application/reports/income_expense_report.dart';
import 'package:mobile/application/reports/json_exporter.dart';
import 'package:mobile/application/reports/pdf_exporter.dart';
import 'package:mobile/application/reports/report.dart';
import 'package:mobile/application/reports/report_support.dart';
import 'package:mobile/application/reports/spending_trend_report.dart';
import 'package:mobile/application/reports/transaction_register.dart';
import 'package:mobile/application/reports/upcoming_bills_report.dart';
import 'package:mobile/application/reports/xlsx_exporter.dart';
import 'package:mobile/application/transaction_service.dart';
import 'package:mobile/domain/formats.dart';
import 'package:mobile/l10n/l10n.dart';

import 'bench_support.dart';
import 'synthetic.dart';

/// Building a report is a database job and writing the file is a CPU job, so
/// they are timed apart. There is no PRD number for reports: the limits below
/// are generous for a PC and say "does not hang", not "is fast on a phone".
const buildLimit = Duration(seconds: 10);
const smallExportLimit = Duration(seconds: 10);
const bigExportLimit = Duration(seconds: 30);

const formats = AppFormats(dateStyle: DateStyle.iso);

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late ScaleDb scale;
  late ReportEnv env;
  late ReportData register;

  setUpAll(() async {
    scale = await ScaleDb.create();
    final budgets = BudgetService(scale.db);
    await budgets.create(
      categoryId: null,
      type: PeriodType.monthly,
      limitCentavos: 50000000,
    );
    env = ReportEnv(
      db: scale.db,
      l10n: lookupAppLocalizations(const Locale('en')),
      formats: formats,
    );
    register = (await _register(env, scale)).stamped(scaleToday);
  });

  tearDownAll(() => scale.dispose());

  test('the register holds every row', () {
    expect(register.rows, hasLength(scaleRows));
  });

  group('build', () {
    test('transaction register, everything', () async {
      await bench('build register (50,000 rows)', buildLimit, () async {
        await _register(env, scale);
      });
    });

    test('transaction register, one month', () async {
      await bench('build register (one month)', buildLimit, () async {
        final txns = TransactionService(scale.db);
        final month = await txns.find(
          TransactionQuery(from: DateTime(2026, 5), to: DateTime(2026, 5, 31)),
        );
        expect(month, isNotEmpty);
      });
    });

    final others = <String, ReportDefinition Function()>{
      'income and expense statement': () => IncomeExpenseStatement(env),
      'budget vs actual': () => BudgetVsActual(env),
      'account balance summary': () => AccountBalanceSummary(env),
      'spending trend': () => SpendingTrend(env),
      'upcoming bills': () => UpcomingBills(env),
      'audit trail (50,000 entries)': () => AuditTrail(env),
    };
    for (final entry in others.entries) {
      test(entry.key, () async {
        await bench('build ${entry.key}', buildLimit, () async {
          await entry.value().build(const ReportFilter());
        });
        await bench('build ${entry.key} with dates', buildLimit, () async {
          await entry.value().build(
            ReportFilter(from: DateTime(2025), to: DateTime(2026, 6, 30)),
          );
        });
      });
    }
  });

  group('export 50,000 rows', () {
    test('CSV', () async {
      late List<int> bytes;
      await bench('export CSV', smallExportLimit, runs: 1, () async {
        bytes = await runExport(const CsvExporter(), register, formats);
      });
      // ignore: avoid_print
      print('BENCH CSV size: ${bytes.length ~/ 1024} KB');
      expect(bytes.length, greaterThan(1000000));
    });

    test('JSON', () async {
      late List<int> bytes;
      await bench('export JSON', smallExportLimit, runs: 1, () async {
        bytes = await runExport(const JsonExporter(), register, formats);
      });
      // ignore: avoid_print
      print('BENCH JSON size: ${bytes.length ~/ 1024} KB');
    });

    test('XLSX', () async {
      late List<int> bytes;
      await bench('export XLSX', bigExportLimit, runs: 1, () async {
        bytes = await runExport(const XlsxExporter(), register, formats);
      });
      // ignore: avoid_print
      print('BENCH XLSX size: ${bytes.length ~/ 1024} KB');
    });

    test(
      'PDF, 5,000 rows then 50,000 rows',
      () async {
        final exporter = PdfExporter(
          regular: File('assets/fonts/Roboto-Regular.ttf').readAsBytesSync(),
          bold: File('assets/fonts/Roboto-Bold.ttf').readAsBytesSync(),
        );
        final small = ReportData(
          title: register.title,
          username: register.username,
          columns: register.columns,
          rows: register.rows.take(5000).toList(),
          header: register.header,
          period: register.period,
          keys: register.keys,
          slug: register.slug,
          generatedAt: scaleToday,
        );
        late List<int> bytes;
        await bench(
          'export PDF (5,000 rows)',
          bigExportLimit,
          runs: 1,
          () async {
            bytes = await runExport(exporter, small, formats);
          },
        );
        // ignore: avoid_print
        print('BENCH PDF 5,000 size: ${bytes.length ~/ 1024} KB');
        await bench(
          'export PDF (50,000 rows)',
          const Duration(seconds: 120),
          runs: 1,
          () async {
            bytes = await runExport(exporter, register, formats);
          },
        );
        // ignore: avoid_print
        print('BENCH PDF 50,000 size: ${bytes.length ~/ 1024} KB');
      },
      timeout: const Timeout(Duration(seconds: 170)),
    );
  });
}

Future<ReportData> _register(ReportEnv env, ScaleDb scale) {
  final l10n = env.l10n;
  return TransactionRegister(
    transactions: TransactionService(scale.db),
    profiles: ProfileService(scale.db),
    formatDate: env.formats.date,
    labels: RegisterLabels(
      title: l10n.pwRegister,
      user: l10n.pwUsername,
      period: l10n.pwPeriod,
      allDates: l10n.pwAllDates,
      columns: [
        l10n.pwDate,
        l10n.pwAccount,
        l10n.pwCategory,
        l10n.pwColumnPayee,
        l10n.pwAmount,
        l10n.pwTags,
        l10n.pwColumnNote,
      ],
      transfer: l10n.pwTransfer,
      adjustment: l10n.pwAdjustment,
      split: l10n.pwSplit,
    ),
  ).build(const ReportFilter());
}
