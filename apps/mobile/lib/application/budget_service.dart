import 'package:drift/drift.dart';

import '../data/database.dart';
import '../domain/money.dart';
import '../domain/period.dart';
import 'settings_service.dart';

export '../domain/period.dart';

/// Another budget for this category (or overall) covers some of these days.
class BudgetOverlap implements Exception {}

class BudgetProgress {
  const BudgetProgress(this.row, this.spentCentavos, {this.categoryName});

  final BudgetRow row;
  final int spentCentavos;

  /// Null for the overall budget.
  final String? categoryName;

  Period get period =>
      Period(parseDateKey(row.periodStart), parseDateKey(row.periodEnd));
  PeriodType get type => PeriodType.values.byName(row.periodType);

  /// The limit plus what rolled over into this period.
  int get limitCentavos => row.limitCentavos + row.rolloverInCentavos;
  int get remainingCentavos => limitCentavos - spentCentavos;
  int get percent => spentCentavos * 100 ~/ limitCentavos;
  bool get isOver => spentCentavos > limitCentavos;
}

class CopyResult {
  const CopyResult({required this.created, required this.found});

  final int created;

  /// Budgets of the previous period, including the ones skipped.
  final int found;
}

/// A threshold that was just reached and must be notified.
class BudgetAlert {
  const BudgetAlert(this.progress, {required this.exceeded});

  final BudgetProgress progress;
  final bool exceeded;
}

/// Owns `budget`.
class BudgetService {
  BudgetService(this.db);

  final AppDatabase db;

  Future<PeriodResolver> resolver() async {
    final preferences = await SettingsService(db).watch().first;
    return PeriodResolver(
      monthStartDay: preferences.monthStartDay,
      firstDayOfWeek: preferences.formats.firstDayOfWeek,
    );
  }

  /// Creates a budget for the current month or week, or for [custom].
  Future<int> create({
    required int? categoryId,
    required PeriodType type,
    required int limitCentavos,
    int warnPct = 80,
    bool rollover = false,
    Period? custom,
  }) {
    _check(limitCentavos, warnPct);
    return db.runMutation('create', 'budget', () async {
      if (categoryId != null) {
        final category = await (db.select(
          db.categories,
        )..where((c) => c.id.equals(categoryId))).getSingle();
        if (category.kind != 'expense') {
          throw ArgumentError('only expenses can be budgeted');
        }
      }
      final Period period;
      if (type == PeriodType.custom) {
        period = _checkCustom(custom);
      } else {
        final current = (await resolver()).containing(type, db.now());
        period = _afterEnded(current, await _siblings(categoryId));
      }
      await _checkOverlap(categoryId, period);
      final id = await db
          .into(db.budgets)
          .insert(
            BudgetsCompanion.insert(
              categoryId: Value(categoryId),
              periodType: type.name,
              periodStart: dateKey(period.start),
              periodEnd: dateKey(period.end),
              limitCentavos: limitCentavos,
              warnPct: Value(warnPct),
              rollover: Value(rollover),
            ),
          );
      return Change(id, entityId: id, after: _values(await _get(id)));
    });
  }

  /// Category and period type are fixed. Only custom dates can move.
  Future<void> update(
    int id, {
    required int limitCentavos,
    required int warnPct,
    required bool rollover,
    Period? custom,
  }) {
    _check(limitCentavos, warnPct);
    return db.runMutation('update', 'budget', () async {
      final old = await _get(id);
      var dates = const BudgetsCompanion();
      if (old.periodType == PeriodType.custom.name && custom != null) {
        final period = _checkCustom(custom);
        await _checkOverlap(old.categoryId, period, except: id);
        dates = BudgetsCompanion(
          periodStart: Value(dateKey(period.start)),
          periodEnd: Value(dateKey(period.end)),
        );
      }
      await (db.update(db.budgets)..where((b) => b.id.equals(id))).write(
        dates.copyWith(
          limitCentavos: Value(limitCentavos),
          warnPct: Value(warnPct),
          rollover: Value(rollover),
        ),
      );
      return Change(
        null,
        entityId: id,
        before: _values(old),
        after: _values(await _get(id)),
      );
    });
  }

  Future<void> delete(int id) => db.runMutation('delete', 'budget', () async {
    final old = await _get(id);
    await (db.delete(db.budgets)..where((b) => b.id.equals(id))).go();
    return Change(null, entityId: id, before: _values(old));
  });

  /// Copies the previous month, week and custom period into the current one,
  /// all in one mutation. Budgets that already exist are left alone.
  Future<CopyResult> copyPrevious() => db.transaction(() async {
    final periods = await resolver();
    final today = dayOf(db.now());
    final all = await db.select(db.budgets).get();

    Period periodOf(BudgetRow b) =>
        Period(parseDateKey(b.periodStart), parseDateKey(b.periodEnd));

    // The latest ended budget of each category and type, with its target.
    final sources = <(int?, String), (BudgetRow, Period)>{};
    final ordered = [...all]
      ..sort((a, b) => a.periodEnd.compareTo(b.periodEnd));
    for (final row in ordered) {
      final period = periodOf(row);
      if (!period.end.isBefore(today)) continue;
      final type = PeriodType.values.byName(row.periodType);
      final Period target;
      if (type == PeriodType.custom) {
        target = period.following;
        if (!target.contains(today)) continue;
      } else {
        target = periods.containing(type, today);
        if (period.end.isBefore(periods.previous(type, target).start)) {
          continue;
        }
      }
      sources[(row.categoryId, row.periodType)] = (row, target);
    }

    final rows = <BudgetsCompanion>[];
    final taken = <(int?, Period)>[
      for (final b in all) (b.categoryId, periodOf(b)),
    ];
    for (final (row, target) in sources.values) {
      final siblings = [
        for (final (category, period) in taken)
          if (category == row.categoryId) period,
      ];
      final period = row.periodType == PeriodType.custom.name
          ? target
          : _afterEnded(target, siblings);
      if (siblings.any(period.overlaps)) continue;
      taken.add((row.categoryId, period));
      var carried = 0;
      if (row.rollover) {
        final unused =
            row.limitCentavos +
            row.rolloverInCentavos -
            await spent(row.categoryId, periodOf(row));
        if (unused > 0) carried = unused;
      }
      rows.add(
        BudgetsCompanion.insert(
          categoryId: Value(row.categoryId),
          periodType: row.periodType,
          periodStart: dateKey(period.start),
          periodEnd: dateKey(period.end),
          limitCentavos: row.limitCentavos,
          warnPct: Value(row.warnPct),
          rollover: Value(row.rollover),
          rolloverInCentavos: Value(carried),
        ),
      );
    }
    if (rows.isNotEmpty) {
      await db.runMutation('create', 'budget', () async {
        final created = <Map<String, Object?>>[];
        for (final row in rows) {
          final id = await db.into(db.budgets).insert(row);
          created.add({'id': id, ..._values(await _get(id))});
        }
        return Change(null, entityId: 'copy', after: {'created': created});
      });
    }
    return CopyResult(created: rows.length, found: sources.length);
  });

  /// Expenses of [period] in centavos. Transfers and adjustments never count.
  /// A category includes its subcategories and its split lines; null is all.
  Future<int> spent(int? categoryId, Period period) async {
    final range = [
      Variable<int>(period.start.toUtc().millisecondsSinceEpoch),
      Variable<int>(period.endExclusive.toUtc().millisecondsSinceEpoch),
    ];
    const inPeriod =
        "t.type = 'expense' AND t.occurred_at >= ?1 AND t.occurred_at < ?2";
    const family = '(SELECT id FROM category WHERE id = ?3 OR parent_id = ?3)';
    final row = await db
        .customSelect(
          categoryId == null
              ? 'SELECT COALESCE(SUM(t.amount_centavos), 0) AS n FROM txn t '
                    'WHERE $inPeriod'
              : 'SELECT COALESCE((SELECT SUM(t.amount_centavos) FROM txn t '
                    'WHERE $inPeriod AND t.category_id IN $family), 0) + '
                    'COALESCE((SELECT SUM(s.amount_centavos) FROM txn_split s '
                    'JOIN txn t ON t.id = s.txn_id '
                    'WHERE $inPeriod AND s.category_id IN $family), 0) AS n',
          variables: [
            ...range,
            if (categoryId != null) Variable<int>(categoryId),
          ],
        )
        .getSingle();
    return row.read<int>('n');
  }

  /// Every budget with its progress, newest period first. Emits again when a
  /// budget, transaction, split or category changes.
  Stream<List<BudgetProgress>> watch() => db
      .customSelect(
        'SELECT 1',
        readsFrom: {db.budgets, db.txns, db.txnSplits, db.categories},
      )
      .watch()
      .asyncMap((_) => progress());

  /// [activeOn] limits it to the budgets whose period contains that instant.
  Future<List<BudgetProgress>> progress({DateTime? activeOn}) async {
    final names = {
      for (final c in await db.select(db.categories).get()) c.id: c.name,
    };
    final rows =
        await (db.select(db.budgets)..orderBy([
              (b) => OrderingTerm.desc(b.periodStart),
              (b) => OrderingTerm(expression: b.id),
            ]))
            .get();
    return [
      for (final row in rows)
        if (activeOn == null ||
            Period(
              parseDateKey(row.periodStart),
              parseDateKey(row.periodEnd),
            ).contains(activeOn))
          BudgetProgress(
            row,
            await spent(
              row.categoryId,
              Period(
                parseDateKey(row.periodStart),
                parseDateKey(row.periodEnd),
              ),
            ),
            categoryName: names[row.categoryId],
          ),
    ];
  }

  /// Updates the alert flags of the budgets running today and returns what to
  /// notify. A flag is set when its threshold is reached and cleared when
  /// spending drops below it. Call after a transaction has committed.
  Future<List<BudgetAlert>> evaluateAlerts() => db.transaction(() async {
    final alerts = <BudgetAlert>[];
    final now = db.now();
    for (final each in await progress(activeOn: now)) {
      final row = each.row;
      final exceeded = each.spentCentavos >= each.limitCentavos;
      final warned =
          each.spentCentavos * 100 >= each.limitCentavos * row.warnPct;
      final stamp = now.toUtc().millisecondsSinceEpoch;
      final warnAt = warned ? row.warnNotifiedAt ?? stamp : null;
      final exceededAt = exceeded ? row.exceededNotifiedAt ?? stamp : null;
      if (warnAt == row.warnNotifiedAt &&
          exceededAt == row.exceededNotifiedAt) {
        continue;
      }
      await db.runMutation('update', 'budget', () async {
        await (db.update(db.budgets)..where((b) => b.id.equals(row.id))).write(
          BudgetsCompanion(
            warnNotifiedAt: Value(warnAt),
            exceededNotifiedAt: Value(exceededAt),
          ),
        );
        return Change(
          null,
          entityId: row.id,
          before: _flags(row),
          after: _flags(await _get(row.id)),
        );
      });
      // Jumping straight past both gives only the "exceeded" notice.
      if (exceeded) {
        if (row.exceededNotifiedAt == null) {
          alerts.add(BudgetAlert(each, exceeded: true));
        }
      } else if (warned && row.warnNotifiedAt == null) {
        alerts.add(BudgetAlert(each, exceeded: false));
      }
    }
    return alerts;
  });

  /// After the month start or week start changes, an older budget can reach
  /// into the new period. The new one then starts the day after it ended.
  Period _afterEnded(Period period, List<Period> siblings) {
    final today = dayOf(db.now());
    var start = period.start;
    for (final other in siblings) {
      if (other.end.isBefore(today) && !other.end.isBefore(start)) {
        start = other.endExclusive;
      }
    }
    return Period(start, period.end);
  }

  Future<List<Period>> _siblings(int? categoryId, {int? except}) async {
    final rows =
        await (db.select(db.budgets)..where(
              (b) => categoryId == null
                  ? b.categoryId.isNull()
                  : b.categoryId.equals(categoryId),
            ))
            .get();
    return [
      for (final b in rows)
        if (b.id != except)
          Period(parseDateKey(b.periodStart), parseDateKey(b.periodEnd)),
    ];
  }

  Future<void> _checkOverlap(
    int? categoryId,
    Period period, {
    int? except,
  }) async {
    final others = await _siblings(categoryId, except: except);
    if (others.any(period.overlaps)) throw BudgetOverlap();
  }

  static Period _checkCustom(Period? period) {
    if (period == null || period.end.isBefore(period.start)) {
      throw ArgumentError('a custom budget needs a start and a later end');
    }
    return Period(dayOf(period.start), dayOf(period.end));
  }

  static void _check(int limitCentavos, int warnPct) {
    if (limitCentavos <= 0 || limitCentavos > Money.maxCentavos) {
      throw ArgumentError('limit out of range');
    }
    if (warnPct < 1 || warnPct > 100) {
      throw ArgumentError('warning threshold out of range');
    }
  }

  Future<BudgetRow> _get(int id) =>
      (db.select(db.budgets)..where((b) => b.id.equals(id))).getSingle();

  static Map<String, Object?> _values(BudgetRow row) => {
    'category_id': row.categoryId,
    'period_type': row.periodType,
    'period_start': row.periodStart,
    'period_end': row.periodEnd,
    'limit_centavos': row.limitCentavos,
    'warn_pct': row.warnPct,
    'rollover': row.rollover,
    'rollover_in_centavos': row.rolloverInCentavos,
  };

  static Map<String, Object?> _flags(BudgetRow row) => {
    'warn_notified_at': row.warnNotifiedAt,
    'exceeded_notified_at': row.exceededNotifiedAt,
  };
}
