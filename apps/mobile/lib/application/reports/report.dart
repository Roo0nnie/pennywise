import 'dart:async';

import '../../domain/formats.dart';
import '../transaction_query.dart';

/// A money cell, so each exporter can write it its own way.
class Amount {
  const Amount(this.centavos);

  final int centavos;
}

/// Period, account and category chosen for a report.
class ReportFilter {
  const ReportFilter({this.from, this.to, this.accountId, this.categoryId});

  final DateTime? from;
  final DateTime? to;
  final int? accountId;
  final int? categoryId;

  /// Fixed English keys, so the JSON does not change with the language.
  Map<String, Object?> toJson() => {
    'from': from == null ? null : _day(from!),
    'to': to == null ? null : _day(to!),
    'account_id': accountId,
    'category_id': categoryId,
  };

  static String _day(DateTime d) =>
      '${'${d.year}'.padLeft(4, '0')}-${'${d.month}'.padLeft(2, '0')}-'
      '${'${d.day}'.padLeft(2, '0')}';

  TransactionQuery get query => TransactionQuery(
    from: from,
    to: to,
    accountId: accountId,
    categoryId: categoryId,
  );
}

/// A finished report. Cells are String, DateTime, [Amount] or null.
class ReportData {
  const ReportData({
    required this.title,
    required this.username,
    required this.columns,
    required this.rows,
    this.header = const [],
    this.period = '',
    this.keys = const [],
    this.filters = const {},
    this.generatedAt,
    this.slug = 'report',
  });

  final String title;
  final String username;

  /// Label and value pairs printed above the table.
  final List<(String, String)> header;
  final List<String> columns;
  final List<List<Object?>> rows;

  /// The period in words, printed on every PDF page.
  final String period;

  /// Fixed field names for JSON, one per column. Empty means they are made
  /// from [columns].
  final List<String> keys;

  /// The filters the report was built with, for the JSON `meta`.
  final Map<String, Object?> filters;
  final DateTime? generatedAt;

  /// File name stem, such as `transaction-register`.
  final String slug;

  /// The same report, marked as generated at [at].
  ReportData stamped(DateTime at) => ReportData(
    title: title,
    username: username,
    columns: columns,
    rows: rows,
    header: header,
    period: period,
    keys: keys,
    filters: filters,
    generatedAt: at,
    slug: slug,
  );
}

abstract interface class ReportDefinition {
  Future<ReportData> build(ReportFilter filter);
}

abstract interface class Exporter {
  String get extension;
  String get mimeType;

  /// May be slow for a big report: run it with `runExport`.
  FutureOr<List<int>> export(ReportData data, AppFormats formats);
}
