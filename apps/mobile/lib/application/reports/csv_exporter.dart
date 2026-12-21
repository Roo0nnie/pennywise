import 'dart:convert';

import '../../domain/formats.dart';
import 'report.dart';

/// RFC 4180 CSV: a header block, an empty line, then the table. Starts with a
/// byte order mark so spreadsheets read the text as UTF-8.
class CsvExporter implements Exporter {
  const CsvExporter({this.userLabel = 'User'});

  final String userLabel;

  @override
  String get extension => 'csv';

  @override
  String get mimeType => 'text/csv';

  @override
  List<int> export(ReportData data, AppFormats formats) {
    String cell(Object? value) {
      var text = switch (value) {
        null => '',
        Amount(:final centavos) => formats.number(centavos),
        DateTime date => formats.date(date),
        _ => '$value',
      };
      // Text that a spreadsheet would run as a formula is kept as text.
      if (value is String && text.startsWith(RegExp(r'[=+\-@\t\r]'))) {
        text = "'$text";
      }
      return text.contains(RegExp('[",\r\n]'))
          ? '"${text.replaceAll('"', '""')}"'
          : text;
    }

    String line(Iterable<Object?> cells) => cells.map(cell).join(',');

    final lines = [
      line([data.title]),
      line([userLabel, data.username]),
      for (final (label, value) in data.header) line([label, value]),
      '',
      line(data.columns),
      for (final row in data.rows) line(row),
    ];
    return utf8.encode('\uFEFF${lines.join('\r\n')}\r\n');
  }
}
