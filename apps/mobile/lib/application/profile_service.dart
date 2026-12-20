import 'package:drift/drift.dart';

import '../data/database.dart';

/// Owns `profile` and `app_setting`.
class ProfileService {
  ProfileService(this.db);

  final AppDatabase db;

  static bool isValidUsername(String name) {
    final length = name.trim().length;
    return length >= 2 && length <= 30;
  }

  Stream<ProfileRow?> watchProfile() =>
      db.select(db.profiles).watchSingleOrNull();

  Future<String> username() async =>
      (await db.select(db.profiles).getSingle()).username;

  Future<void> createProfile(String username) {
    final name = username.trim();
    if (!isValidUsername(name)) {
      throw ArgumentError.value(username.length, 'username length');
    }
    return db.runMutation('create', 'profile', () async {
      await db
          .into(db.profiles)
          .insert(
            ProfilesCompanion.insert(
              id: const Value(1),
              username: name,
              createdAt: db.now().toUtc().millisecondsSinceEpoch,
            ),
          );
      return Change(null, entityId: 1, after: {'username': name});
    });
  }

  Future<void> rename(String username) {
    final name = username.trim();
    if (!isValidUsername(name)) {
      throw ArgumentError.value(username.length, 'username length');
    }
    return db.runMutation('update', 'profile', () async {
      final old = await db.select(db.profiles).getSingle();
      await db
          .update(db.profiles)
          .write(ProfilesCompanion(username: Value(name)));
      return Change(
        null,
        entityId: 1,
        before: {'username': old.username},
        after: {'username': name},
      );
    });
  }

  Stream<bool> watchSetupDone() => (db.select(
    db.appSettings,
  )..where((s) => s.key.equals('setup_done'))).watch().map((r) => r.isNotEmpty);

  Future<void> completeSetup() => db.runMutation(
    'settings',
    'setting',
    () async {
      await db
          .into(db.appSettings)
          .insertOnConflictUpdate(
            AppSettingsCompanion.insert(key: 'setup_done', value: '1'),
          );
      return const Change(null, entityId: 'setup_done', after: {'value': '1'});
    },
  );
}
