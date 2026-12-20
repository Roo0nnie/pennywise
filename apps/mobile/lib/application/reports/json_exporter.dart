import 'dart:convert';
import 'dart:typed_data';

import '../../domain/formats.dart';
import 'report.dart';

/// `{"meta": {...}, "data": [ {...}, ... ]}`. Rows are encoded one at a time
/// into the byte buffer, so a 50,000 row report never builds one big tree.
/// Amounts are `{"centavos": 1250, "formatted": "₱12.50"}`.
class JsonExporter implements Exporter {
  const JsonExporter({this.app = 'Penny Wise'});

  final String app;

  @override
  String get extension => 'json';

  @override
  String get mimeType => 'application/json';

  /// Field names of the columns: [ReportData.keys], else made from the titles.
  static List<String> keysOf(ReportData data) {
    if (data.keys.length == data.columns.length) return data.keys;
    String slug(String title, int i) {
      final key = title
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
          .replaceAll(RegExp(r'^_+|_+$'), '');
      return key.isEmpty ? 'column_${i + 1}' : key;
    }

    return [for (final (i, c) in data.columns.indexed) slug(c, i)];
  }

  @override
  List<int> export(ReportData data, AppFormats formats) {
    Object? value(Object? cell) => switch (cell) {
      null => null,
      Amount(:final centavos) => {
        'centavos': centavos,
        'formatted': formats.money(centavos),
      },
      DateTime date => date.toIso8601String(),
      _ => cell,
    };

    final meta = {
      'app': app,
      'report': data.title,
      'username': data.username,
      'generated_at': data.generatedAt?.toUtc().toIso8601String(),
      'period': data.period,
      'filters': {for (final e in data.filters.entries) e.key: value(e.value)},
      'summary': {for (final (label, text) in data.header) label: text},
    };
    final keys = keysOf(data);
    final out = BytesBuilder(copy: false);
    out.add(utf8.encode('{"meta":${jsonEncode(meta)},"data":['));
    for (final (i, row) in data.rows.indexed) {
      final object = {
        for (final (c, key) in keys.indexed) key: value(row[c]),
      };
      out.add(utf8.encode('${i == 0 ? '' : ','}${jsonEncode(object)}'));
    }
    out.add(utf8.encode(']}'));
    return out.takeBytes();
  }
}
