// Writes docs/DATA-DICTIONARY.md from the newest Drift schema dump, so the
// document cannot disagree with the database.
//
//   dart run tool/schema_doc.dart            writes the file
//   dart run tool/schema_doc.dart --check    fails if the file is out of date
import 'dart:convert';
import 'dart:io';

const _purpose = {
  'profile': 'The one local username. Display only, not an identity.',
  'app_setting':
      'Settings and app bookkeeping as key/value pairs. Secrets are never stored here.',
  'audit_log':
      'Append-only record of every change. UPDATE and DELETE are blocked by triggers.',
  'account': 'A place money is held. The balance is derived, never stored.',
  'category': 'Income or expense bucket, with one level of subcategories.',
  'txn':
      'A dated money movement on one account: income, expense, transfer leg or adjustment.',
  'txn_split':
      'One portion of a transaction assigned to a category. Portions add up to the total.',
  'tag': 'A free-form label. Names are unique regardless of case.',
  'txn_tag': 'Links transactions to tags.',
  'budget':
      'A spending limit for one category (or all expenses) over one explicit period.',
  'goal': 'A savings target. Achieved status is derived from its entries.',
  'goal_entry': 'A contribution to or withdrawal from a goal.',
  'recurring_schedule': 'A repeating income or expense rule.',
  'recurring_exception':
      'Bookkeeping and overrides for single occurrences of a schedule.',
};

String _escape(String s) => s.replaceAll('|', r'\|');

String _build(Map<String, Object?> dump) {
  final entities = (dump['entities'] as List).cast<Map<String, Object?>>();
  final byId = {for (final e in entities) e['id']: e};
  final tables = [
    for (final e in entities)
      if (e['type'] == 'table') e,
  ];
  final out = StringBuffer()
    ..writeln('# Penny Wise data dictionary')
    ..writeln()
    ..writeln(
      'Generated from `apps/mobile/drift_schemas` by '
      '`dart run tool/schema_doc.dart`. Do not edit by hand.',
    )
    ..writeln()
    ..writeln(
      'Amounts are integer centavos (PHP). Instants are UTC epoch '
      'milliseconds. Dates without a time are `yyyy-MM-dd` text. Booleans are '
      '0 or 1.',
    )
    ..writeln();
  for (final table in tables) {
    final data = table['data']! as Map<String, Object?>;
    final name = data['name']! as String;
    out
      ..writeln('## `$name`')
      ..writeln()
      ..writeln(_purpose[name] ?? '')
      ..writeln()
      ..writeln('| Column | Type | Null | Constraints |')
      ..writeln('|---|---|---|---|');
    for (final c in (data['columns']! as List).cast<Map<String, Object?>>()) {
      final constraints = [
        if (c['defaultConstraints'] != null) c['defaultConstraints'],
        if (c['customConstraints'] != null) c['customConstraints'],
        if (c['default_dart'] != null) 'default ${c['default_dart']}',
      ].join(', ');
      out.writeln(
        '| `${c['name']}` | ${c['moor_type']} | '
        '${c['nullable'] == true ? 'yes' : 'no'} | ${_escape(constraints)} |',
      );
    }
    final pk = data['explicit_pk'];
    if (pk is List && pk.isNotEmpty) {
      out
        ..writeln()
        ..writeln('Primary key: ${pk.map((c) => '`$c`').join(', ')}');
    }
    final indexes = [
      for (final e in entities)
        if (e['type'] == 'index' &&
            (e['data']! as Map<String, Object?>)['on'] == table['id'])
          e['data']! as Map<String, Object?>,
    ];
    if (indexes.isNotEmpty) {
      out
        ..writeln()
        ..writeln('Indexes:');
      for (final i in indexes) {
        final cols = [
          for (final c in (i['columns']! as List).cast<Map<String, Object?>>())
            '`${c['column']}`',
        ].join(', ');
        out.writeln(
          '- `${i['name']}` on $cols${i['unique'] == true ? ' (unique)' : ''}',
        );
      }
    }
    out.writeln();
  }
  assert(byId.isNotEmpty);
  return out.toString();
}

void main(List<String> args) {
  final dumps =
      Directory('drift_schemas')
          .listSync()
          .whereType<File>()
          .where((f) => RegExp(r'drift_schema_v\d+\.json$').hasMatch(f.path))
          .toList()
        ..sort((a, b) {
          int v(File f) => int.parse(
            RegExp(r'_v(\d+)\.json$').firstMatch(f.path)!.group(1)!,
          );
          return v(a).compareTo(v(b));
        });
  final dump =
      jsonDecode(dumps.last.readAsStringSync()) as Map<String, Object?>;
  final text = _build(dump).replaceAll('\r\n', '\n');
  final target = File('../../docs/DATA-DICTIONARY.md');
  if (args.contains('--check')) {
    final current = target.existsSync()
        ? target.readAsStringSync().replaceAll('\r\n', '\n')
        : '';
    if (current != text) {
      stderr.writeln(
        'docs/DATA-DICTIONARY.md is out of date. Run: '
        'dart run tool/schema_doc.dart',
      );
      exit(1);
    }
    return;
  }
  target.writeAsStringSync(text);
}
