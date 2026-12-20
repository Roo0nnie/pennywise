import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/application/reports/export_runner.dart';
import 'package:mobile/application/reports/json_exporter.dart';
import 'package:mobile/application/reports/pdf_exporter.dart';
import 'package:mobile/application/reports/report.dart';
import 'package:mobile/application/reports/xlsx_exporter.dart';
import 'package:mobile/domain/formats.dart';
import 'package:pdf/src/pdf/font/ttf_parser.dart';

const formats = AppFormats(dateStyle: DateStyle.iso);

ReportData sample({int rows = 2}) => ReportData(
  title: 'Sample',
  username: 'Alex',
  period: 'Jan 2026',
  slug: 'sample',
  generatedAt: DateTime.utc(2026, 2, 3, 4),
  filters: const {'account': 'Wallet'},
  header: const [('Total', '₱12.50')],
  keys: const ['date', 'payee', 'amount'],
  columns: const ['Date', 'Payee', 'Amount'],
  rows: [
    for (var i = 0; i < rows; i++)
      [
        DateTime(2026, 1, 1 + i % 28),
        i == 0 ? '=1+1' : 'Shop $i',
        Amount(1250),
      ],
  ],
);

Uint8List font(String name) => File('assets/fonts/$name').readAsBytesSync();

PdfExporter pdf() => PdfExporter(
  regular: font('Roboto-Regular.ttf'),
  bold: font('Roboto-Bold.ttf'),
);

void main() {
  group('JSON', () {
    test('meta, data, amounts in centavos and formatted', () {
      final json =
          jsonDecode(
                utf8.decode(const JsonExporter().export(sample(), formats)),
              )
              as Map<String, Object?>;
      final meta = json['meta'] as Map<String, Object?>;
      expect(meta['app'], 'Penny Wise');
      expect(meta['report'], 'Sample');
      expect(meta['username'], 'Alex');
      expect(meta['generated_at'], '2026-02-03T04:00:00.000Z');
      expect(meta['filters'], {'account': 'Wallet'});
      final data = json['data'] as List;
      expect(data, hasLength(2));
      expect((data[0] as Map)['amount'], {
        'centavos': 1250,
        'formatted': '₱12.50',
      });
    });

    test('empty report is valid JSON with no rows', () {
      final json = jsonDecode(
        utf8.decode(const JsonExporter().export(sample(rows: 0), formats)),
      );
      expect(json['data'], isEmpty);
    });

    test('50,000 rows', () {
      final bytes = const JsonExporter().export(sample(rows: 50000), formats);
      final json = jsonDecode(utf8.decode(bytes)) as Map;
      expect(json['data'], hasLength(50000));
    });
  });

  group('Excel', () {
    test('typed cells, header and guarded text', () {
      final bytes = const XlsxExporter(
        userLabel: 'User',
      ).export(sample(), formats);
      final sheet = Excel.decodeBytes(bytes).tables.values.first;
      expect(sheet.rows[0][0]?.value.toString(), 'Sample');
      expect(sheet.rows[1][1]?.value.toString(), 'Alex');
      // Blank line, then headers.
      final head = sheet.rows.indexWhere(
        (r) => r.first?.value.toString() == 'Date',
      );
      expect(head, greaterThan(2));
      final first = sheet.rows[head + 1];
      expect(first[0]?.value, isA<DateCellValue>());
      expect(first[1]?.value.toString(), "'=1+1");
      expect(first[2]?.value, isA<DoubleCellValue>());
      expect((first[2]!.value as DoubleCellValue).value, 12.5);
    });

    test('empty report has headers and no rows', () {
      final sheet = Excel.decodeBytes(
        const XlsxExporter().export(sample(rows: 0), formats),
      ).tables.values.first;
      expect(sheet.rows.last.first?.value.toString(), 'Date');
    });
  });

  group('PDF', () {
    test('valid file; Roboto has the peso sign', () async {
      final bytes = await pdf().export(sample(), formats);
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
      final parser = TtfParser(
        ByteData.sublistView(font('Roboto-Regular.ttf')),
      );
      expect(parser.charToGlyphIndexMap.containsKey(0x20B1), isTrue);
      final bold = TtfParser(ByteData.sublistView(font('Roboto-Bold.ttf')));
      expect(bold.charToGlyphIndexMap.containsKey(0x20B1), isTrue);
    });

    test('long report paginates', () async {
      final short = await pdf().export(sample(rows: 5), formats);
      final long = await pdf().export(sample(rows: 300), formats);
      int pages(List<int> b) =>
          int.parse(RegExp(r'/Count (\d+)').firstMatch(latin1.decode(b))![1]!);
      expect(pages(short), 1);
      expect(pages(long), greaterThan(3));
    });

    test('empty report still renders', () async {
      final bytes = await pdf().export(sample(rows: 0), formats);
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    });
  });

  test('runExport builds every format in another isolate', () async {
    for (final exporter in <Exporter>[
      const JsonExporter(),
      const XlsxExporter(),
      pdf(),
    ]) {
      final bytes = await runExport(exporter, sample(rows: 40), formats);
      expect(bytes, isNotEmpty, reason: exporter.extension);
    }
  });
}
