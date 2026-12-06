Future<bool> requestPlatformNotificationPermission() async => false;

Future<void> showPlatformInstantNotification({
  required int id,
  required String title,
  required String body,
}) async {}

Future<void> schedulePlatformReminder({
  required int id,
  required String title,
  required String body,
  required DateTime scheduledFor,
}) async {}

Future<void> cancelPlatformReminder(int id) async {}