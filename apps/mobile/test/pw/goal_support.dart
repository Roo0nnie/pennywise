import 'package:mobile/platform/notifications.dart';

class FakeNotifications extends SilentNotificationService {
  FakeNotifications({this.allowed = true});

  bool allowed;
  bool failing = false;
  final shown = <({int id, String title, String body})>[];
  final cancelled = <int>[];

  @override
  Future<bool> requestPermission() async => allowed;

  @override
  Future<void> show({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    if (failing) throw StateError('no notification channel');
    shown.add((id: id, title: title, body: body));
  }

  @override
  Future<void> cancel(int id) async => cancelled.add(id);
}
