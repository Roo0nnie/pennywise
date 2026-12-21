import '../profile_service.dart';
import '../transaction_service.dart';
import 'report.dart';

/// Text the screen supplies, already localized.
class RegisterLabels {
  const RegisterLabels({
    required this.title,
    required this.user,
    required this.period,
    required this.allDates,
    required this.columns,
    required this.transfer,
    required this.adjustment,
    required this.split,
  });

  final String title;
  final String user;
  final String period;
  final String allDates;

  /// Date, account, category, payee, amount, tags, notes.
  final List<String> columns;
  final String transfer;
  final String adjustment;
  final String split;
}

/// Chronological list of every transaction matching the filter.
class TransactionRegister implements ReportDefinition {
  TransactionRegister({
    required this.transactions,
    required this.profiles,
    required this.labels,
    required this.formatDate,
  });

  final TransactionService transactions;
  final ProfileService profiles;
  final RegisterLabels labels;
  final String Function(DateTime) formatDate;

  @override
  Future<ReportData> build(ReportFilter filter) async {
    final found = await transactions.find(filter.query);
    final from = filter.from, to = filter.to;
    return ReportData(
      title: labels.title,
      username: await profiles.username(),
      slug: 'transaction-register',
      filters: filter.toJson(),
      period: from == null && to == null
          ? labels.allDates
          : '${from == null ? '…' : formatDate(from)} – '
                '${to == null ? '…' : formatDate(to)}',
      keys: const [
        'date',
        'account',
        'category',
        'payee',
        'amount',
        'tags',
        'notes',
      ],
      header: [
        (
          labels.period,
          from == null && to == null
              ? labels.allDates
              : '${from == null ? '…' : formatDate(from)} – '
                    '${to == null ? '…' : formatDate(to)}',
        ),
      ],
      columns: labels.columns,
      rows: [
        for (final t in found.reversed)
          [
            t.occurredAt,
            t.accountName,
            switch (t.type) {
              TxnType.transfer => labels.transfer,
              TxnType.adjustment => labels.adjustment,
              _ => t.isSplit ? labels.split : t.categoryName,
            },
            t.payee,
            Amount(t.isInflow ? t.amountCentavos : -t.amountCentavos),
            t.tags.join(', '),
            t.note,
          ],
      ],
    );
  }
}
