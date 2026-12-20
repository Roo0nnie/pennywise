import '../../data/database.dart';
import '../../domain/formats.dart';
import '../../l10n/l10n.dart';
import '../profile_service.dart';
import 'report.dart';
import 'report_queries.dart';

/// What every report needs besides its own data.
class ReportEnv {
  ReportEnv({
    required this.db,
    required this.l10n,
    required this.formats,
  }) : queries = ReportQueries(db),
       profiles = ProfileService(db);

  final AppDatabase db;
  final AppLocalizations l10n;
  final AppFormats formats;
  final ReportQueries queries;
  final ProfileService profiles;

  DateTime get now => db.now();
  DateTime get today => DateTime(now.year, now.month, now.day);

  Future<String> username() => profiles.username();

  /// "Jan 1, 2026 – Jan 31, 2026", or "All dates".
  String period(DateTime? from, DateTime? to) =>
      from == null && to == null
      ? l10n.pwAllDates
      : '${from == null ? '…' : formats.date(from)} – '
            '${to == null ? '…' : formats.date(to)}';

  Map<String, Object?> filters(ReportFilter filter) => filter.toJson();

  /// "12.5%" with the chosen decimal mark; "—" when there is nothing to
  /// compare with.
  String percent(int part, int whole) {
    if (whole == 0) return dash;
    final tenths = (part * 1000 / whole).round();
    final sign = tenths < 0 ? '-' : '';
    final a = tenths.abs();
    return '$sign${a ~/ 10}${formats.numberStyle.decimal}${a % 10}%';
  }

  static const dash = '—';
}
