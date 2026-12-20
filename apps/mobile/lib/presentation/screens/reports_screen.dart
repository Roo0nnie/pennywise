import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/providers.dart';
import '../../application/reports/csv_exporter.dart';
import '../../application/reports/report.dart';
import '../../application/reports/transaction_register.dart';
import '../../l10n/l10n.dart';
import '../formats_scope.dart';
import '../theme.dart';
import '../widgets.dart';

/// Transaction Register with its filters and CSV export.
class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsState();
}

class _ReportsState extends ConsumerState<ReportsScreen> {
  DateTime? _from;
  DateTime? _to;
  int? _account;
  int? _category;
  Future<ReportData>? _report;

  Future<ReportData> _build() {
    final l10n = context.l10n;
    final formats = context.formats;
    return TransactionRegister(
      transactions: ref.read(transactionServiceProvider),
      profiles: ref.read(profileServiceProvider),
      formatDate: formats.date,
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
    ).build(
      ReportFilter(
        from: _from,
        to: _to,
        accountId: _account,
        categoryId: _category,
      ),
    );
  }

  void _refresh([VoidCallback? change]) => setState(() {
    change?.call();
    _report = _build();
  });

  Future<void> _export({required bool share}) async {
    final l10n = context.l10n;
    final formats = context.formats;
    final messenger = ScaffoldMessenger.of(context);
    final files = ref.read(fileExporterProvider);
    final exporter = CsvExporter(userLabel: l10n.pwUsername);
    final now = ref.read(databaseProvider).now();
    final name =
        'transaction-register-${now.year}'
        '${'${now.month}'.padLeft(2, '0')}'
        '${'${now.day}'.padLeft(2, '0')}.${exporter.extension}';
    try {
      final bytes = exporter.export(await _build(), formats);
      if (share) {
        await files.share(name, bytes, exporter.mimeType);
      } else if (await files.save(name, bytes, exporter.mimeType)) {
        messenger.showSnackBar(SnackBar(content: Text(l10n.pwExported)));
      }
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.pwExportFailed)));
    }
  }

  Future<void> _pickRange() async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (range != null) {
      _refresh(() {
        _from = range.start;
        _to = range.end;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final formats = context.formats;
    final accounts = ref.watch(allAccountsProvider).value ?? const [];
    final categories = ref.watch(categoriesProvider).value ?? const [];
    _report ??= _build();

    Widget dropdown(
      String label,
      Iterable<(int, String)> options,
      ValueChanged<int?> onChanged,
    ) => DropdownButtonFormField<int?>(
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [
        DropdownMenuItem(value: null, child: Text(l10n.pwAny)),
        for (final (id, name) in options)
          DropdownMenuItem(value: id, child: Text(name)),
      ],
      onChanged: onChanged,
    );

    return PwScreen(
      child: PwList(
        children: [
          PwHeader(l10n.pwRegister),
          OutlinedButton.icon(
            onPressed: _pickRange,
            icon: const Icon(Icons.date_range_rounded),
            label: Text(
              _from == null
                  ? l10n.pwAllDates
                  : '${formats.date(_from!)} – ${formats.date(_to!)}',
            ),
          ),
          dropdown(
            l10n.pwAccount,
            accounts.map((a) => (a.id, a.name)),
            (v) => _refresh(() => _account = v),
          ),
          dropdown(
            l10n.pwCategory,
            categories.map((c) => (c.id, c.name)),
            (v) => _refresh(() => _category = v),
          ),
          PwPanel(child: Text(l10n.pwExportReadOnly)),
          PwButton(
            label: l10n.pwExportCsv,
            icon: Icons.save_alt_rounded,
            onPressed: () => _export(share: false),
          ),
          PwSurface(
            onTap: () => _export(share: true),
            child: Text(l10n.pwShareCsv),
          ),
          FutureBuilder(
            future: _report,
            builder: (context, snapshot) {
              final data = snapshot.data;
              if (data == null) return const SizedBox();
              if (data.rows.isEmpty) {
                return PwPanel(child: Text(l10n.pwNoMatches));
              }
              return PwPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l10n.pwRowCount(data.rows.length)),
                    // The screen previews; the export holds every row.
                    for (final row in data.rows.take(100))
                      _ReportRow(data.columns, row),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _ReportRow extends StatelessWidget {
  const _ReportRow(this.columns, this.cells);

  final List<String> columns;
  final List<Object?> cells;

  @override
  Widget build(BuildContext context) {
    final formats = context.formats;
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (index, cell) in cells.indexed)
              if (cell != null && cell != '')
                Text(
                  '${columns[index]}: ${switch (cell) {
                    Amount(:final centavos) => formats.money(centavos),
                    DateTime date => formats.date(date),
                    _ => '$cell',
                  }}',
                  style: TextStyle(fontSize: 12, color: context.pw.dim),
                ),
          ],
        ),
      ),
    );
  }
}
