import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'constants.dart';

/// Thin wrapper over flutter_local_notifications for the two battery alerts.
///
/// The notification CHANNEL is created once here and also (defensively) by the
/// native worker, so background alerts work even if Dart never ran. On
/// Android 13+ the POST_NOTIFICATIONS runtime permission is requested from the
/// app screen; if the user refuses, these calls simply no-op — everything else
/// keeps working.
class Notifications {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static bool _inited = false;

  static Future<void> init() async {
    if (_inited) return;
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    await _plugin.initialize(
      settings: const InitializationSettings(android: android),
    );
    // Create the channel explicitly (id must match the native worker's).
    const channel = AndroidNotificationChannel(
      Config.channelId,
      Config.channelName,
      description: 'Low and full battery alerts for the MiFi',
      importance: Importance.high,
    );
    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(channel);
    _inited = true;
  }

  /// Ask for POST_NOTIFICATIONS (Android 13+). Returns granted/denied; a denial
  /// is fine — callers must keep working.
  static Future<bool> requestPermission() async {
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android == null) return false;
    final granted = await android.requestNotificationsPermission();
    return granted ?? false;
  }

  static Future<bool> areEnabled() async {
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android == null) return false;
    return (await android.areNotificationsEnabled()) ?? false;
  }

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      Config.channelId,
      Config.channelName,
      channelDescription: 'Low and full battery alerts for the MiFi',
      importance: Importance.high,
      priority: Priority.high,
      category: AndroidNotificationCategory.status,
    ),
  );

  static Future<void> showLow(int percent) async {
    try {
      await _plugin.show(
        id: Config.notifLowId,
        title: 'MiFi battery low',
        body: 'Battery at $percent% and not charging — plug it in.',
        notificationDetails: _details,
      );
    } catch (e) {
      debugPrint('showLow failed: $e');
    }
  }

  static Future<void> showFull() async {
    try {
      await _plugin.show(
        id: Config.notifFullId,
        title: 'MiFi fully charged',
        body: 'Battery at 100% — you can unplug it.',
        notificationDetails: _details,
      );
    } catch (e) {
      debugPrint('showFull failed: $e');
    }
  }
}
