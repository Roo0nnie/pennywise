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
  });

  final String title;
  final String username;

  /// Label and value pairs printed above the table.
  final List<(String, String)> header;
  final List<String> columns;
  final List<List<Object?>> rows;
}

abstract interface class ReportDefinition {
  Future<ReportData> build(ReportFilter filter);
}

abstract interface class Exporter {
  String get extension;
  String get mimeType;
  List<int> export(ReportData data, AppFormats formats);
}
