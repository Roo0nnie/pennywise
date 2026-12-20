import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/application/account_service.dart';
import 'package:mobile/application/budget_alerts.dart';
import 'package:mobile/application/budget_service.dart';
import 'package:mobile/application/category_service.dart';
import 'package:mobile/application/gated_notifications.dart';
import 'package:mobile/application/goal_service.dart';
import 'package:mobile/application/recurring_service.dart';
import 'package:mobile/application/reminder_scheduler.dart';
import 'package:mobile/application/settings_service.dart';
import 'package:mobile/application/transaction_service.dart';
import 'package:mobile/data/database.dart';
import 'package:mobile/data/database_store.dart';
import 'package:mobile/platform/notifications.dart';

import 'support.dart';

/// What reached the OS.
class Recording implements NotificationService {
  final shown = <int>[];
  final pending = <int, DateTime>{};
  final cancelled = <int>[];

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<void> show({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async => shown.add(id);

  @override
  Future<void> schedule({
    required int id,
    required DateTime when,
    required String title,
    required String body,
    String? payload,
  }) async => pending[id] = when;

  @override
  Future<void> cancel(int id) async {
    cancelled.add(id);
    pending.remove(id);
  }

  @override
  Future<void> cancelAll() async => pending.clear();
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late DatabaseStore store;
  late AppDatabase db;
  late Fixture fx;
  late SettingsService settings;
  late Recording os;
  late GatedNotificationService gate;
  late DateTime clock;

  setUp(() async {
    clock = DateTime(2026, 6, 15, 8);
    final temporary = temporaryStore();
    store = DatabaseStore(
      file: temporary.file,
      keys: temporary.keys,
      build: (e) => AppDatabase(e, now: () => clock),
    );
    db = await store.open();
    fx = await Fixture.create(db);
    settings = SettingsService(db);
    os = Recording();
    gate = GatedNotificationService(os, settings.notificationPrefs);
  });

  tearDown(() async {
    await db.close();
    await store.erase();
  });

  test('preferences default to on, with no default reminder', () async {
    final prefs = await settings.notificationPrefs();
    expect([prefs.budgets, prefs.bills, prefs.goals], [true, true, true]);
    expect(prefs.defaultLeadDays, isNull);
  });

  test(
    'each preference and the default lead time persist and are audited',
    () async {
      await settings.setNotifyBudgets(false);
      await settings.setNotifyBills(false);
      await settings.setNotifyGoals(false);
      await settings.setDefaultReminderDays(4);
      var prefs = await settings.notificationPrefs();
      expect([prefs.budgets, prefs.bills, prefs.goals], [false, false, false]);
      expect(prefs.defaultLeadDays, 4);
      await settings.setDefaultReminderDays(null);
      prefs = await settings.notificationPrefs();
      expect(prefs.defaultLeadDays, isNull);
      final audit = [
        for (final a in await db.select(db.auditLogs).get())
          if (a.entityType == 'setting') a.entityId,
      ];
      expect(audit, containsAll(['notify_budget', 'reminder_default_days']));
      expect(() => settings.setDefaultReminderDays(0), throwsArgumentError);
      expect(() => settings.setDefaultReminderDays(8), throwsArgumentError);
    },
  );

  group('gate', () {
    test('kinds follow the id ranges of each feature', () {
      expect(
        notificationKindOf(budgetNotificationId(3, exceeded: true)),
        NotificationKind.budget,
      );
      expect(
        notificationKindOf(goalNotificationIdBase + 5),
        NotificationKind.goal,
      );
      expect(
        notificationKindOf(reminderId(7, DateTime(2026, 7, 1))),
        NotificationKind.bill,
      );
      expect(notificationKindOf(42), isNull);
    });

    test('a switched-off kind is refused, the others still show', () async {
      await settings.setNotifyBudgets(false);
      await expectLater(
        gate.show(
          id: budgetNotificationId(1, exceeded: false),
          title: 't',
          body: 'b',
        ),
        throwsA(isA<NotificationSuppressed>()),
      );
      await gate.show(id: goalNotificationIdBase + 1, title: 't', body: 'b');
      expect(os.shown, [goalNotificationIdBase + 1]);

      await settings.setNotifyBudgets(true);
      await gate.show(
        id: budgetNotificationId(1, exceeded: false),
        title: 't',
        body: 'b',
      );
      expect(os.shown, hasLength(2));
    });

    test(
      'a reminder that is switched off is cancelled, not scheduled',
      () async {
        final id = reminderId(1, DateTime(2026, 7, 1));
        await gate.schedule(
          id: id,
          when: DateTime(2026, 6, 30, 9),
          title: 't',
          body: 'b',
        );
        expect(os.pending, contains(id));
        await settings.setNotifyBills(false);
        await gate.schedule(
          id: id,
          when: DateTime(2026, 6, 30, 9),
          title: 't',
          body: 'b',
        );
        expect(os.pending, isNot(contains(id)));
      },
    );
  });

  test(
    'goal: a gated notification does not stamp achieved_notified_at',
    () async {
      final savings = await AccountService(db).create(
        name: 'Stash',
        type: AccountType.savings,
        openingBalanceCentavos: 0,
      );
      final goals = GoalService(
        db,
        notifications: gate,
        achievedMessage: (name) => (title: 'Goal achieved', body: name),
      );
      final id = await goals.create(
        name: 'Trip',
        targetCentavos: 1000,
        linkedAccountId: savings,
      );
      Future<GoalRow> row() =>
          (db.select(db.goals)..where((g) => g.id.equals(id))).getSingle();

      await settings.setNotifyGoals(false);
      await goals.contribute(
        id,
        amountCentavos: 1000,
        occurredAt: clock,
        fromAccountId: fx.wallet,
      );
      // Achieved, but nothing was shown, so nothing is recorded as shown.
      expect(os.shown, isEmpty);
      expect((await row()).achievedNotifiedAt, isNull);

      // Switched on again: the next change tells the user once, and stamps it.
      await settings.setNotifyGoals(true);
      await goals.contribute(
        id,
        amountCentavos: 100,
        occurredAt: clock,
        fromAccountId: fx.wallet,
      );
      expect(os.shown, [goalNotificationIdBase + id]);
      expect((await row()).achievedNotifiedAt, isNotNull);
      await goals.contribute(
        id,
        amountCentavos: 100,
        occurredAt: clock,
        fromAccountId: fx.wallet,
      );
      expect(os.shown, hasLength(1));
    },
  );

  test('budget alerts: off shows nothing and breaks nothing', () async {
    final txns = TransactionService(db);
    final budgets = BudgetService(db);
    await budgets.create(
      categoryId: fx.category('food'),
      type: PeriodType.monthly,
      limitCentavos: 10000,
      warnPct: 80,
      rollover: false,
    );
    await budgets.create(
      categoryId: null,
      type: PeriodType.monthly,
      limitCentavos: 10000,
      warnPct: 80,
      rollover: false,
    );
    await settings.setNotifyBudgets(false);
    await txns.create(fx.expense(amount: 12000, at: clock));
    await BudgetAlerts(
      budgets,
      gate,
      (alert) async => ('title', 'body'),
    ).evaluate();
    expect(os.shown, isEmpty);

    // On again: a new threshold crossing is announced.
    await settings.setNotifyBudgets(true);
    await budgets.create(
      categoryId: fx.category('transport'),
      type: PeriodType.monthly,
      limitCentavos: 10000,
      warnPct: 80,
      rollover: false,
    );
    await txns.create(fx.expense(amount: 12000, slug: 'transport', at: clock));
    await BudgetAlerts(
      budgets,
      gate,
      (alert) async => ('title', 'body'),
    ).evaluate();
    expect(os.shown, isNotEmpty);
  });

  group('bill reminders', () {
    Future<void> schedule() => RecurringService(db).create(
      ScheduleDraft(
        kind: CategoryKind.expense,
        amountCentavos: 500000,
        accountId: fx.wallet,
        categoryId: fx.category('rent'),
        frequency: Frequency.monthly,
        interval: 1,
        startDate: DateTime(2026, 7, 1),
        payee: 'Landlord',
        reminderDaysBefore: 2,
      ),
    );

    test(
      'switching off cancels the pending ones, on registers them again',
      () async {
        await schedule();
        final scheduler = ReminderScheduler(db, gate);
        await scheduler.sync();
        expect(os.pending, isNotEmpty);
        final before = os.pending.keys.toSet();

        await settings.setNotifyBills(false);
        await scheduler.sync();
        expect(os.pending, isEmpty);
        expect(os.cancelled, containsAll(before));

        await settings.setNotifyBills(true);
        await scheduler.sync();
        expect(os.pending.keys.toSet(), before);
      },
    );
  });
}
