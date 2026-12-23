import '../data/database.dart';
import '../domain/formats.dart';

/// Which notifications the user wants (ST-4).
class NotificationPrefs {
  const NotificationPrefs({
    this.budgets = true,
    this.bills = true,
    this.goals = true,
    this.defaultLeadDays,
  });

  final bool budgets;
  final bool bills;
  final bool goals;

  /// Reminder that a new recurring schedule starts with, 1 to 7 days before
  /// the due date. Null: new schedules have no reminder until the user adds
  /// one.
  final int? defaultLeadDays;
}

class Preferences {
  const Preferences({
    this.theme = ThemeChoice.dark,
    this.formats = const AppFormats(),
    this.monthStartDay = 1,
    this.notifications = const NotificationPrefs(),
    this.hideHomeAmounts = false,
  });

  /// Whether Home masks every peso amount.
  final bool hideHomeAmounts;

  final NotificationPrefs notifications;

  final ThemeChoice theme;
  final AppFormats formats;

  /// Day the user's month begins, 1 to 28.
  final int monthStartDay;
}

/// The non-secret lock settings. The PIN itself is never in the database.
class LockSettings {
  const LockSettings({
    this.timeout = const Duration(seconds: 60),
    this.biometric = false,
    this.privacy = false,
  });

  static const timeouts = [0, 15, 30, 60, 300];

  /// Idle time before locking. Zero locks as soon as the app is left.
  final Duration timeout;
  final bool biometric;
  final bool privacy;
}

/// Typed accessors for the user preferences kept in `app_setting`.
class SettingsService {
  SettingsService(this.db);

  final AppDatabase db;

  Stream<Preferences> watch() => db.select(db.appSettings).watch().map((rows) {
    final values = {for (final row in rows) row.key: row.value};
    T pick<T extends Enum>(List<T> all, String key, T fallback) =>
        all.where((v) => v.name == values[key]).firstOrNull ?? fallback;
    final startDay = int.tryParse(values['month_start_day'] ?? '') ?? 1;
    final lead = int.tryParse(values['reminder_default_days'] ?? '');
    return Preferences(
      notifications: NotificationPrefs(
        budgets: values['notify_budget'] != 'off',
        bills: values['notify_bills'] != 'off',
        goals: values['notify_goal'] != 'off',
        defaultLeadDays: lead != null && lead >= 1 && lead <= 7 ? lead : null,
      ),
      hideHomeAmounts: values['hide_home_amounts'] == 'on',
      monthStartDay: startDay >= 1 && startDay <= 28 ? startDay : 1,
      theme: pick(ThemeChoice.values, 'theme', ThemeChoice.dark),
      formats: AppFormats(
        dateStyle: pick(DateStyle.values, 'date_style', DateStyle.medium),
        numberStyle: pick(
          NumberStyle.values,
          'number_style',
          NumberStyle.commaDot,
        ),
        firstDayOfWeek:
            int.tryParse(values['first_day_of_week'] ?? '') ?? DateTime.monday,
      ),
    );
  });

  Future<NotificationPrefs> notificationPrefs() async =>
      (await watch().first).notifications;

  Future<void> setNotifyBudgets(bool on) => _set('notify_budget', _onOff(on));

  Future<void> setNotifyBills(bool on) => _set('notify_bills', _onOff(on));

  Future<void> setNotifyGoals(bool on) => _set('notify_goal', _onOff(on));

  /// 1 to 7 days, or null for no default reminder.
  Future<void> setDefaultReminderDays(int? days) {
    if (days != null && (days < 1 || days > 7)) {
      throw ArgumentError('not a lead time');
    }
    return _set('reminder_default_days', days == null ? 'none' : '$days');
  }

  Future<void> setTheme(ThemeChoice value) => _set('theme', value.name);

  Future<void> setDateStyle(DateStyle value) => _set('date_style', value.name);

  Future<void> setNumberStyle(NumberStyle value) =>
      _set('number_style', value.name);

  Future<void> setFirstDayOfWeek(int weekday) {
    if (weekday < DateTime.monday || weekday > DateTime.sunday) {
      throw ArgumentError('not a weekday');
    }
    return _set('first_day_of_week', '$weekday');
  }

  Stream<LockSettings> watchLock() =>
      db.select(db.appSettings).watch().map((rows) {
        final values = {for (final row in rows) row.key: row.value};
        final seconds = int.tryParse(values['lock_timeout_seconds'] ?? '');
        return LockSettings(
          timeout: Duration(
            seconds: LockSettings.timeouts.contains(seconds) ? seconds! : 60,
          ),
          biometric: values['lock_biometric'] == 'on',
          privacy: values['privacy_mode'] == 'on',
        );
      });

  /// Records that the lock was enabled, changed or disabled. Disabling also
  /// turns biometric unlock off.
  Future<void> setAppLock(bool enabled) => db.transaction(() async {
    await _set('app_lock', _onOff(enabled));
    if (!enabled) await setBiometricUnlock(false);
  });

  Future<void> setLockTimeout(int seconds) {
    if (!LockSettings.timeouts.contains(seconds)) {
      throw ArgumentError('not a timeout option');
    }
    return _set('lock_timeout_seconds', '$seconds');
  }

  Future<void> setBiometricUnlock(bool enabled) =>
      _set('lock_biometric', _onOff(enabled));

  Future<void> setPrivacyMode(bool enabled) =>
      _set('privacy_mode', _onOff(enabled));

  /// A view toggle flipped often, so it is not audited.
  Future<void> setHideHomeAmounts(bool hide) =>
      setState('hide_home_amounts', _onOff(hide));

  static String _onOff(bool value) => value ? 'on' : 'off';

  Future<void> setMonthStartDay(int day) {
    if (day < 1 || day > 28) throw ArgumentError('not a month start day');
    return _set('month_start_day', '$day');
  }

  /// App bookkeeping the user never edits, so it is not audited.
  Future<String?> state(String key) async => (await (db.select(
    db.appSettings,
  )..where((s) => s.key.equals(key))).getSingleOrNull())?.value;

  Future<void> setState(String key, String value) => db
      .into(db.appSettings)
      .insertOnConflictUpdate(
        AppSettingsCompanion.insert(key: key, value: value),
      );

  Future<void> _set(String key, String value) =>
      db.runMutation('settings', 'setting', () async {
        final old = await (db.select(
          db.appSettings,
        )..where((s) => s.key.equals(key))).getSingleOrNull();
        await db
            .into(db.appSettings)
            .insertOnConflictUpdate(
              AppSettingsCompanion.insert(key: key, value: value),
            );
        return Change(
          null,
          entityId: key,
          before: old == null ? null : {'value': old.value},
          after: {'value': value},
        );
      });
}
