import 'package:drift/drift.dart';

import '../data/database.dart';
import '../domain/goal_math.dart';
import '../domain/money.dart';
import '../platform/notifications.dart';
import 'account_service.dart';
import 'transaction_service.dart';

enum GoalEntryKind { contribution, withdrawal }

/// Keeps goal notification ids clear of other features' ids.
const goalNotificationIdBase = 0x30000000;

class GoalView {
  const GoalView({
    required this.id,
    required this.name,
    required this.targetCentavos,
    required this.balanceCentavos,
    this.targetDate,
    this.linkedAccountId,
    this.linkedAccountName,
  });

  final int id;
  final String name;
  final int targetCentavos;
  final int balanceCentavos;
  final DateTime? targetDate;
  final int? linkedAccountId;
  final String? linkedAccountName;

  bool get achieved => balanceCentavos >= targetCentavos;

  int get remainingCentavos => achieved ? 0 : targetCentavos - balanceCentavos;

  /// Whole percent, rounded down so 100 means reached.
  int get percent => balanceCentavos * 100 ~/ targetCentavos;

  int? requiredMonthly(DateTime today) => GoalMath.requiredMonthly(
    remainingCentavos: remainingCentavos,
    today: today,
    target: targetDate,
  );

  bool isOverdue(DateTime today) => GoalMath.isOverdue(
    remainingCentavos: remainingCentavos,
    today: today,
    target: targetDate,
  );
}

/// A withdrawal above what the goal holds.
class GoalOverdrawn implements Exception {}

/// The other account of a linked movement is the linked account itself.
class GoalSameAccount implements Exception {}

/// Money cannot move while the linked or chosen account is archived.
class GoalAccountArchived implements Exception {}

/// Owns `goal` and `goal_entry`. A balance is always derived, never stored.
class GoalService {
  GoalService(
    this.db, {
    this.notifications = const SilentNotificationService(),
    this.achievedMessage,
  });

  final AppDatabase db;
  final NotificationService notifications;

  /// Text of the achievement notification for a goal name.
  final ({String title, String body}) Function(String name)? achievedMessage;

  static const _balance =
      'COALESCE((SELECT SUM(CASE e.kind '
      "WHEN 'contribution' THEN e.amount_centavos "
      'ELSE -e.amount_centavos END) FROM goal_entry e WHERE e.goal_id = g.id), '
      '0)';

  /// Every goal, oldest first.
  Stream<List<GoalView>> watch() => db
      .customSelect(
        'SELECT g.id, g.name, g.target_centavos, g.target_date, '
        'g.linked_account_id, a.name AS account, $_balance AS balance '
        'FROM goal g LEFT JOIN account a ON a.id = g.linked_account_id '
        'ORDER BY g.id',
        readsFrom: {db.goals, db.goalEntries, db.accounts},
      )
      .watch()
      .map(
        (rows) => [
          for (final row in rows)
            GoalView(
              id: row.read<int>('id'),
              name: row.read<String>('name'),
              targetCentavos: row.read<int>('target_centavos'),
              balanceCentavos: row.read<int>('balance'),
              targetDate: DateTime.tryParse(
                row.readNullable<String>('target_date') ?? '',
              ),
              linkedAccountId: row.readNullable<int>('linked_account_id'),
              linkedAccountName: row.readNullable<String>('account'),
            ),
        ],
      );

  /// The goal's history, newest first.
  Stream<List<GoalEntryRow>> watchEntries(int goalId) =>
      (db.select(db.goalEntries)
            ..where((e) => e.goalId.equals(goalId))
            ..orderBy([
              (e) => OrderingTerm.desc(e.occurredAt),
              (e) => OrderingTerm.desc(e.id),
            ]))
          .watch();

  Future<int> balanceOf(int goalId) async {
    final row = await db
        .customSelect(
          'SELECT $_balance AS balance FROM goal g WHERE g.id = ?',
          variables: [Variable<int>(goalId)],
        )
        .getSingle();
    return row.read<int>('balance');
  }

  Future<int> create({
    required String name,
    required int targetCentavos,
    DateTime? targetDate,
    int? linkedAccountId,
  }) async {
    final trimmed = _validate(name, targetCentavos);
    return db.runMutation('create', 'goal', () async {
      if (linkedAccountId != null) await _checkLink(linkedAccountId);
      final id = await db
          .into(db.goals)
          .insert(
            GoalsCompanion.insert(
              name: trimmed,
              targetCentavos: targetCentavos,
              targetDate: Value(_date(targetDate)),
              linkedAccountId: Value(linkedAccountId),
            ),
          );
      return Change(id, entityId: id, after: _values(await _get(id)));
    });
  }

  Future<void> update(
    int id, {
    required String name,
    required int targetCentavos,
    DateTime? targetDate,
    int? linkedAccountId,
  }) async {
    final trimmed = _validate(name, targetCentavos);
    await db.runMutation('update', 'goal', () async {
      final old = await _get(id);
      // An existing link may stay even if its account has since changed.
      if (linkedAccountId != null && linkedAccountId != old.linkedAccountId) {
        await _checkLink(linkedAccountId);
      }
      await (db.update(db.goals)..where((g) => g.id.equals(id))).write(
        GoalsCompanion(
          name: Value(trimmed),
          targetCentavos: Value(targetCentavos),
          targetDate: Value(_date(targetDate)),
          linkedAccountId: Value(linkedAccountId),
        ),
      );
      return Change(
        null,
        entityId: id,
        before: _values(old),
        after: _values(await _get(id)),
      );
    });
    await _notifyIfAchieved(id);
  }

  /// Removes the goal and its history. Transfers already posted stay, since
  /// that money did move.
  Future<void> delete(int id) async {
    await db.runMutation('delete', 'goal', () async {
      final old = await _get(id);
      final entries = await (db.select(
        db.goalEntries,
      )..where((e) => e.goalId.equals(id))).get();
      await (db.delete(db.goalEntries)..where((e) => e.goalId.equals(id))).go();
      await (db.delete(db.goals)..where((g) => g.id.equals(id))).go();
      return Change(
        null,
        entityId: id,
        before: {
          ..._values(old),
          'entries': [for (final e in entries) _entryValues(e)],
        },
      );
    });
    await _quietly(() => notifications.cancel(goalNotificationIdBase + id));
  }

  /// Adds money. A linked goal needs [fromAccountId].
  Future<int> contribute(
    int goalId, {
    required int amountCentavos,
    required DateTime occurredAt,
    String? note,
    int? fromAccountId,
  }) => _move(
    goalId,
    GoalEntryKind.contribution,
    amountCentavos,
    occurredAt,
    note,
    fromAccountId,
  );

  /// Takes money out. A linked goal needs [toAccountId].
  Future<int> withdraw(
    int goalId, {
    required int amountCentavos,
    required DateTime occurredAt,
    String? note,
    int? toAccountId,
  }) => _move(
    goalId,
    GoalEntryKind.withdrawal,
    amountCentavos,
    occurredAt,
    note,
    toAccountId,
  );

  /// Called before an account is deleted. Its goals follow [to] when that is
  /// an active savings account, and are unlinked otherwise.
  Future<void> moveAccountLink(int from, int? to) => db.transaction(() async {
    final linked = await (db.select(
      db.goals,
    )..where((g) => g.linkedAccountId.equals(from))).get();
    if (linked.isEmpty) return;
    final next = to != null && await _isActiveSavings(to) ? to : null;
    for (final goal in linked) {
      await db.runMutation('update', 'goal', () async {
        await (db.update(db.goals)..where((g) => g.id.equals(goal.id))).write(
          GoalsCompanion(linkedAccountId: Value(next)),
        );
        return Change(
          null,
          entityId: goal.id,
          before: _values(goal),
          after: _values(await _get(goal.id)),
        );
      });
    }
  });

  Future<int> _move(
    int goalId,
    GoalEntryKind kind,
    int amount,
    DateTime occurredAt,
    String? note,
    int? otherAccountId,
  ) async {
    if (amount <= 0 || amount > Money.maxCentavos) {
      throw ArgumentError('amount out of range');
    }
    final text = note?.trim();
    final saved = text == null || text.isEmpty ? null : text;
    // The transfer and the entry commit together or not at all.
    final id = await db.transaction(() async {
      final goal = await _get(goalId);
      final adding = kind == GoalEntryKind.contribution;
      if (!adding && amount > await balanceOf(goalId)) throw GoalOverdrawn();
      String? group;
      final linked = goal.linkedAccountId;
      if (linked == null) {
        if (otherAccountId != null) {
          throw ArgumentError('this goal has no linked account');
        }
      } else {
        if (otherAccountId == null) throw ArgumentError('choose an account');
        if (otherAccountId == linked) throw GoalSameAccount();
        for (final account in [linked, otherAccountId]) {
          if ((await _account(account)).archivedAt != null) {
            throw GoalAccountArchived();
          }
        }
        group = await TransactionService(db).createTransfer(
          TransferDraft(
            fromAccountId: adding ? otherAccountId : linked,
            toAccountId: adding ? linked : otherAccountId,
            amountCentavos: amount,
            occurredAt: occurredAt,
            note: saved ?? goal.name,
          ),
        );
      }
      return db.runMutation('create', 'goal_entry', () async {
        final id = await db
            .into(db.goalEntries)
            .insert(
              GoalEntriesCompanion.insert(
                goalId: goalId,
                kind: kind.name,
                amountCentavos: amount,
                occurredAt: occurredAt.toUtc().millisecondsSinceEpoch,
                note: Value(saved),
                transferGroupId: Value(group),
              ),
            );
        final row = await (db.select(
          db.goalEntries,
        )..where((e) => e.id.equals(id))).getSingle();
        return Change(id, entityId: id, after: _entryValues(row));
      });
    });
    await _notifyIfAchieved(goalId);
    return id;
  }

  /// Runs after COMMIT. Notifies once per goal; `achieved_notified_at` stays
  /// empty while the permission is refused, as nothing was shown.
  Future<void> _notifyIfAchieved(int id) => _quietly(() async {
    final message = achievedMessage;
    if (message == null) return;
    final goal = await _get(id);
    if (goal.achievedNotifiedAt != null ||
        await balanceOf(id) < goal.targetCentavos) {
      return;
    }
    if (!await notifications.requestPermission()) return;
    final text = message(goal.name);
    await notifications.show(
      id: goalNotificationIdBase + id,
      title: text.title,
      body: text.body,
      payload: 'goal:$id',
    );
    await db.runMutation('update', 'goal', () async {
      await (db.update(db.goals)..where((g) => g.id.equals(id))).write(
        GoalsCompanion(
          achievedNotifiedAt: Value(db.now().toUtc().millisecondsSinceEpoch),
        ),
      );
      return Change(
        null,
        entityId: id,
        before: _values(goal),
        after: _values(await _get(id)),
      );
    });
  });

  /// A failed notification never fails the change that is already saved.
  Future<void> _quietly(Future<void> Function() effect) async {
    try {
      await effect();
    } catch (_) {}
  }

  String _validate(String name, int target) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw ArgumentError('goal name is empty');
    if (target <= 0 || target > Money.maxCentavos) {
      throw ArgumentError('target must be above zero');
    }
    return trimmed;
  }

  Future<void> _checkLink(int accountId) async {
    if (!await _isActiveSavings(accountId)) {
      throw ArgumentError('only an active savings account can be linked');
    }
  }

  Future<bool> _isActiveSavings(int accountId) async {
    final account = await _account(accountId);
    return account.type == AccountType.savings.name &&
        account.archivedAt == null;
  }

  Future<AccountRow> _account(int id) =>
      (db.select(db.accounts)..where((a) => a.id.equals(id))).getSingle();

  Future<GoalRow> _get(int id) =>
      (db.select(db.goals)..where((g) => g.id.equals(id))).getSingle();

  static String? _date(DateTime? d) => d == null
      ? null
      : '${d.year}-${'${d.month}'.padLeft(2, '0')}-'
            '${'${d.day}'.padLeft(2, '0')}';

  static Map<String, Object?> _values(GoalRow row) => {
    'name': row.name,
    'target_centavos': row.targetCentavos,
    'target_date': row.targetDate,
    'linked_account_id': row.linkedAccountId,
    'achieved_notified_at': row.achievedNotifiedAt,
  };

  static Map<String, Object?> _entryValues(GoalEntryRow row) => {
    'goal_id': row.goalId,
    'kind': row.kind,
    'amount_centavos': row.amountCentavos,
    'occurred_at': DateTime.fromMillisecondsSinceEpoch(
      row.occurredAt,
      isUtc: true,
    ).toIso8601String(),
    'note': row.note,
    'transfer_group_id': row.transferGroupId,
  };
}
