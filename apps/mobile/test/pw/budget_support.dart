import 'package:flutter/foundation.dart';
import 'package:mobile/platform/notifications.dart';

class Shown {
  const Shown(this.id, this.title, this.body, this.payload);

  final int id;
  final String title;
  final String body;
  final String? payload;
}

/// Records what would reach the OS.
class FakeNotifications implements NotificationService, NotificationStatus {
  bool allowed = true;
  bool fail = false;
  int requests = 0;
  final shown = <Shown>[];
  final cancelled = <int>[];

  List<String> get titles => [for (final s in shown) s.title];

  @override
  final tapped = ValueNotifier<String?>(null);

  @override
  Future<bool> requestPermission() async {
    requests++;
    return allowed;
  }

  @override
  Future<bool> isEnabled() async => allowed;

  @override
  Future<void> show({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    if (fail) throw StateError('no notifications');
    shown.add(Shown(id, title, body, payload));
  }

  @override
  Future<void> schedule({
    required int id,
    required DateTime when,
    required String title,
    required String body,
    String? payload,
  }) async {}

  @override
  Future<void> cancel(int id) async => cancelled.add(id);

  @override
  Future<void> cancelAll() async {}
}
