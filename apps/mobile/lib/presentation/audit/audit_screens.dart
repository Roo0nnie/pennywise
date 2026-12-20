import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/audit_providers.dart';
import '../../application/reports/report_catalog.dart';
import '../../data/database.dart';
import '../../domain/formats.dart';
import '../../l10n/l10n.dart';
import '../formats_scope.dart';
import '../screens/reports_screen.dart';
import '../theme.dart';
import '../widgets.dart';

String _when(AppFormats formats, int ts) {
  final at = DateTime.fromMillisecondsSinceEpoch(ts);
  final time =
      '${'${at.hour}'.padLeft(2, '0')}:${'${at.minute}'.padLeft(2, '0')}';
  return '${formats.date(at)} $time';
}

/// ST-5: the audit log, newest first. Read only: nothing here edits or
/// deletes an entry, and the database triggers refuse it anyway.
class AuditScreen extends ConsumerStatefulWidget {
  const AuditScreen({super.key});

  @override
  ConsumerState<AuditScreen> createState() => _AuditState();
}

class _AuditState extends ConsumerState<AuditScreen> {
  final _rows = <AuditRow>[];
  List<String> _types = const [];
  String? _type;
  DateTime? _from;
  DateTime? _to;
  int? _next;
  bool _loaded = false;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _reload();
    ref.read(auditServiceProvider).entityTypes().then((types) {
      if (mounted) setState(() => _types = types);
    });
  }

  Future<void> _reload() async {
    _rows.clear();
    _next = null;
    _loaded = false;
    await _more(first: true);
  }

  Future<void> _more({bool first = false}) async {
    if (_loading) return;
    setState(() => _loading = true);
    final page = await ref
        .read(auditServiceProvider)
        .page(
          before: first ? null : _next,
          entityType: _type,
          from: _from,
          to: _to,
        );
    if (!mounted) return;
    setState(() {
      _rows.addAll(page.rows);
      _next = page.next;
      _loaded = true;
      _loading = false;
    });
  }

  Future<void> _pick(bool from) async {
    final now = DateTime.now();
    final day = await showDatePicker(
      context: context,
      initialDate: (from ? _from : _to) ?? now,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 1, 12, 31),
    );
    if (day == null) return;
    setState(() => from ? _from = day : _to = day);
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final formats = context.formats;
    final filtered = _type != null || _from != null || _to != null;
    return PwScreen(
      child: PwList(
        children: [
          PwHeader(l10n.pwInsAudit),
          Text(
            l10n.pwInsAuditReadOnly,
            style: TextStyle(color: context.pw.muted),
          ),
          DropdownButtonFormField<String?>(
            key: ValueKey(('type', _type, _types.length)),
            initialValue: _type,
            isExpanded: true,
            decoration: InputDecoration(labelText: l10n.pwInsAuditEntity),
            items: [
              DropdownMenuItem(value: null, child: Text(l10n.pwInsAuditAll)),
              for (final type in _types)
                DropdownMenuItem(value: type, child: Text(type)),
            ],
            onChanged: (v) {
              setState(() => _type = v);
              _reload();
            },
          ),
          Row(
            spacing: 8,
            children: [
              Expanded(
                child: PwSurface(
                  onTap: () => _pick(true),
                  child: Text(
                    _from == null
                        ? l10n.pwInsAuditFrom
                        : '${l10n.pwInsAuditFrom}: ${formats.date(_from!)}',
                  ),
                ),
              ),
              Expanded(
                child: PwSurface(
                  onTap: () => _pick(false),
                  child: Text(
                    _to == null
                        ? l10n.pwInsAuditTo
                        : '${l10n.pwInsAuditTo}: ${formats.date(_to!)}',
                  ),
                ),
              ),
            ],
          ),
          if (filtered)
            PwSurface(
              onTap: () {
                setState(() {
                  _type = null;
                  _from = null;
                  _to = null;
                });
                _reload();
              },
              child: Text(l10n.pwInsAuditClear),
            ),
          if (_loaded && _rows.isEmpty)
            PwPanel(child: Text(l10n.pwInsAuditEmpty)),
          if (_rows.isNotEmpty)
            PwPanel(
              child: Column(
                children: [
                  for (final row in _rows)
                    PwSurface(
                      key: ValueKey(('audit', row.id)),
                      onTap: () => pwPush(context, AuditDetailScreen(row)),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 8,
                      ),
                      child: SizedBox(
                        width: double.infinity,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n.pwInsAuditRow(row.action, row.entityType),
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              _when(formats, row.ts),
                              style: TextStyle(
                                fontSize: 12,
                                color: context.pw.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          if (_next != null)
            PwSurface(
              onTap: _loading ? null : _more,
              child: Text(l10n.pwInsAuditMore),
            ),
          PwSurface(
            onTap: () =>
                pwPush(context, const ReportsScreen(initial: ReportKind.audit)),
            child: Text(l10n.pwInsExportReports),
          ),
        ],
      ),
    );
  }
}

/// The old and new values of one entry, as labelled lines.
class AuditDetailScreen extends StatelessWidget {
  const AuditDetailScreen(this.row, {super.key});

  final AuditRow row;

  /// `key: value` lines of a JSON object. Amounts in centavos read as pesos.
  static List<(String, String)> lines(String? json, AppFormats formats) {
    if (json == null) return const [];
    final Object? data;
    try {
      data = jsonDecode(json);
    } on FormatException {
      return [('', json)];
    }
    if (data is! Map) return [('', '$data')];
    return [
      for (final MapEntry(:key, :value) in data.entries)
        (
          '$key',
          value is int && '$key'.toLowerCase().contains('centavos')
              ? formats.money(value)
              : value == null
              ? ''
              : '$value',
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final formats = context.formats;
    Widget values(String title, String? json) {
      final rows = lines(json, formats);
      return PwPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 6,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            if (rows.isEmpty)
              Text(
                l10n.pwInsAuditNone,
                style: TextStyle(color: context.pw.muted),
              )
            else
              for (final (key, value) in rows)
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: key.isEmpty ? '' : '$key: ',
                        style: TextStyle(color: context.pw.dim),
                      ),
                      TextSpan(text: value),
                    ],
                  ),
                ),
          ],
        ),
      );
    }

    return PwScreen(
      child: PwList(
        children: [
          PwHeader(l10n.pwInsAuditRow(row.action, row.entityType)),
          Text(
            _when(formats, row.ts),
            style: TextStyle(color: context.pw.muted),
          ),
          values(l10n.pwInsAuditBefore, row.oldJson),
          values(l10n.pwInsAuditAfter, row.newJson),
        ],
      ),
    );
  }
}
