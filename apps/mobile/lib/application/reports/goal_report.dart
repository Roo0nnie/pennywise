import 'package:drift/drift.dart';

import '../../domain/goal_projection.dart';
import '../../domain/period.dart';
import '../goal_service.dart';
import 'report.dart';
import 'report_support.dart';

/// Target, balance, percent achieved, history and projected completion per
/// goal (RP-7).
class GoalProgress implements ReportDefinition {
  GoalProgress(this.env);

  final ReportEnv env;

  @override
  Future<ReportData> build(ReportFilter filter) async {
    final l10n = env.l10n;
    final f = env.formats;
    final goals = await GoalService(env.db).watch().first;
    final today = env.today;
    final rows = <List<Object?>>[];
    for (final g in goals) {
      final entries =
          await (env.db.select(env.db.goalEntries)
                ..where((e) => e.goalId.equals(g.id))
                ..orderBy([
                  (e) => OrderingTerm.asc(e.occurredAt),
                  (e) => OrderingTerm.asc(e.id),
                ]))
              .get();
      final moves = [
        for (final e in entries)
          (
            date: dayOf(
              DateTime.fromMillisecondsSinceEpoch(
                e.occurredAt,
                isUtc: true,
              ).toLocal(),
            ),
            centavos: e.kind == GoalEntryKind.contribution.name
                ? e.amountCentavos
                : -e.amountCentavos,
          ),
      ];
      final projected = GoalProjection.completion(
        targetCentavos: g.targetCentavos,
        balanceCentavos: g.balanceCentavos,
        moves: moves,
        today: today,
      );
      rows.add([
        g.name,
        Amount(g.targetCentavos),
        Amount(g.balanceCentavos),
        '${g.percent}%',
        g.achieved ? l10n.pwRptAchieved : l10n.pwRptInProgress,
        g.targetDate ?? ReportEnv.dash,
        projected ?? ReportEnv.dash,
        moves.isEmpty
            ? ReportEnv.dash
            : [
                for (final m in moves)
                  '${f.date(m.date)}  ${m.centavos < 0 ? '' : '+'}'
                      '${f.money(m.centavos)}',
              ].join('\n'),
      ]);
    }
    return ReportData(
      title: l10n.pwRptGoals,
      slug: 'savings-goal-progress',
      username: await env.username(),
      period: f.date(today),
      filters: env.filters(filter),
      header: [(l10n.pwRptAsOf, f.date(today))],
      keys: const [
        'goal',
        'target',
        'balance',
        'percent_achieved',
        'status',
        'target_date',
        'projected_completion',
        'history',
      ],
      columns: [
        l10n.pwRptGoal,
        l10n.pwRptTarget,
        l10n.pwRptBalance,
        l10n.pwRptPercentAchieved,
        l10n.pwRptStatus,
        l10n.pwRptTargetDate,
        l10n.pwRptProjected,
        l10n.pwRptHistory,
      ],
      rows: rows,
    );
  }
}
