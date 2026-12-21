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

  /// Rows per table block. The pdf package slows down sharply when one table
  /// spans thousands of rows (2,000 rows took 16 s, 5,000 took 2 minutes), so
  /// the body is cut into small tables that flow across pages. The column
  /// widths are fixed and the column header is drawn in the page header, so the
  /// blocks look like one table with its header repeated on every page.
  static const rowsPerBlock = 60;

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
    final cells = [
      for (final row in data.rows) [for (final c in row) text(c)],
    ];
    final amountColumns = {
      for (final row in data.rows.take(50))
        for (final (c, cell) in row.indexed)
          if (cell is Amount) c,
    };
    // The same widths for the header and every block, from the longest text
    // among the first rows, so the blocks line up.
    final widths = {
      for (var c = 0; c < data.columns.length; c++)
        c: pw.FlexColumnWidth(
          [
            data.columns[c].length,
            for (final row in cells.take(200))
              if (c < row.length) row[c].length,
          ].reduce((a, b) => a > b ? a : b).clamp(4, 28).toDouble(),
        ),
    };
    final alignments = {
      for (final c in amountColumns) c: pw.Alignment.centerRight,
    };
    const padding = pw.EdgeInsets.symmetric(horizontal: 3, vertical: 2);
    final headerStyle = pw.TextStyle(font: strong, fontSize: 9);
    doc.addPage(
      pw.MultiPage(
        pageFormat: wide ? PdfPageFormat.a4.landscape : PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        maxPages: 100000,
        header: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Container(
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
            // The column header, on every page.
            pw.TableHelper.fromTextArray(
              headers: data.columns,
              data: const [],
              headerStyle: headerStyle,
              headerDecoration: const pw.BoxDecoration(
                color: PdfColors.grey300,
              ),
              columnWidths: widths,
              cellPadding: padding,
            ),
          ],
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
          for (var i = 0; i < cells.length; i += rowsPerBlock)
            pw.TableHelper.fromTextArray(
              headers: null,
              data: cells.sublist(
                i,
                i + rowsPerBlock > cells.length
                    ? cells.length
                    : i + rowsPerBlock,
              ),
              headerCount: 0,
              cellStyle: const pw.TextStyle(fontSize: 8),
              cellAlignments: alignments,
              columnWidths: widths,
              cellPadding: padding,
            ),
        ],
      ),
    );
    return doc.save();
  }
}
