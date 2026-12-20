import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../domain/formats.dart';
import 'report.dart';

/// A printable PDF. Every page carries the username, title and period at the
/// top and `Page n of m` at the bottom, and the table header repeats on each
/// page. The fonts are bundled (Roboto has the ₱ sign) and passed as bytes so
/// the exporter can run in another isolate.
class PdfExporter implements Exporter {
  const PdfExporter({
    required this.regular,
    required this.bold,
    this.userLabel = 'User',
    this.pageText = 'Page {page} of {pages}',
  });

  final Uint8List regular;
  final Uint8List bold;
  final String userLabel;

  /// With `{page}` and `{pages}`.
  final String pageText;

  @override
  String get extension => 'pdf';

  @override
  String get mimeType => 'application/pdf';

  @override
  Future<List<int>> export(ReportData data, AppFormats formats) async {
    final base = pw.Font.ttf(ByteData.sublistView(regular));
    final strong = pw.Font.ttf(ByteData.sublistView(bold));
    final doc = pw.Document(
      title: data.title,
      author: data.username,
      theme: pw.ThemeData.withFont(base: base, bold: strong),
    );
    String text(Object? cell) => switch (cell) {
      null => '',
      Amount(:final centavos) => formats.money(centavos),
      DateTime d => formats.date(d),
      _ => '$cell',
    };

    final wide = data.columns.length > 5;
    final amountColumns = {
      for (final row in data.rows.take(50))
        for (final (c, cell) in row.indexed)
          if (cell is Amount) c,
    };
    doc.addPage(
      pw.MultiPage(
        pageFormat: wide ? PdfPageFormat.a4.landscape : PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        maxPages: 100000,
        header: (context) => pw.Container(
          padding: const pw.EdgeInsets.only(bottom: 8),
          margin: const pw.EdgeInsets.only(bottom: 8),
          decoration: const pw.BoxDecoration(
            border: pw.Border(bottom: pw.BorderSide(width: 0.5)),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                data.title,
                style: pw.TextStyle(font: strong, fontSize: 16),
              ),
              pw.Text(
                '$userLabel: ${data.username}'
                '${data.period.isEmpty ? '' : '   ·   ${data.period}'}',
                style: const pw.TextStyle(fontSize: 10),
              ),
            ],
          ),
        ),
        footer: (context) => pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Text(
            pageText
                .replaceAll('{page}', '${context.pageNumber}')
                .replaceAll('{pages}', '${context.pagesCount}'),
            style: const pw.TextStyle(fontSize: 9),
          ),
        ),
        build: (context) => [
          for (final line in [for (final (l, v) in data.header) '$l: $v'])
            pw.Text(line, style: const pw.TextStyle(fontSize: 10)),
          pw.SizedBox(height: 8),
          pw.TableHelper.fromTextArray(
            headers: data.columns,
            data: [
              for (final row in data.rows) [for (final c in row) text(c)],
            ],
            headerCount: 1,
            headerStyle: pw.TextStyle(font: strong, fontSize: 9),
            cellStyle: const pw.TextStyle(fontSize: 8),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
            cellAlignments: {
              for (final c in amountColumns) c: pw.Alignment.centerRight,
            },
            cellPadding: const pw.EdgeInsets.symmetric(
              horizontal: 3,
              vertical: 2,
            ),
          ),
        ],
      ),
    );
    return doc.save();
  }
}
