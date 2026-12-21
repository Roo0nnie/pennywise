import 'dart:convert';
import 'dart:ui' show Locale;

import '../data/database.dart';
import '../l10n/l10n.dart';
import '../platform/notifications.dart';
import 'recurring_service.dart';
import 'settings_service.dart';

/// Reminders are set for due dates this far ahead.
const reminderHorizonDays = 60;

/// Android limits how many alarms an app may hold.
const _maxPending = 200;

const _idsKey = 'pw_rec_reminder_ids';
const _blockedKey = 'pw_rec_reminders_blocked';

/// The same schedule and due date always give the same id, so registering
/// again replaces the notification. The top bit half is kept for reminders,
/// away from the small ids other features use.
int reminderId(int scheduleId, DateTime due) =>
    0x40000000 |
    ((scheduleId & 0x3FFF) << 16) |
    (dateOnly(due).millisecondsSinceEpoch ~/ Duration.millisecondsPerDay &
        0xFFFF);

/// Keeps the pending local notifications in step with the schedules.
class ReminderScheduler {
  ReminderScheduler(this.db, this.notifications);

  final AppDatabase db;
  final NotificationService notifications;

  Future<void> _last = Future.value();

  SettingsService get _settings => SettingsService(db);

  Stream<bool> watchBlocked() => db
      .select(db.appSettings)
      .watch()
      .map((rows) => rows.any((r) => r.key == _blockedKey && r.value == '1'));

  /// Asks for the notification permission and remembers the answer.
  Future<bool> requestPermission() async {
    final granted = await notifications.requestPermission();
    await _settings.setState(_blockedKey, granted ? '0' : '1');
    await sync();
    return granted;
  }

  /// Safe to call at any time. Calls run one after the other.
  Future<void> sync() {
    final next = _last.then((_) => _sync());
    _last = next.then((_) {}, onError: (_) {});
    return next;
  }

  Future<void> _sync() async {
    final now = db.now();
    final wanted = <int, ({DateTime when, String title, String body})>{};
    // Switched off or refused: nothing is wanted, so pending ones are
    // cancelled below.
    final preferences = await _settings.watch().first;
    if (await _settings.state(_blockedKey) != '1' &&
        preferences.notifications.bills) {
      final recurring = RecurringService(db);
      final l10n = lookupAppLocalizations(const Locale('en'));
      final formats = preferences.formats;
      final found = <(int, DateTime, String, String)>[];
      for (final view in await recurring.list(count: 1)) {
        final days = view.row.reminderDaysBefore;
        if (days == null || view.ended) continue;
        final until = recurring.today.add(
          const Duration(days: reminderHorizonDays),
        );
        for (final due in await recurring.upcoming(view.row, until: until)) {
          if (due.skipped) continue;
          final date = due.date;
          final when = DateTime(date.year, date.month, date.day - days, 9);
          if (!when.isAfter(now)) continue;
          found.add((
            reminderId(view.id, date),
            when,
            l10n.pwRecNotifyTitle(view.title),
            l10n.pwRecNotifyBody(
              formats.money(due.amountCentavos),
              formats.date(date),
            ),
          ));
        }
      }
      found.sort((a, b) => a.$2.compareTo(b.$2));
      for (final (id, at, title, body) in found.take(_maxPending)) {
        wanted[id] = (when: at, title: title, body: body);
      }
    }

    final stored =
        jsonDecode(await _settings.state(_idsKey) ?? '{}')
            as Map<String, Object?>;
    for (final MapEntry(:key, :value) in stored.entries) {
      final id = int.parse(key);
      // One that already fired stays in the notification shade.
      if (!wanted.containsKey(id) &&
          DateTime.fromMillisecondsSinceEpoch(value! as int).isAfter(now)) {
        await notifications.cancel(id);
      }
    }
    // Remembered first, so a failure part way leaves nothing untracked.
    await _settings.setState(
      _idsKey,
      jsonEncode({
        for (final MapEntry(:key, :value) in wanted.entries)
          '$key': value.when.millisecondsSinceEpoch,
      }),
    );
    for (final MapEntry(:key, :value) in wanted.entries) {
      await notifications.schedule(
        id: key,
        when: value.when,
        title: value.title,
        body: value.body,
      );
    }
  }
}
