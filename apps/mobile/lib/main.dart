import 'package:flutter/material.dart';

import 'app.dart';
import 'application/providers.dart';
import 'platform/recurring_worker.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const jobs = WorkmanagerJobs();
  runApp(
    PennyWiseApp(
      store: await openStore(
        onErase: [jobs.cancel, recurringNotifications().cancelAll],
      ),
      overrides: [recurringJobsProvider.overrideWithValue(jobs)],
    ),
  );
}
