import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
bool _initialized = false;

Future<void> _ensureInitialized() async {
  if (_initialized) return;
  tz.initializeTimeZones();
  const android = AndroidInitializationSettings('@mipmap/ic_launcher');
  const darwin = DarwinInitializationSettings();
  await _plugin.initialize(
    settings: const InitializationSettings(android: android, iOS: darwin, macOS: darwin),
  );
  _initialized = true;
}

Future<bool> requestPlatformNotificationPermission() async {
  try {
    await _ensureInitialized();
    final androidImpl = _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    final androidGranted = await androidImpl?.requestNotificationsPermission();

    final iosImpl = _plugin
        .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    final iosGranted = await iosImpl?.requestPermissions(alert: true, badge: true, sound: true);

    return (androidGranted ?? true) && (iosGranted ?? true);
  } catch (_) {
    return false;
  }
}

Future<void> showPlatformInstantNotification({
  required int id,
  required String title,
  required String body,
}) async {
  try {
    await _ensureInitialized();
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'title_quest_entries',
        'Trial Entry Reminders',
        channelDescription: 'Reminders before trial entries open and close',
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
    );
    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: details,
    );
  } catch (_) {}
}

Future<void> schedulePlatformReminder({
  required int id,
  required String title,
  required String body,
  required DateTime scheduledFor,
}) async {
  try {
    await _ensureInitialized();
    if (!scheduledFor.isAfter(DateTime.now())) {
      await showPlatformInstantNotification(id: id, title: title, body: body);
      return;
    }
    final tzDate = tz.TZDateTime.from(scheduledFor, tz.local);
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'title_quest_entries',
        'Trial Entry Reminders',
        channelDescription: 'Reminders before trial entries open and close',
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
    );
    await _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: tzDate,
      notificationDetails: details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
  } catch (_) {}
}

Future<void> cancelPlatformReminder(int id) async {
  try {
    await _ensureInitialized();
    await _plugin.cancel(id: id);
  } catch (_) {}
}