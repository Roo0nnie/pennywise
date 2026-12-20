import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../l10n/l10n.dart';
import 'notifications.dart';

/// [NotificationService] on Android, with flutter_local_notifications.
class LocalNotificationService
    implements NotificationService, NotificationStatus {
  LocalNotificationService();

  static const _channelId = 'pw_alerts';
  static const _icon = 'ic_stat_pw';

  final _plugin = FlutterLocalNotificationsPlugin();
  Future<void>? _started;

  @override
  final tapped = ValueNotifier<String?>(null);

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  /// Every method waits for this, so callers need not order their calls.
  Future<void> start() => _started ??= _start();

  Future<void> _start() async {
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings(_icon),
      ),
      onDidReceiveNotificationResponse: (response) =>
          tapped.value = response.payload,
    );
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp ?? false) {
      tapped.value = launch!.notificationResponse?.payload;
    }
  }

  NotificationDetails get _details => NotificationDetails(
    android: AndroidNotificationDetails(
      _channelId,
      deviceLocalizations().pwBgtChannel,
      importance: Importance.high,
      priority: Priority.high,
      // Amounts stay off the lock screen.
      visibility: NotificationVisibility.private,
    ),
  );

  @override
  Future<bool> requestPermission() async {
    await start();
    return await _android?.requestNotificationsPermission() ?? false;
  }

  @override
  Future<bool> isEnabled() async {
    await start();
    return await _android?.areNotificationsEnabled() ?? false;
  }

  @override
  Future<void> show({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    await start();
    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: _details,
      payload: payload,
    );
  }

  /// Exact only if the OS already allows it; the app does not ask for the
  /// exact-alarm permission, so delivery is normally inexact. A time in the
  /// past schedules nothing.
  @override
  Future<void> schedule({
    required int id,
    required DateTime when,
    required String title,
    required String body,
    String? payload,
  }) async {
    await start();
    await _plugin.cancel(id: id);
    if (!when.isAfter(DateTime.now())) return;
    final exact = await _android?.canScheduleExactNotifications() ?? false;
    await _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      // The same instant in UTC, so no time zone database is needed.
      scheduledDate: tz.TZDateTime.from(when, tz.UTC),
      notificationDetails: _details,
      androidScheduleMode: exact
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle,
      payload: payload,
    );
  }

  @override
  Future<void> cancel(int id) async {
    await start();
    await _plugin.cancel(id: id);
  }

  @override
  Future<void> cancelAll() async {
    await start();
    await _plugin.cancelAll();
  }
}
