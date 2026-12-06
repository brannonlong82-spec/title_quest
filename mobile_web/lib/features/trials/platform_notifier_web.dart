import 'dart:js_interop';
import 'package:web/web.dart' as web;

Future<bool> requestPlatformNotificationPermission() async {
  try {
    final current = web.Notification.permission;
    if (current == 'granted') return true;
    if (current == 'denied') return false;
    final perm = await web.Notification.requestPermission().toDart;
    return perm.toDart == 'granted';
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
    if (web.Notification.permission != 'granted') return;
    web.Notification(
      title,
      web.NotificationOptions(
        body: body,
        tag: 'tq_reminder_$id',
      ),
    );
  } catch (_) {}
}

Future<void> schedulePlatformReminder({
  required int id,
  required String title,
  required String body,
  required DateTime scheduledFor,
}) async {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final targetDay = DateTime(scheduledFor.year, scheduledFor.month, scheduledFor.day);
  if (!targetDay.isAfter(today)) {
    await showPlatformInstantNotification(id: id, title: title, body: body);
  }
}

Future<void> cancelPlatformReminder(int id) async {}