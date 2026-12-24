import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/providers.dart';
import '../../application/reports/csv_exporter.dart';
import '../../application/reports/export_runner.dart';
import '../../application/reports/json_exporter.dart';
import '../../application/reports/pdf_exporter.dart';
import '../../application/reports/report.dart';
import '../../application/reports/report_catalog.dart';
import '../../application/reports/report_support.dart';
import '../../application/reports/xlsx_exporter.dart';
import '../../l10n/l10n.dart';
import '../formats_scope.dart';
import '../report_fonts.dart';
import '../theme.dart';
import '../widgets.dart';
import '../toast.dart';

enum _Format { csv, json, excel, pdf }

/// Every report, with its filters, a preview and the four export formats.
class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key, this.initial = ReportKind.register});

  /// The report shown first.
  final ReportKind initial;

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsState();
}

class _ReportsState extends ConsumerState<ReportsScreen> {
  late ReportKind _kind = widget.initial;
  DateTime? _from;
  DateTime? _to;
  int? _account;
  int? _category;
  Future<ReportData>? _report;
  bool _busy = false;

  Future<ReportData> _build() {
    final env = ReportEnv(
      db: ref.read(databaseProvider),
      l10n: context.l10n,
      formats: context.formats,
    );
    return _kind
        .definition(env, ref.read(transactionServiceProvider))
        .build(
          _kind.filter(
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

  Future<Exporter> _exporter(_Format format) async {
    final l10n = context.l10n;
    switch (format) {
      case _Format.csv:
        return CsvExporter(userLabel: l10n.pwUsername);
      case _Format.json:
        return const JsonExporter();
      case _Format.excel:
        return XlsxExporter(userLabel: l10n.pwUsername);
      case _Format.pdf:
        final fonts = await ref.read(pdfFontsProvider.future);
        return PdfExporter(
          regular: fonts.regular,
          bold: fonts.bold,
          userLabel: l10n.pwUsername,
          pageText: l10n.pwRptPageOf('{page}', '{pages}'),
        );
    }
  }

  /// Only ever called from a tap. The file is built in another isolate,
  /// except CSV, which is plain text.
  Future<void> _export(_Format format, {required bool share}) async {
    if (_busy) return;
    final l10n = context.l10n;
    final formats = context.formats;
    final messenger = ScaffoldMessenger.of(context);
    final files = ref.read(fileExporterProvider);
    final now = ref.read(databaseProvider).now();
    setState(() => _busy = true);
    try {
      final exporter = await _exporter(format);
      final data = (await _build()).stamped(now);
      final name =
          '${data.slug}-${now.year}'
          '${'${now.month}'.padLeft(2, '0')}'
          '${'${now.day}'.padLeft(2, '0')}.${exporter.extension}';
      final bytes = format == _Format.csv
          ? await exporter.export(data, formats)
          : await runExport(exporter, data, formats);
      if (share) {
        await files.share(name, bytes, exporter.mimeType);
      } else if (await files.save(name, bytes, exporter.mimeType)) {
        messenger.showSnackBar(pwToast(l10n.pwExported, tone: PwTone.success));
      }
    } catch (_) {
      messenger.showSnackBar(pwToast(l10n.pwExportFailed, tone: PwTone.error));
    } finally {
      if (mounted) setState(() => _busy = false);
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
      key: ValueKey('$label-${_kind.name}'),
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [
        DropdownMenuItem(value: null, child: Text(l10n.pwAny)),
        for (final (id, name) in options)
          DropdownMenuItem(value: id, child: Text(name)),
      ],
      onChanged: onChanged,
    );

    Widget export(_Format format, String label, [String? shareText]) {
      final shareLabel = shareText ?? '${l10n.pwRptShareFile} $label';
      return Row(
        children: [
          Expanded(
            child: PwButton(
              label: label,
              icon: Icons.save_alt_rounded,
              onPressed: _busy ? null : () => _export(format, share: false),
            ),
          ),
          const SizedBox(width: 8),
          Tooltip(
            message: l10n.pwRptShareFile,
            child: PwSurface(
              onTap: _busy ? null : () => _export(format, share: true),
              label: shareLabel,
              minHeight: 60,
              child: const Icon(Icons.ios_share_rounded),
            ),
          ),
        ],
      );
    }

    return PwScreen(
      child: PwList(
        children: [
          PwHeader(l10n.pwReports),
          DropdownButtonFormField<ReportKind>(
            key: const ValueKey('report-kind'),
            isExpanded: true,
            initialValue: _kind,
            decoration: InputDecoration(labelText: l10n.pwRptChoose),
            items: [
              for (final kind in ReportKind.values)
                DropdownMenuItem(value: kind, child: Text(kind.title(l10n))),
            ],
            onChanged: (kind) {
              if (kind == null || kind == _kind) return;
              _refresh(() {
                _kind = kind;
                _from = _to = _account = _category = null;
              });
            },
          ),
          if (_kind.dates)
            OutlinedButton.icon(
              onPressed: _pickRange,
              icon: const Icon(Icons.date_range_rounded),
              label: Text(
                _from == null
                    ? l10n.pwAllDates
                    : '${formats.date(_from!)} – ${formats.date(_to!)}',
              ),
            ),
          if (_kind.account)
            dropdown(
              l10n.pwAccount,
              accounts.map((a) => (a.id, a.name)),
              (v) => _refresh(() => _account = v),
            ),
          if (_kind.category)
            dropdown(
              l10n.pwCategory,
              categories.map((c) => (c.id, c.name)),
              (v) => _refresh(() => _category = v),
            ),
          PwPanel(child: Text(l10n.pwExportReadOnly)),
          if (_kind == ReportKind.audit)
            PwPanel(child: Text(l10n.pwRptAuditReadOnly)),
          if (_busy) Text(l10n.pwRptPreparing),
          export(_Format.csv, l10n.pwExportCsv, l10n.pwShareCsv),
          export(_Format.json, l10n.pwRptExportJson),
          export(_Format.excel, l10n.pwRptExportExcel),
          export(_Format.pdf, l10n.pwRptExportPdf),
          FutureBuilder(
            future: _report,
            builder: (context, snapshot) {
              final data = snapshot.data;
              if (data == null) return const SizedBox();
              return PwPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      data.title,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    for (final (label, value) in data.header)
                      Text(
                        '$label: $value',
                        style: TextStyle(fontSize: 12, color: context.pw.dim),
                      ),
                    const SizedBox(height: 8),
                    if (data.rows.isEmpty)
                      Text(_kind.empty(l10n))
                    else ...[
                      Text(l10n.pwRowCount(data.rows.length)),
                      // The screen previews; the export holds every row.
                      for (final row in data.rows.take(100))
                        _ReportRow(data.columns, row),
                    ],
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
