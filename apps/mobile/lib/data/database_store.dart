import 'dart:io';
import 'dart:math';

import 'package:drift/drift.dart' show QueryExecutor;
import 'package:drift/native.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'database.dart';

/// Where the database key lives. An interface so tests and a future iOS port
/// can swap the platform part.
abstract interface class KeyStore {
  Future<String?> read();
  Future<void> write(String key);
  Future<void> delete();
}

/// Android Keystore backed storage.
class SecureKeyStore implements KeyStore {
  const SecureKeyStore();

  static const _storage = FlutterSecureStorage();
  static const _name = 'pw_db_key';

  @override
  Future<String?> read() => _storage.read(key: _name);

  @override
  Future<void> write(String key) => _storage.write(key: _name, value: key);

  @override
  Future<void> delete() => _storage.delete(key: _name);
}

/// The database cannot be read: damaged, or its key is gone.
class DatabaseUnreadable implements Exception {}

/// Creates, opens, checks and erases the encrypted database file.
class DatabaseStore {
  DatabaseStore({
    required this.file,
    required this.keys,
    this.onErase = const [],
    this.build = AppDatabase.new,
  });

  /// Builds the database, so tests can force a failing upgrade.
  final AppDatabase Function(QueryExecutor executor) build;

  /// Cancels scheduled jobs and notifications. Features that schedule
  /// anything register themselves here.
  final List<Future<void> Function()> onErase;

  final File file;
  final KeyStore keys;

  Future<AppDatabase> open() async {
    var key = await keys.read();
    if (key == null) {
      // A file without its key can never be read again.
      if (file.existsSync()) throw DatabaseUnreadable();
      key = _newKey();
      await keys.write(key);
    }
    AppDatabase? db;
    try {
      db = build(encryptedExecutor(file, key));
      // The first statement also runs any pending migration.
      await _checkIntegrity(db);
    } on MigrationFailed {
      await db?.close();
      rethrow;
    } catch (_) {
      await db?.close();
      throw DatabaseUnreadable();
    }
    return db;
  }

  /// Removes the database and its key. Nothing is recoverable afterwards.
  Future<void> erase() async {
    for (final cancel in onErase) {
      await cancel();
    }
    for (final suffix in ['', '-wal', '-shm', '-journal']) {
      final part = File('${file.path}$suffix');
      if (part.existsSync()) await part.delete();
    }
    await keys.delete();
  }

  static NativeDatabase encryptedExecutor(File file, String key) =>
      NativeDatabase(
        file,
        setup: (raw) {
          // Never write money data in the clear if the cipher is missing.
          if (raw.select('PRAGMA cipher_version').isEmpty) {
            throw StateError('SQLCipher is not available');
          }
          raw.execute('PRAGMA key = "x\'$key\'"');
          // The background job may be writing at the same moment.
          raw.execute('PRAGMA busy_timeout = 2000');
        },
      );

  static Future<void> _checkIntegrity(AppDatabase db) async {
    final cipher = await db.customSelect('PRAGMA cipher_integrity_check').get();
    final sqlite = await db.customSelect('PRAGMA integrity_check').get();
    if (cipher.isNotEmpty || sqlite.single.data.values.single != 'ok') {
      throw DatabaseUnreadable();
    }
  }

  static String _newKey() {
    final random = Random.secure();
    return List.generate(
      32,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }
}
