import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../../core/api_client.dart';
import 'platform_notifier_stub.dart'
    if (dart.library.js_interop) 'platform_notifier_web.dart'
    if (dart.library.io) 'platform_notifier_mobile.dart' as notifier;

class EventReminderStore {
  static final EventReminderStore instance = EventReminderStore._();
  EventReminderStore._();

  final Set<String> _watchedIds = <String>{};
  final Map<String, JsonObj> _watchedMeta = <String, JsonObj>{};
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  String eventKey(JsonObj ev) {
    final String id = (ev['id'] ?? ev['akc_event_number'] ?? '').toString().trim();
    if (id.isNotEmpty) return id;
    final String title = (ev['title'] ?? '').toString().trim().toLowerCase();
    final String dates = (ev['date_range'] ?? ev['start_date'] ?? '').toString().trim().toLowerCase();
    return '$title|$dates';
  }

  bool isWatched(JsonObj ev) => _watchedIds.contains(eventKey(ev));

  int get watchedCount => _watchedIds.length;

  List<JsonObj> get watchedEvents => _watchedMeta.values.toList();

  void toggleWatch(JsonObj ev) {
    final String key = eventKey(ev);
    if (_watchedIds.contains(key)) {
      _watchedIds.remove(key);
      _watchedMeta.remove(key);
    } else {
      _watchedIds.add(key);
      _watchedMeta[key] = JsonObj.from(ev);
    }
    revision.value++;
  }

  String reminderSummary(JsonObj ev) {
    final DateTime now = DateTime.now();
    final DateTime today = DateTime(now.year, now.month, now.day);

    final DateTime? openDate = _parseDate(ev['entries_open_at'] ?? ev['opens_in'] ?? ev['date_range']);
    final DateTime? closeDate = _parseDate(ev['entries_close_at'] ?? ev['closes_in']);

    final List<String> parts = [];

    if (openDate != null) {
      final int daysToOpen = openDate.difference(today).inDays;
      if (daysToOpen > 0) {
        parts.add('Opens in ${daysToOpen}d (${_fmtShort(openDate)})');
      } else if (daysToOpen == 0) {
        parts.add('Entries Open Today!');
      } else {
        parts.add('Opened ${_fmtShort(openDate)}');
      }
    }

    if (closeDate != null) {
      final int daysToClose = closeDate.difference(today).inDays;
      if (daysToClose < 0) {
        parts.add('Entries Closed (${_fmtShort(closeDate)})');
      } else if (daysToClose == 0) {
        parts.add('Closes Today!');
      } else if (daysToClose <= 7) {
        parts.add('Closing Soon: ${daysToClose}d left (${_fmtShort(closeDate)})');
      } else {
        parts.add('Closes ${_fmtShort(closeDate)} (${daysToClose}d)');
      }
    } else {
      final String rawClose = (ev['closes_in'] ?? '').toString().trim();
      if (rawClose.isNotEmpty) {
        parts.add(rawClose);
      }
    }

    if (parts.isEmpty) {
      return 'Opening & Closing alerts active when watched';
    }
    return parts.join(' • ');
  }

  DateTime? _parseDate(dynamic raw) {
    if (raw == null) return null;
    if (raw is DateTime) return DateTime(raw.year, raw.month, raw.day);
    final String s = raw is Map || raw is List ? jsonEncode(raw) : raw.toString().trim();
    if (s.isEmpty) return null;

    final DateTime? iso = DateTime.tryParse(s);
    if (iso != null) {
      return DateTime(iso.year, iso.month, iso.day);
    }

    const Map<String, int> months = <String, int>{
      'jan': 1, 'january': 1,
      'feb': 2, 'february': 2,
      'mar': 3, 'march': 3,
      'apr': 4, 'april': 4,
      'may': 5,
      'jun': 6, 'june': 6,
      'jul': 7, 'july': 7,
      'aug': 8, 'august': 8,
      'sep': 9, 'sept': 9, 'september': 9,
      'oct': 10, 'october': 10,
      'nov': 11, 'november': 11,
      'dec': 12, 'december': 12,
    };

    final RegExp re = RegExp(
      r'\b(jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|jun(?:e)?|jul(?:y)?|aug(?:ust)?|sep(?:t|tember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)\s+(\d{1,2})(?:,\s*(20\d{2}))?',
      caseSensitive: false,
    );
    final RegExpMatch? m = re.firstMatch(s);
    if (m == null) return null;

    final int mo = months[m.group(1)!.toLowerCase()] ?? 1;
    final int da = int.tryParse(m.group(2) ?? '') ?? 1;
    final DateTime now = DateTime.now();
    int yr = m.group(3) != null ? (int.tryParse(m.group(3)!) ?? now.year) : now.year;
    if (m.group(3) == null && mo < now.month - 2) {
      yr += 1;
    }
    return DateTime(yr, mo, da);
  }

  String _fmtShort(DateTime d) {
    const List<String> m = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${m[(d.month - 1).clamp(0, 11)]} ${d.day}';
  }

  int _stableId(String key, String suffix) {
    final int hash = '$key|$suffix'.codeUnits.fold<int>(7, (int acc, int c) => (acc * 31 + c) & 0x7fffffff);
    return 100000 + (hash % 800000000);
  }

  Future<bool> toggleWatchWithNotification(JsonObj ev) async {
    final String key = eventKey(ev);
    final bool willWatch = !_watchedIds.contains(key);
    toggleWatch(ev);

    final int openId = _stableId(key, 'open');
    final int closeId = _stableId(key, 'close');

    if (!willWatch) {
      await notifier.cancelPlatformReminder(openId);
      await notifier.cancelPlatformReminder(closeId);
      return false;
    }

    final bool granted = await notifier.requestPlatformNotificationPermission();
    final String evTitle = (ev['title'] ?? 'Upcoming Trial').toString();
    final DateTime? openDate = _parseDate(ev['entries_open_at'] ?? ev['opens_in']);
    final DateTime? closeDate = _parseDate(ev['entries_close_at'] ?? ev['closes_in']);

    if (openDate != null) {
      final DateTime alertAt = DateTime(openDate.year, openDate.month, openDate.day, 9, 0).subtract(const Duration(days: 3));
      await notifier.schedulePlatformReminder(
        id: openId,
        title: 'Entries Opening Soon: $evTitle',
        body: 'Entries open ${_fmtShort(openDate)}. Watch your entry window.',
        scheduledFor: alertAt,
      );
    }

    if (closeDate != null) {
      final DateTime alertAt = DateTime(closeDate.year, closeDate.month, closeDate.day, 9, 0).subtract(const Duration(days: 2));
      await notifier.schedulePlatformReminder(
        id: closeId,
        title: 'Entries Closing Soon: $evTitle',
        body: 'Entries close ${_fmtShort(closeDate)}. Submit entries before closing.',
        scheduledFor: alertAt,
      );
    }

    if (granted && openDate == null && closeDate == null && !kIsWeb) {
      final String sum = reminderSummary(ev);
      await notifier.showPlatformInstantNotification(
        id: openId,
        title: 'Watching Trial: $evTitle',
        body: '$evTitle — $sum',
      );
    }

    return granted;
  }

  Future<void> notifyAgentAlerts(List<dynamic> alerts) async {
    if (alerts.isEmpty) return;
    int shown = 0;
    for (final raw in alerts) {
      if (shown >= 3) break;
      if (raw is! Map) continue;
      final title = (raw['title'] ?? 'Fast-Fill Trial Match').toString();
      final reason = (raw['reason'] ?? 'Matches your dogs and fills quickly').toString();
      final closes = (raw['closes_in'] ?? '').toString();
      final msg = closes.isNotEmpty ? '$title: $reason ($closes)' : '$title: $reason';
      try {
        await notifier.showPlatformInstantNotification(
          id: 900000 + shown,
          title: 'Fast-Fill Event Alert',
          body: msg,
        );
      } catch (_) {}
      shown++;
    }
  }
}