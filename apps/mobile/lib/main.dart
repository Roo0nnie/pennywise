import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'application/lock/lock_providers.dart';
import 'application/providers.dart';
import 'data/database_store.dart';
import 'platform/local_notifications.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final directory = await getApplicationSupportDirectory();
  final notifications = LocalNotificationService();
  // Reads the tap that launched the app; it must not delay the first frame.
  unawaited(notifications.start());
  runApp(
    PennyWiseApp(
      store: DatabaseStore(
        file: File(p.join(directory.path, 'pennywise.db')),
        keys: const SecureKeyStore(),
        onErase: [eraseAppLock, notifications.cancelAll],
      ),
      overrides: [
        ...androidLockOverrides(),
        notificationServiceProvider.overrideWithValue(notifications),
      ],
    ),
  );
}
