import 'package:drift/drift.dart';

import '../data/database.dart';
import '../domain/money.dart';
import '../domain/recurrence.dart';
import 'category_service.dart';
import 'transaction_service.dart';

export '../domain/recurrence.dart';

/// Longest reminder, in days before the due date.
const maxReminderDays = 7;

class ScheduleDraft {
  const ScheduleDraft({
    required this.kind,
    required this.amountCentavos,
    required this.accountId,
    required this.categoryId,
    required this.frequency,
    required this.startDate,
    this.interval = 1,
    this.endDate,
    this.payee,
    this.note,
    this.reminderDaysBefore,
  });

  final CategoryKind kind;
  final int amountCentavos;
  final int accountId;
  final int categoryId;
  final Frequency frequency;

  /// Days between occurrences when [frequency] is custom.
  final int interval;
  final DateTime startDate;
  final DateTime? endDate;
  final String? payee;
  final String? note;
  final int? reminderDaysBefore;
}

/// One upcoming due date, with any override applied.
class Occurrence {
  const Occurrence({
    required this.date,
    required this.amountCentavos,
    required this.categoryId,
    this.note,
    this.skipped = false,
    this.edited = false,
  });

  final DateTime date;
  final int amountCentavos;
  final int categoryId;
  final String? note;
  final bool skipped;
  final bool edited;
}

class ScheduleView {
  const ScheduleView({
    required this.row,
    required this.accountName,
    required this.categoryName,
    required this.upcoming,
  });

  final ScheduleRow row;
  final String accountName;
  final String categoryName;

  /// Due dates from today on that are not yet recorded, skipped ones included.
  final List<Occurrence> upcoming;

  int get id => row.id;
  bool get ended => row.endedAt != null;
  String get title => row.payee ?? categoryName;
  Frequency get frequency => Frequency.values.byName(row.frequency);

  /// Null once nothing more will be recorded.
  DateTime? get nextDue => upcoming.where((o) => !o.skipped).firstOrNull?.date;
}

/// Exception kinds. `done` marks an occurrence already recorded, so that
/// deleting its transaction does not bring it back. `from` holds the day
/// before which an edited schedule generates nothing.
const _skip = 'skip';
const _edit = 'edit';
const _done = 'done';
const _pending = 'pending';
const _from = 'from';
const _fromKey = '*from';

/// Owns `recurring_schedule` and `recurring_exception`.
class RecurringService {
  RecurringService(this.db);

  final AppDatabase db;

  DateTime get today => dateOnly(db.now());

  Future<int> create(ScheduleDraft draft) => db.runMutation(
    'create',
    'recurring_schedule',
    () async {
      await _check(draft);
      final id = await db.into(db.recurringSchedules).insert(_companion(draft));
      return Change(id, entityId: id, after: _values(await get(id)));
    },
  );

  /// Applies to future occurrences only: what is already due is recorded with
  /// the old values first, and nothing earlier is created afterwards.
  Future<void> update(int id, ScheduleDraft draft) async {
    await generateDue(only: id);
    await db.runMutation('update', 'recurring_schedule', () async {
      await _check(draft);
      final old = await get(id);
      if (old.endedAt != null) throw StateError('the schedule has ended');
      await (db.update(
        db.recurringSchedules,
      )..where((s) => s.id.equals(id))).write(_companion(draft));
      await db
          .into(db.recurringExceptions)
          .insertOnConflictUpdate(
            RecurringExceptionsCompanion.insert(
              scheduleId: id,
              dueDate: _fromKey,
              kind: _from,
              note: Value(dateKey(today)),
            ),
          );
      return Change(
        null,
        entityId: id,
        before: _values(old),
        after: _values(await get(id)),
      );
    });
  }

  /// Nothing is generated afterwards. Past transactions stay.
  Future<void> end(int id) async {
    await generateDue(only: id);
    await db.runMutation('update', 'recurring_schedule', () async {
      final old = await get(id);
      await (db.update(
        db.recurringSchedules,
      )..where((s) => s.id.equals(id))).write(
        RecurringSchedulesCompanion(
          endedAt: Value(db.now().toUtc().millisecondsSinceEpoch),
        ),
      );
      return Change(
        null,
        entityId: id,
        before: _values(old),
        after: _values(await get(id)),
      );
    });
  }

  Future<void> skip(int id, DateTime date) => _setException(
    id,
    date,
    RecurringExceptionsCompanion.insert(
      scheduleId: id,
      dueDate: dateKey(date),
      kind: _skip,
    ),
  );

  /// Changes one occurrence only.
  Future<void> editOccurrence(
    int id,
    DateTime date, {
    required int amountCentavos,
    required int categoryId,
    String? note,
  }) async {
    _checkAmount(amountCentavos);
    await _checkCategory(
      categoryId,
      CategoryKind.values.byName((await get(id)).kind),
    );
    await _setException(
      id,
      date,
      RecurringExceptionsCompanion.insert(
        scheduleId: id,
        dueDate: dateKey(date),
        kind: _edit,
        amountCentavos: Value(amountCentavos),
        categoryId: Value(categoryId),
        note: Value(_clean(note)),
      ),
    );
  }

  /// Undoes a skip or an edit of an upcoming occurrence.
  Future<void> restore(int id, DateTime date) =>
      db.runMutation('delete', 'recurring_exception', () async {
        final old = await _exception(id, dateKey(date));
        if (old == null || (old.kind != _skip && old.kind != _edit)) {
          throw StateError('nothing to restore');
        }
        await (db.delete(db.recurringExceptions)..where(
              (e) => e.scheduleId.equals(id) & e.dueDate.equals(old.dueDate),
            ))
            .go();
        return Change(
          null,
          entityId: '$id:${old.dueDate}',
          before: _exceptionValues(old),
        );
      });

  Future<ScheduleRow> get(int id) => (db.select(
    db.recurringSchedules,
  )..where((s) => s.id.equals(id))).getSingle();

  /// Every schedule with its next [count] due dates.
  Future<List<ScheduleView>> list({int count = 6}) async {
    final rows = await (db.select(
      db.recurringSchedules,
    )..orderBy([(s) => OrderingTerm(expression: s.id)])).get();
    final accounts = {
      for (final a in await db.select(db.accounts).get()) a.id: a.name,
    };
    final categories = {
      for (final c in await db.select(db.categories).get()) c.id: c.name,
    };
    return [
      for (final row in rows)
        ScheduleView(
          row: row,
          accountName: accounts[row.accountId] ?? '',
          categoryName: categories[row.categoryId] ?? '',
          upcoming: await upcoming(row, count: count),
        ),
    ];
  }

  Stream<List<ScheduleView>> watch() async* {
    yield await list();
    yield* db
        .tableUpdates(
          TableUpdateQuery.onAllTables([
            db.recurringSchedules,
            db.recurringExceptions,
            db.accounts,
            db.categories,
          ]),
        )
        .asyncMap((_) => list());
  }

  /// Due dates from today on, at most [count] of them or up to [until].
  Future<List<Occurrence>> upcoming(
    ScheduleRow row, {
    int? count,
    DateTime? until,
  }) async {
    assert(count != null || until != null);
    if (row.endedAt != null) return const [];
    final exceptions = await _exceptions(row.id);
    var dates = _calculator(row).datesFrom(_firstOpen(exceptions, today));
    if (until != null) {
      dates = dates.takeWhile((d) => !d.isAfter(dateOnly(until)));
    }
    dates = dates.where((d) => exceptions[dateKey(d)]?.kind != _done);
    if (count != null) dates = dates.take(count);
    return [
      for (final date in dates)
        _occurrence(row, date, exceptions[dateKey(date)]),
    ];
  }

  /// Records every occurrence that is due and not yet recorded. Safe to call
  /// from the app and the background job at the same time: the database lets
  /// only one of them record each date. Returns how many were created here.
  Future<int> generateDue({int? only}) async {
    final query = db.select(db.recurringSchedules)
      ..where((s) => s.endedAt.isNull());
    if (only != null) query.where((s) => s.id.equals(only));
    var created = 0;
    Object? failure;
    StackTrace? trace;
    for (final row in await query.get()) {
      try {
        final exceptions = await _exceptions(row.id);
        final due = _calculator(
          row,
        ).between(_firstOpen(exceptions, parseDateKey(row.startDate)), today);
        for (final date in due) {
          final kind = exceptions[dateKey(date)]?.kind;
          if (kind == _done || kind == _skip) continue;
          if (await _record(row, date)) created++;
        }
      } catch (error, stack) {
        // One broken schedule must not hold back the others.
        failure ??= error;
        trace ??= stack;
      }
    }
    if (failure != null) Error.throwWithStackTrace(failure, trace!);
    return created;
  }

  /// One occurrence, in one transaction. The other writer may hold the lock,
  /// so a failed attempt is repeated.
  Future<bool> _record(ScheduleRow row, DateTime date) async {
    for (var attempt = 1; ; attempt++) {
      try {
        return await _recordOnce(row, date);
      } catch (_) {
        if (attempt >= 5) rethrow;
        await Future<void>.delayed(Duration(milliseconds: 100 * attempt));
      }
    }
  }

  Future<bool> _recordOnce(ScheduleRow row, DateTime date) => db.transaction(
    () async {
      final key = dateKey(date);
      // A write comes first, so the lock is taken before anything is read.
      await db
          .into(db.recurringExceptions)
          .insert(
            RecurringExceptionsCompanion.insert(
              scheduleId: row.id,
              dueDate: key,
              kind: _pending,
            ),
            mode: InsertMode.insertOrIgnore,
          );
      final mark = (await _exception(row.id, key))!;
      if (mark.kind == _done || mark.kind == _skip) return false;
      final exists =
          await (db.select(db.txns)..where(
                (t) =>
                    t.recurringScheduleId.equals(row.id) &
                    t.recurringDueDate.equals(key),
              ))
              .getSingleOrNull();
      if (exists == null) {
        final occurrence = _occurrence(row, date, mark);
        await TransactionService(db).create(
          TxnDraft(
            kind: CategoryKind.values.byName(row.kind),
            amountCentavos: occurrence.amountCentavos,
            accountId: row.accountId,
            categoryId: occurrence.categoryId,
            // Noon keeps the day stable across time zone changes.
            occurredAt: DateTime(date.year, date.month, date.day, 12),
            payee: row.payee,
            note: occurrence.note,
          ),
          recurring: (scheduleId: row.id, dueDate: key),
        );
      }
      await (db.update(db.recurringExceptions)
            ..where((e) => e.scheduleId.equals(row.id) & e.dueDate.equals(key)))
          .write(const RecurringExceptionsCompanion(kind: Value(_done)));
      return exists == null;
    },
  );

  Future<int> countForAccount(int accountId) async => (await (db.select(
    db.recurringSchedules,
  )..where((s) => s.accountId.equals(accountId))).get()).length;

  Future<int> countForCategory(int categoryId) async {
    final schedules = await (db.select(
      db.recurringSchedules,
    )..where((s) => s.categoryId.equals(categoryId))).get();
    final overrides = await (db.select(
      db.recurringExceptions,
    )..where((e) => e.categoryId.equals(categoryId))).get();
    return schedules.length + overrides.length;
  }

  Future<void> reassignAccount(int from, int to) =>
      db.runMutation('reassign', 'recurring_schedule', () async {
        final moved =
            await (db.update(db.recurringSchedules)
                  ..where((s) => s.accountId.equals(from)))
                .write(RecurringSchedulesCompanion(accountId: Value(to)));
        return Change(
          null,
          entityId: from,
          before: {'account_id': from},
          after: {'account_id': to, 'schedules': moved},
        );
      });

  Future<void> reassignCategory(int from, int to) =>
      db.runMutation('reassign', 'recurring_schedule', () async {
        final moved =
            await (db.update(db.recurringSchedules)
                  ..where((s) => s.categoryId.equals(from)))
                .write(RecurringSchedulesCompanion(categoryId: Value(to)));
        final overrides =
            await (db.update(db.recurringExceptions)
                  ..where((e) => e.categoryId.equals(from)))
                .write(RecurringExceptionsCompanion(categoryId: Value(to)));
        return Change(
          null,
          entityId: from,
          before: {'category_id': from},
          after: {'category_id': to, 'schedules': moved, 'edits': overrides},
        );
      });

  Future<void> _setException(
    int id,
    DateTime date,
    RecurringExceptionsCompanion exception,
  ) => db.runMutation('update', 'recurring_exception', () async {
    final row = await get(id);
    final day = dateOnly(date);
    final key = dateKey(day);
    final old = await _exception(id, key);
    final open = _firstOpen(await _exceptions(id), today);
    if (row.endedAt != null ||
        day.isBefore(open) ||
        old?.kind == _done ||
        _calculator(row).datesFrom(day).firstOrNull != day) {
      throw StateError('not an upcoming occurrence');
    }
    await db.into(db.recurringExceptions).insertOnConflictUpdate(exception);
    return Change(
      null,
      entityId: '$id:$key',
      before: old == null ? null : _exceptionValues(old),
      after: _exceptionValues((await _exception(id, key))!),
    );
  });

  /// The first day, at or after [wanted], that may still be acted on.
  DateTime _firstOpen(
    Map<String, ScheduleExceptionRow> exceptions,
    DateTime wanted,
  ) {
    final floor = exceptions[_fromKey]?.note;
    if (floor == null) return wanted;
    final next = parseDateKey(floor).add(const Duration(days: 1));
    return next.isAfter(wanted) ? next : wanted;
  }

  Future<Map<String, ScheduleExceptionRow>> _exceptions(int id) async => {
    for (final e in await (db.select(
      db.recurringExceptions,
    )..where((e) => e.scheduleId.equals(id))).get())
      e.dueDate: e,
  };

  Future<ScheduleExceptionRow?> _exception(int id, String key) =>
      (db.select(db.recurringExceptions)
            ..where((e) => e.scheduleId.equals(id) & e.dueDate.equals(key)))
          .getSingleOrNull();

  static Occurrence _occurrence(
    ScheduleRow row,
    DateTime date,
    ScheduleExceptionRow? exception,
  ) {
    final edited = exception?.amountCentavos != null;
    return Occurrence(
      date: date,
      amountCentavos: exception?.amountCentavos ?? row.amountCentavos,
      categoryId: exception?.categoryId ?? row.categoryId,
      note: edited ? exception!.note : row.note,
      skipped: exception?.kind == _skip,
      edited: exception?.kind == _edit,
    );
  }

  static RecurrenceCalculator _calculator(ScheduleRow row) =>
      RecurrenceCalculator(
        frequency: Frequency.values.byName(row.frequency),
        interval: row.intervalN,
        start: parseDateKey(row.startDate),
        end: row.endDate == null ? null : parseDateKey(row.endDate!),
      );

  Future<void> _check(ScheduleDraft draft) async {
    _checkAmount(draft.amountCentavos);
    if (draft.endDate != null &&
        dateOnly(draft.endDate!).isBefore(dateOnly(draft.startDate))) {
      throw ArgumentError('the end date is before the start date');
    }
    if (draft.interval < 1 || draft.interval > 3650) {
      throw ArgumentError('interval out of range');
    }
    final reminder = draft.reminderDaysBefore;
    if (reminder != null && (reminder < 1 || reminder > maxReminderDays)) {
      throw ArgumentError('a reminder is 1 to 7 days before');
    }
    await _checkCategory(draft.categoryId, draft.kind);
  }

  Future<void> _checkCategory(int id, CategoryKind kind) async {
    final category = await (db.select(
      db.categories,
    )..where((c) => c.id.equals(id))).getSingle();
    if (category.kind != kind.name) {
      throw ArgumentError('category does not match the transaction type');
    }
  }

  static void _checkAmount(int centavos) {
    if (centavos <= 0 || centavos > Money.maxCentavos) {
      throw ArgumentError('amount out of range');
    }
  }

  static RecurringSchedulesCompanion _companion(ScheduleDraft draft) =>
      RecurringSchedulesCompanion(
        kind: Value(draft.kind.name),
        amountCentavos: Value(draft.amountCentavos),
        accountId: Value(draft.accountId),
        categoryId: Value(draft.categoryId),
        payee: Value(_clean(draft.payee)),
        note: Value(_clean(draft.note)),
        frequency: Value(draft.frequency.name),
        intervalN: Value(
          draft.frequency == Frequency.custom ? draft.interval : 1,
        ),
        startDate: Value(dateKey(draft.startDate)),
        endDate: Value(draft.endDate == null ? null : dateKey(draft.endDate!)),
        reminderDaysBefore: Value(draft.reminderDaysBefore),
      );

  static Map<String, Object?> _values(ScheduleRow row) => {
    'kind': row.kind,
    'amount_centavos': row.amountCentavos,
    'account_id': row.accountId,
    'category_id': row.categoryId,
    'payee': row.payee,
    'note': row.note,
    'frequency': row.frequency,
    'interval_n': row.intervalN,
    'start_date': row.startDate,
    'end_date': row.endDate,
    'reminder_days_before': row.reminderDaysBefore,
    'ended_at': row.endedAt,
  };

  static Map<String, Object?> _exceptionValues(ScheduleExceptionRow row) => {
    'kind': row.kind,
    'due_date': row.dueDate,
    'amount_centavos': row.amountCentavos,
    'category_id': row.categoryId,
    'note': row.note,
  };

  static String? _clean(String? text) {
    final trimmed = text?.trim() ?? '';
    return trimmed.isEmpty ? null : trimmed;
  }
}
