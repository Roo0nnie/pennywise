import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'application/lock/lock_providers.dart';
import 'data/database_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final directory = await getApplicationSupportDirectory();
  runApp(
    PennyWiseApp(
      store: DatabaseStore(
        file: File(p.join(directory.path, 'pennywise.db')),
        keys: const SecureKeyStore(),
        onErase: const [eraseAppLock],
      ),
      overrides: androidLockOverrides(),
    ),
  );
}
