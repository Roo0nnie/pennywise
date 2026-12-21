import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The database is reported as large from this size (PRD: 500 MB).
const databaseWarnBytes = 500 * 1024 * 1024;

/// Keep in step with `version` in pubspec.yaml, or pass
/// `--dart-define=PW_APP_VERSION=...` to a build.
const appVersion = String.fromEnvironment(
  'PW_APP_VERSION',
  defaultValue: '1.0.0+1',
);

/// Erases everything and returns the app to onboarding. Overridden by the app
/// shell, which owns the database connection and the store.
final eraseAllProvider = Provider<Future<void> Function()>(
  (ref) => throw UnimplementedError('erase is not wired'),
);

/// The database file, for its size. Overridden by the app shell.
final databaseFileProvider = Provider<File?>((ref) => null);

/// Size on disk of the database and its write-ahead files.
Future<int> databaseBytes(File file) async {
  var total = 0;
  for (final suffix in ['', '-wal', '-shm', '-journal']) {
    final part = File('${file.path}$suffix');
    if (await part.exists()) total += await part.length();
  }
  return total;
}

final databaseBytesProvider = FutureProvider.autoDispose<int>((ref) async {
  final file = ref.watch(databaseFileProvider);
  return file == null ? 0 : databaseBytes(file);
});

/// Megabytes with one decimal, for display.
String megabytes(int bytes) => (bytes / (1024 * 1024)).toStringAsFixed(1);
