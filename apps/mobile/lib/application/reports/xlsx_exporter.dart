import 'package:excel/excel.dart';

import '../../domain/formats.dart';
import 'report.dart';

/// One sheet: title, username and header lines, a blank line, then the typed
/// table. Dates are dates and amounts are numbers in pesos with two decimals.
class XlsxExporter implements Exporter {
  const XlsxExporter({this.userLabel = 'User'});

  final String userLabel;

  @override
  String get extension => 'xlsx';

  @override
  String get mimeType =>
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

  @override
  List<int> export(ReportData data, AppFormats formats) {
    final book = Excel.createExcel();
    final name = _sheetName(data.title);
    book.rename(book.getDefaultSheet()!, name);
    final sheet = book[name];

    var row = 0;
    void put(List<CellValue?> cells, {bool bold = false}) {
      for (final (c, cell) in cells.indexed) {
        if (cell == null) continue;
        final target = sheet.cell(
          CellIndex.indexByColumnRow(columnIndex: c, rowIndex: row),
        );
        target.value = cell;
        if (cell is DoubleCellValue) {
          target.cellStyle = CellStyle(numberFormat: NumFormat.standard_4);
        } else if (cell is DateCellValue) {
          target.cellStyle = CellStyle(numberFormat: NumFormat.standard_14);
        } else if (bold) {
          target.cellStyle = CellStyle(bold: true);
        }
      }
      row++;
    }

    put([TextCellValue(data.title)], bold: true);
    put([TextCellValue(userLabel), TextCellValue(data.username)]);
    for (final (label, value) in data.header) {
      put([TextCellValue(label), TextCellValue(value)]);
    }
    row++;
    put([for (final c in data.columns) TextCellValue(c)], bold: true);
    for (final cells in data.rows) {
      put([for (final cell in cells) _cell(cell)]);
    }
    return book.encode() ?? const [];
  }

  static CellValue? _cell(Object? cell) => switch (cell) {
    null => null,
    Amount(:final centavos) => DoubleCellValue(centavos / 100),
    DateTime d => DateCellValue.fromDateTime(d),
    String s when s.isEmpty => null,
    _ => TextCellValue(_safe('$cell')),
  };

  /// Text that a spreadsheet would run as a formula stays text.
  static String _safe(String text) =>
      text.startsWith(RegExp(r'[=+\-@\t\r]')) ? "'$text" : text;

  /// Sheet names allow 31 characters and not `[]:*?/\`.
  static String _sheetName(String title) {
    final clean = title.replaceAll(RegExp(r'[\[\]:*?/\\]'), ' ').trim();
    if (clean.isEmpty) return 'Report';
    return clean.length > 31 ? clean.substring(0, 31) : clean;
  }
}
