import '../data/database.dart';
import '../domain/formats.dart';

class Preferences {
  const Preferences({
    this.theme = ThemeChoice.system,
    this.formats = const AppFormats(),
    this.monthStartDay = 1,
  });

  final ThemeChoice theme;
  final AppFormats formats;

  /// Day the user's month begins, 1 to 28.
  final int monthStartDay;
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
    return Preferences(
      monthStartDay: startDay >= 1 && startDay <= 28 ? startDay : 1,
      theme: pick(ThemeChoice.values, 'theme', ThemeChoice.system),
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

  Future<void> setMonthStartDay(int day) {
    if (day < 1 || day > 28) throw ArgumentError('not a month start day');
    return _set('month_start_day', '$day');
  }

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
