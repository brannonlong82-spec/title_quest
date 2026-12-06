import 'package:flutter/material.dart';
import '../../core/api_client.dart';
import 'event_reminders.dart';

class EventsCalendarView extends StatefulWidget {
  final List<JsonObj> events;
  final List<JsonObj> scheduledRuns;
  final List<dynamic> dogs;
  final Future<void> Function(JsonObj event) onOpenEvent;

  const EventsCalendarView({
    super.key,
    required this.events,
    required this.scheduledRuns,
    required this.dogs,
    required this.onOpenEvent,
  });

  @override
  State<EventsCalendarView> createState() => _EventsCalendarViewState();
}

enum _CalStatus { registered, unregistered, closed }

class _CalendarEventEntry {
  final JsonObj rawEvent;
  final String title;
  final String subtitle;
  final DateTime startDate;
  final DateTime endDate;
  final _CalStatus status;
  final List<String> neededDogs;
  final List<String> sports;

  const _CalendarEventEntry({
    required this.rawEvent,
    required this.title,
    required this.subtitle,
    required this.startDate,
    required this.endDate,
    required this.status,
    required this.neededDogs,
    required this.sports,
  });
}

class _EventsCalendarViewState extends State<EventsCalendarView> {
  static const Map<String, int> _months = <String, int>{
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

  DateTime _focusedMonth = DateTime(DateTime.now().year, DateTime.now().month, 1);
  DateTime _selectedDay = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
  String _statusFilter = 'all'; // 'all', 'registered', 'unregistered', 'closed'

  DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  int _inferYearForMonth(int month, DateTime now) {
    int year = now.year;
    if (month < now.month - 2) {
      year = now.year + 1;
    }
    return year;
  }

  List<DateTime> _parseDatesFromRange(String rawRange, DateTime fallbackStart) {
    final String text = rawRange.trim();
    if (text.isEmpty) {
      return [fallbackStart, fallbackStart];
    }

    // Match ISO dates like 2027-03-13
    final RegExp isoRe = RegExp(r'(\d{4})-(\d{1,2})-(\d{1,2})');
    final Iterable<RegExpMatch> isoMatches = isoRe.allMatches(text);
    if (isoMatches.isNotEmpty) {
      final List<DateTime> parsed = [];
      for (final RegExpMatch m in isoMatches) {
        final int y = int.tryParse(m.group(1) ?? '') ?? fallbackStart.year;
        final int mo = int.tryParse(m.group(2) ?? '') ?? fallbackStart.month;
        final int da = int.tryParse(m.group(3) ?? '') ?? fallbackStart.day;
        if (mo >= 1 && mo <= 12 && da >= 1 && da <= 31) {
          parsed.add(DateTime(y, mo, da));
        }
      }
      if (parsed.isNotEmpty) {
        parsed.sort();
        return [parsed.first, parsed.last];
      }
    }

    // Match month names + day numbers, e.g., "Mar 13-14, 2027" or "Jan 9 - Jan 11, 2027"
    final DateTime now = DateTime.now();
    final RegExp yearRe = RegExp(r'\b(20\d{2})\b');
    final RegExpMatch? yearMatch = yearRe.firstMatch(text);
    int explicitYear = yearMatch != null ? (int.tryParse(yearMatch.group(1)!) ?? now.year) : 0;

    final RegExp monthRe = RegExp(
      r'\b(jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|jun(?:e)?|jul(?:y)?|aug(?:ust)?|sep(?:t|tember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)\b',
      caseSensitive: false,
    );
    final List<RegExpMatch> monthMatches = monthRe.allMatches(text).toList();

    if (monthMatches.isNotEmpty) {
      final int firstMonth = _months[monthMatches.first.group(1)!.toLowerCase()] ?? now.month;
      final int year = explicitYear > 0 ? explicitYear : _inferYearForMonth(firstMonth, now);

      final int firstMonthStartIdx = monthMatches.first.end;
      final int firstMonthEndIdx = monthMatches.length > 1 ? monthMatches[1].start : text.length;
      final String firstSegment = text.substring(firstMonthStartIdx, firstMonthEndIdx);

      final List<int> firstDays = RegExp(r'\b(\d{1,2})\b')
          .allMatches(firstSegment)
          .map((RegExpMatch m) => int.tryParse(m.group(1)!) ?? -1)
          .where((int d) => d >= 1 && d <= 31)
          .toList();

      if (firstDays.isNotEmpty) {
        final DateTime start = DateTime(year, firstMonth, firstDays.first);
        DateTime end = DateTime(year, firstMonth, firstDays.last);

        if (monthMatches.length > 1) {
          final int secondMonth = _months[monthMatches[1].group(1)!.toLowerCase()] ?? firstMonth;
          final int secondYear = explicitYear > 0 ? explicitYear : _inferYearForMonth(secondMonth, now);
          final String secondSegment = text.substring(monthMatches[1].end);
          final List<int> secondDays = RegExp(r'\b(\d{1,2})\b')
              .allMatches(secondSegment)
              .map((RegExpMatch m) => int.tryParse(m.group(1)!) ?? -1)
              .where((int d) => d >= 1 && d <= 31)
              .toList();
          if (secondDays.isNotEmpty) {
            end = DateTime(secondYear, secondMonth, secondDays.last);
          }
        }

        if (end.isBefore(start)) {
          end = start;
        }
        return [start, end];
      }
    }

    return [fallbackStart, fallbackStart];
  }

  bool _isEventClosed(JsonObj ev, DateTime endDate, DateTime today) {
    if (endDate.isBefore(today)) {
      return true;
    }
    final String closesText = (ev['closes_in'] ?? '').toString().toLowerCase();
    if (closesText.contains('closed')) {
      return true;
    }
    final RegExp closeDateRe = RegExp(
      r'\b(jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|jun(?:e)?|jul(?:y)?|aug(?:ust)?|sep(?:t|tember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)\s+(\d{1,2})(?:,\s*(20\d{2}))?',
      caseSensitive: false,
    );
    final RegExpMatch? m = closeDateRe.firstMatch(closesText);
    if (m != null) {
      final int mo = _months[m.group(1)!.toLowerCase()] ?? today.month;
      final int da = int.tryParse(m.group(2) ?? '') ?? today.day;
      final int yr = m.group(3) != null ? (int.tryParse(m.group(3)!) ?? today.year) : _inferYearForMonth(mo, today);
      if (da >= 1 && da <= 31) {
        final DateTime closeDay = DateTime(yr, mo, da);
        if (closeDay.isBefore(today)) {
          return true;
        }
      }
    }
    return false;
  }

  List<_CalendarEventEntry> _buildEntries() {
    final DateTime today = _dateOnly(DateTime.now());
    final Set<String> scheduledTitles = widget.scheduledRuns
        .map((JsonObj r) => (r['event_name'] ?? '').toString().trim().toLowerCase())
        .where((String s) => s.isNotEmpty)
        .toSet();

    final List<_CalendarEventEntry> results = [];

    for (int i = 0; i < widget.events.length; i++) {
      final JsonObj ev = widget.events[i];
      if (ev['data_source'] == 'live_portal_link') continue;

      final String title = (ev['title'] ?? 'Upcoming Event').toString().trim();
      final String subtitle = '${ev['host_club'] ?? ''} • ${ev['city_state'] ?? ''}'.trim();
      final String dateRangeText = (ev['date_range'] ?? '').toString();

      final DateTime fallback = _dateOnly(today.add(Duration(days: (i * 9) + 5)));
      final List<DateTime> span = _parseDatesFromRange(dateRangeText, fallback);
      final DateTime start = _dateOnly(span[0]);
      final DateTime end = _dateOnly(span[1]);

      final bool isRegistered = scheduledTitles.contains(title.toLowerCase());
      final bool isClosed = _isEventClosed(ev, end, today);

      final _CalStatus status = isRegistered
          ? _CalStatus.registered
          : (isClosed ? _CalStatus.closed : _CalStatus.unregistered);

      final List<String> neededDogs = (ev['needed_for_dogs'] as List<dynamic>? ?? const [])
          .map((dynamic d) => d.toString())
          .toList();
      final List<String> sports = (ev['sports_offered'] as List<dynamic>? ?? const [])
          .map((dynamic s) => s.toString())
          .toList();

      results.add(
        _CalendarEventEntry(
          rawEvent: ev,
          title: title,
          subtitle: subtitle,
          startDate: start,
          endDate: end,
          status: status,
          neededDogs: neededDogs,
          sports: sports,
        ),
      );
    }

    results.sort((_CalendarEventEntry a, _CalendarEventEntry b) => a.startDate.compareTo(b.startDate));
    return results;
  }

  List<_CalendarEventEntry> _entriesOnDay(DateTime day, List<_CalendarEventEntry> all) {
    final DateTime d = _dateOnly(day);
    return all.where((_CalendarEventEntry item) {
      if (_statusFilter == 'registered' && item.status != _CalStatus.registered) return false;
      if (_statusFilter == 'unregistered' && item.status != _CalStatus.unregistered) return false;
      if (_statusFilter == 'closed' && item.status != _CalStatus.closed) return false;
      if (_statusFilter == 'watched' && !EventReminderStore.instance.isWatched(item.rawEvent)) return false;
      return !d.isBefore(item.startDate) && !d.isAfter(item.endDate);
    }).toList();
  }

  Color _statusColor(_CalStatus status) {
    switch (status) {
      case _CalStatus.registered:
        return const Color(0xFF15803D); // Green
      case _CalStatus.unregistered:
        return const Color(0xFFD97706); // Amber / Yellow
      case _CalStatus.closed:
        return const Color(0xFFDC2626); // Red
    }
  }

  Color _statusBg(_CalStatus status) {
    switch (status) {
      case _CalStatus.registered:
        return const Color(0xFFDCFCE7);
      case _CalStatus.unregistered:
        return const Color(0xFFFEF3C7);
      case _CalStatus.closed:
        return const Color(0xFFFEE2E2);
    }
  }

  String _statusLabel(_CalStatus status) {
    switch (status) {
      case _CalStatus.registered:
        return 'REGISTERED';
      case _CalStatus.unregistered:
        return 'UNREGISTERED';
      case _CalStatus.closed:
        return 'CLOSED / PAST';
    }
  }

  String _monthName(int month) {
    const List<String> names = [
      'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December',
    ];
    return names[(month - 1).clamp(0, 11)];
  }

  String _shortDate(DateTime d) {
    const List<String> shortM = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${shortM[(d.month - 1).clamp(0, 11)]} ${d.day}, ${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    final List<_CalendarEventEntry> allEntries = _buildEntries();
    final int regCount = allEntries.where((_CalendarEventEntry e) => e.status == _CalStatus.registered).length;
    final int unregCount = allEntries.where((_CalendarEventEntry e) => e.status == _CalStatus.unregistered).length;
    final int closedCount = allEntries.where((_CalendarEventEntry e) => e.status == _CalStatus.closed).length;

    final DateTime firstOfMonth = DateTime(_focusedMonth.year, _focusedMonth.month, 1);
    final int daysInMonth = DateTime(_focusedMonth.year, _focusedMonth.month + 1, 0).day;
    // Sunday = 0 .. Saturday = 6
    final int leadingEmpty = firstOfMonth.weekday % 7;
    final int totalCells = ((leadingEmpty + daysInMonth + 6) ~/ 7) * 7;

    final List<_CalendarEventEntry> dayEntries = _entriesOnDay(_selectedDay, allEntries);
    final List<_CalendarEventEntry> monthEntries = allEntries.where((_CalendarEventEntry e) {
      final bool monthMatch =
          (e.startDate.year == _focusedMonth.year && e.startDate.month == _focusedMonth.month) ||
          (e.endDate.year == _focusedMonth.year && e.endDate.month == _focusedMonth.month);
      if (!monthMatch) return false;
      if (_statusFilter == 'registered') return e.status == _CalStatus.registered;
      if (_statusFilter == 'unregistered') return e.status == _CalStatus.unregistered;
      if (_statusFilter == 'closed') return e.status == _CalStatus.closed;
      if (_statusFilter == 'watched') return EventReminderStore.instance.isWatched(e.rawEvent);
      return true;
    }).toList();

    final DateTime today = _dateOnly(DateTime.now());

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
      children: [
        // Color Legend & Filter Chips
        Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Events Calendar Status Key',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    ChoiceChip(
                      label: Text('All (${allEntries.length})'),
                      selected: _statusFilter == 'all',
                      onSelected: (_) => setState(() => _statusFilter = 'all'),
                    ),
                    ChoiceChip(
                      avatar: const CircleAvatar(radius: 5, backgroundColor: Color(0xFF15803D)),
                      label: Text('Registered ($regCount)'),
                      selected: _statusFilter == 'registered',
                      selectedColor: const Color(0xFFDCFCE7),
                      onSelected: (_) => setState(() => _statusFilter = 'registered'),
                    ),
                    ChoiceChip(
                      avatar: const CircleAvatar(radius: 5, backgroundColor: Color(0xFFD97706)),
                      label: Text('Unregistered ($unregCount)'),
                      selected: _statusFilter == 'unregistered',
                      selectedColor: const Color(0xFFFEF3C7),
                      onSelected: (_) => setState(() => _statusFilter = 'unregistered'),
                    ),
                    ChoiceChip(
                      avatar: const CircleAvatar(radius: 5, backgroundColor: Color(0xFFDC2626)),
                      label: Text('Closed ($closedCount)'),
                      selected: _statusFilter == 'closed',
                      selectedColor: const Color(0xFFFEE2E2),
                      onSelected: (_) => setState(() => _statusFilter = 'closed'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),

        // Month Grid Card
        Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      onPressed: () => setState(() {
                        _focusedMonth = DateTime(_focusedMonth.year, _focusedMonth.month - 1, 1);
                      }),
                      icon: const Icon(Icons.chevron_left),
                    ),
                    Text(
                      '${_monthName(_focusedMonth.month)} ${_focusedMonth.year}',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextButton(
                          onPressed: () => setState(() {
                            _focusedMonth = DateTime(today.year, today.month, 1);
                            _selectedDay = today;
                          }),
                          child: const Text('Today', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                        ),
                        IconButton(
                          onPressed: () => setState(() {
                            _focusedMonth = DateTime(_focusedMonth.year, _focusedMonth.month + 1, 1);
                          }),
                          icon: const Icon(Icons.chevron_right),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: const [
                    Expanded(child: Center(child: Text('SUN', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.blueGrey)))),
                    Expanded(child: Center(child: Text('MON', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.blueGrey)))),
                    Expanded(child: Center(child: Text('TUE', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.blueGrey)))),
                    Expanded(child: Center(child: Text('WED', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.blueGrey)))),
                    Expanded(child: Center(child: Text('THU', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.blueGrey)))),
                    Expanded(child: Center(child: Text('FRI', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.blueGrey)))),
                    Expanded(child: Center(child: Text('SAT', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.blueGrey)))),
                  ],
                ),
                const SizedBox(height: 6),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: totalCells,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 7,
                    mainAxisSpacing: 4,
                    crossAxisSpacing: 4,
                    childAspectRatio: 1.05,
                  ),
                  itemBuilder: (_, int idx) {
                    final int dayNum = idx - leadingEmpty + 1;
                    if (dayNum < 1 || dayNum > daysInMonth) {
                      return const SizedBox.shrink();
                    }
                    final DateTime cellDate = DateTime(_focusedMonth.year, _focusedMonth.month, dayNum);
                    final bool isSelected = _dateOnly(_selectedDay) == cellDate;
                    final bool isToday = today == cellDate;
                    final List<_CalendarEventEntry> matches = _entriesOnDay(cellDate, allEntries);

                    Color? cellTint;
                    Color? borderCol;
                    if (matches.isNotEmpty) {
                      if (matches.any((_CalendarEventEntry e) => e.status == _CalStatus.registered)) {
                        cellTint = _statusBg(_CalStatus.registered);
                        borderCol = _statusColor(_CalStatus.registered);
                      } else if (matches.any((_CalendarEventEntry e) => e.status == _CalStatus.unregistered)) {
                        cellTint = _statusBg(_CalStatus.unregistered);
                        borderCol = _statusColor(_CalStatus.unregistered);
                      } else {
                        cellTint = _statusBg(_CalStatus.closed);
                        borderCol = _statusColor(_CalStatus.closed);
                      }
                    }

                    return InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => setState(() => _selectedDay = cellDate),
                      child: Container(
                        decoration: BoxDecoration(
                          color: isSelected
                              ? const Color(0xFF1E3A8A)
                              : (cellTint ?? (isToday ? const Color(0xFFF1F5F9) : Colors.transparent)),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isSelected
                                ? const Color(0xFF1E3A8A)
                                : (borderCol ?? (isToday ? const Color(0xFF3B82F6) : const Color(0xFFE2E8F0))),
                            width: isSelected || borderCol != null ? 1.5 : 1,
                          ),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              '$dayNum',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: isSelected ? Colors.white : const Color(0xFF0F172A),
                              ),
                            ),
                            if (matches.isNotEmpty) ...[
                              const SizedBox(height: 3),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: matches.take(3).map((_CalendarEventEntry m) {
                                  return Container(
                                    width: 6,
                                    height: 6,
                                    margin: const EdgeInsets.symmetric(horizontal: 1),
                                    decoration: BoxDecoration(
                                      color: isSelected ? Colors.white : _statusColor(m.status),
                                      shape: BoxShape.circle,
                                    ),
                                  );
                                }).toList(),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),

        // Selected Date Events
        Text(
          'Events on ${_shortDate(_selectedDay)} (${dayEntries.length})',
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        if (dayEntries.isEmpty)
          Card(
            margin: const EdgeInsets.only(bottom: 14),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                'No matching events on ${_shortDate(_selectedDay)}. Tap a colored date above or browse ${_monthName(_focusedMonth.month)} events below.',
                style: const TextStyle(fontSize: 12, color: Colors.blueGrey),
              ),
            ),
          )
        else
          ...dayEntries.map((_CalendarEventEntry item) => _buildEntryCard(item)),

        // All Events in Focused Month
        const SizedBox(height: 6),
        Text(
          '${_monthName(_focusedMonth.month)} ${_focusedMonth.year} Overview (${monthEntries.length})',
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        if (monthEntries.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                'No events scheduled or listed in ${_monthName(_focusedMonth.month)} ${_focusedMonth.year}.',
                style: const TextStyle(fontSize: 12, color: Colors.blueGrey),
              ),
            ),
          )
        else
          ...monthEntries.map((_CalendarEventEntry item) => _buildEntryCard(item)),
      ],
    );
  }

  Widget _buildEntryCard(_CalendarEventEntry item) {
    final Color accent = _statusColor(item.status);
    final Color tint = _statusBg(item.status);
    final String label = _statusLabel(item.status);

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: accent.withValues(alpha: 0.45), width: 1.2),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: tint,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    label,
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: accent),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    item.startDate == item.endDate
                        ? _shortDate(item.startDate)
                        : '${_shortDate(item.startDate)} – ${_shortDate(item.endDate)}',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.blueGrey),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(item.title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: () async {
                    setState(() => EventReminderStore.instance.toggleWatch(item.rawEvent));
                  },
                  icon: Icon(
                    EventReminderStore.instance.isWatched(item.rawEvent)
                        ? Icons.notifications_active
                        : Icons.notifications_none,
                    size: 18,
                    color: EventReminderStore.instance.isWatched(item.rawEvent)
                        ? const Color(0xFFB45309)
                        : Colors.blueGrey,
                  ),
                ),
              ],
            ),
            Text(
              EventReminderStore.instance.reminderSummary(item.rawEvent),
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF92400E)),
            ),
            if (item.subtitle.isNotEmpty)
              Text(item.subtitle, style: const TextStyle(fontSize: 12, color: Colors.blueGrey)),
            if (item.neededDogs.isNotEmpty || item.sports.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ...item.neededDogs.map(
                    (String d) => Chip(
                      visualDensity: VisualDensity.compact,
                      backgroundColor: const Color(0xFFFEF3C7),
                      label: Text('Needed: $d', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
                    ),
                  ),
                  ...item.sports.map(
                    (String s) => Chip(
                      visualDensity: VisualDensity.compact,
                      label: Text(s.toUpperCase(), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: item.status == _CalStatus.unregistered
                  ? FilledButton.tonalIcon(
                      onPressed: () => widget.onOpenEvent(item.rawEvent),
                      icon: const Icon(Icons.add_task, size: 15),
                      label: const Text('Add to Schedule', style: TextStyle(fontSize: 12)),
                    )
                  : OutlinedButton.icon(
                      onPressed: () => widget.onOpenEvent(item.rawEvent),
                      icon: const Icon(Icons.open_in_new, size: 15),
                      label: const Text('View / Register', style: TextStyle(fontSize: 12)),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}