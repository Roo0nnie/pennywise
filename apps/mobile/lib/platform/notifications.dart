import 'package:flutter/foundation.dart';

/// Local notifications. Budgets (BG-3) provides the Android implementation;
/// goals and recurring use only this interface.
abstract interface class NotificationService {
  /// Returns false when the user refused the permission.
  Future<bool> requestPermission();

  Future<void> show({
    required int id,
    required String title,
    required String body,
    String? payload,
  });

  /// Shows the notification at [when], in device local time. Scheduling the
  /// same [id] again replaces it.
  Future<void> schedule({
    required int id,
    required DateTime when,
    required String title,
    required String body,
    String? payload,
  });

  Future<void> cancel(int id);

  Future<void> cancelAll();
}

/// Used in tests and until the Android implementation is wired in.
class SilentNotificationService implements NotificationService {
  const SilentNotificationService();

  @override
  Future<bool> requestPermission() async => false;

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
  }) async {}

  @override
  Future<void> cancel(int id) async {}

  @override
  Future<void> cancelAll() async {}
}

/// What a real implementation knows beyond posting. Optional, so that fakes
/// need only [NotificationService].
abstract interface class NotificationStatus {
  /// Whether the OS lets the app post, without asking for the permission.
  Future<bool> isEnabled();

  /// Payload of the notification the user tapped. Whoever handles it sets the
  /// value back to null.
  ValueNotifier<String?> get tapped;
}
