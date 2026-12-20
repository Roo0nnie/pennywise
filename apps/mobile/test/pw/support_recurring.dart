import 'package:mobile/application/recurring_jobs.dart';
import 'package:mobile/platform/notifications.dart';

export 'package:mobile/domain/formats.dart' show DateStyle;

/// Keeps what would be pending on the device.
class FakeNotifications implements NotificationService {
  final pending = <int, ({DateTime when, String title, String body})>{};
  bool granted = true;
  int requests = 0;

  @override
  Future<bool> requestPermission() async {
    requests++;
    return granted;
  }

  @override
  Future<void> show({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {}

  @override
  Future<void> schedule({
    required int id,
    required DateTime when,
    required String title,
    required String body,
    String? payload,
  }) async => pending[id] = (when: when, title: title, body: body);

  @override
  Future<void> cancel(int id) async => pending.remove(id);

  @override
  Future<void> cancelAll() async => pending.clear();
}

class FakeJobs implements RecurringJobs {
  int registered = 0;

  @override
  Future<void> register() async => registered++;

  @override
  Future<void> cancel() async {}
}
