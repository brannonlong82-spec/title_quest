import 'package:flutter/material.dart';
import '../../core/api_client.dart';

enum ScheduleEventStatus {
  registered,
  unregistered,
  closedOrPast,
}

class EventsCalendarView extends StatefulWidget {
  final List<JsonObj> events;
  final List<JsonObj> scheduledRuns;
  final List<dynamic> dogs;
  final ValueChanged<JsonObj>? onOpenEvent;

  const EventsCalendarView({
    super.key,
    required this.events,
    required this.scheduledRuns,
    required this.dogs,
    this.onOpenEvent,
  });

  @override
  State<EventsCalendarView> createState() => _EventsCalendarViewState();
}

class _EventsCalendarViewState extends State<EventsCalendarView> {
  DateTime _focusedMonth = DateTime(DateTime.now().year, DateTime.now().month, 1);
  DateTime? _selectedDay;
  String _dogFilter = '__ALL__';

  bool _isRegistered(JsonObj ev) {
    if (ev['is_registered'] == true || ev['registered'] == true || ev['entered'] == true) {
      return true;
    }
    final title = (ev['title'] ?? '').toString().toLowerCase().trim();
    if (title.isEmpty) return false;
    for (final run in widget.scheduledRuns) {
      final runEvent = (run['event_name'] ?? '').toString().toLowerCase().trim();
      final runDog = (run['dog_name'] ?? '').toString().trim();
      if (runEvent.isNotEmpty && (runEvent == title || title.contains(runEvent) || runEvent.contains(title))) {
        if (_dogFilter == '__ALL__' || runDog.isEmpty || runDog == _dogFilter) {
          return true;
        }
      }
    }
    return false;
  }

  DateTime? _parseEndDate(JsonObj ev) {
    for (final key in ['end_date', 'start_date', 'event_date']) {
      final raw = (ev[key] ?? '').toString().trim();
      if (raw.isEmpty) continue;
      final parsed = DateTime.tryParse(raw);
      if (parsed != null) return DateTime(parsed.year, parsed.month, parsed.day);
    }
    return null;
  }

  DateTime? _parseStartDate(JsonObj ev) {
    for (final key in ['start_date', 'event_date', 'end_date']) {
      final raw = (ev[key] ?? '').toString().trim();
      if (raw.isEmpty) continue;
      final parsed = DateTime.tryParse(raw);
      if (parsed != null) return DateTime(parsed.year, parsed.month, parsed.day);
    }
    return null;
  }

  bool _isClosedOrPast(JsonObj ev) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    final closesRaw = (ev['closes_in'] ?? ev['entry_status'] ?? '').toString().toLowerCase();
    if (closesRaw.contains('closed') || closesRaw.contains('past') || closesRaw.contains('completed')) {
      return true;
    }

    final endDate = _parseEndDate(ev);
    if (endDate != null && endDate.isBefore(today)) {
      return true;
    }
    return false;
  }

  ScheduleEventStatus _statusForEvent(JsonObj ev) {
    if (_isRegistered(ev)) return ScheduleEventStatus.registered;
    if (_isClosedOrPast(ev)) return ScheduleEventStatus.closedOrPast;
    return ScheduleEventStatus.unregistered;
  }

  Color _statusBorderColor(ScheduleEventStatus st) {
    switch (st) {
      case ScheduleEventStatus.registered:
        return const Color(0xFF16A34A); // Green
      case ScheduleEventStatus.unregistered:
        return const Color(0xFFEAB308); // Yellow
      case ScheduleEventStatus.closedOrPast:
        return const Color(0xFFDC2626); // Red
    }
  }

  Color _statusBgColor(ScheduleEventStatus st) {
    switch (st) {
      case ScheduleEventStatus.registered:
        return const Color(0xFFDCFCE7);
      case ScheduleEventStatus.unregistered:
        return const Color(0xFFFEF9C3);
      case ScheduleEventStatus.closedOrPast:
        return const Color(0xFFFEE2E2);
    }
  }

  Color _statusTextColor(ScheduleEventStatus st) {
    switch (st) {
      case ScheduleEventStatus.registered:
        return const Color(0xFF166534);
      case ScheduleEventStatus.unregistered:
        return const Color(0xFF854D0E);
      case ScheduleEventStatus.closedOrPast:
        return const Color(0xFF991B1B);
    }
  }

  String _statusLabel(ScheduleEventStatus st) {
    switch (st) {
      case ScheduleEventStatus.registered:
        return 'Registered';
      case ScheduleEventStatus.unregistered:
        return 'Unregistered';
      case ScheduleEventStatus.closedOrPast:
        return 'Closed / Past';
    }
  }

  List<JsonObj> _eventsOnDay(DateTime day) {
    return widget.events.where((ev) {
      final start = _parseStartDate(ev);
      final end = _parseEndDate(ev) ?? start;
      if (start == null || end == null) return false;
      final d = DateTime(day.year, day.month, day.day);
      return !d.isBefore(start) && !d.isAfter(end);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final daysInMonth = DateTime(_focusedMonth.year, _focusedMonth.month + 1, 0).day;
    final firstWeekdayOffset = _focusedMonth.weekday % 7; // Sun = 0
    final monthNames = [
      'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December',
    ];

    final filteredEvents = _selectedDay == null
        ? widget.events
        : _eventsOnDay(_selectedDay!);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: [
        // Color Status Legend
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Wrap(
              spacing: 14,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _LegendItem(color: const Color(0xFF16A34A), label: 'Registered (Green)'),
                _LegendItem(color: const Color(0xFFEAB308), label: 'Unregistered (Yellow)'),
                _LegendItem(color: const Color(0xFFDC2626), label: 'Closed / Past (Red)'),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),

        // Optional Dog Filter
        if (widget.dogs.isNotEmpty) ...[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('All Dogs'),
                  selected: _dogFilter == '__ALL__',
                  onSelected: (_) => setState(() => _dogFilter = '__ALL__'),
                ),
                const SizedBox(width: 8),
                ...widget.dogs.map((d) {
                  final name = (d.callName ?? '').toString();
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(name),
                      selected: _dogFilter == name,
                      onSelected: (_) => setState(() => _dogFilter = name),
                    ),
                  );
                }),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],

        // Month Header + Grid
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.chevron_left),
                      onPressed: () => setState(() {
                        _focusedMonth = DateTime(_focusedMonth.year, _focusedMonth.month - 1, 1);
                      }),
                    ),
                    Text(
                      '${monthNames[_focusedMonth.month - 1]} ${_focusedMonth.year}',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                    ),
                    IconButton(
                      icon: const Icon(Icons.chevron_right),
                      onPressed: () => setState(() {
                        _focusedMonth = DateTime(_focusedMonth.year, _focusedMonth.month + 1, 1);
                      }),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: const ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat']
                      .map((d) => SizedBox(
                            width: 36,
                            child: Center(
                              child: Text(d, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.blueGrey)),
                            ),
                          ))
                      .toList(),
                ),
                const SizedBox(height: 6),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: firstWeekdayOffset + daysInMonth,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 7,
                    mainAxisSpacing: 4,
                    crossAxisSpacing: 4,
                    childAspectRatio: 1.05,
                  ),
                  itemBuilder: (_, index) {
                    if (index < firstWeekdayOffset) return const SizedBox.shrink();
                    final dayNum = index - firstWeekdayOffset + 1;
                    final dayDate = DateTime(_focusedMonth.year, _focusedMonth.month, dayNum);
                    final dayEvents = _eventsOnDay(dayDate);
                    final isSelected = _selectedDay != null &&
                        _selectedDay!.year == dayDate.year &&
                        _selectedDay!.month == dayDate.month &&
                        _selectedDay!.day == dayDate.day;

                    Color? dotColor;
                    if (dayEvents.isNotEmpty) {
                      final statuses = dayEvents.map(_statusForEvent).toList();
                      if (statuses.contains(ScheduleEventStatus.registered)) {
                        dotColor = const Color(0xFF16A34A);
                      } else if (statuses.contains(ScheduleEventStatus.unregistered)) {
                        dotColor = const Color(0xFFEAB308);
                      } else {
                        dotColor = const Color(0xFFDC2626);
                      }
                    }

                    return InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => setState(() {
                        _selectedDay = isSelected ? null : dayDate;
                      }),
                      child: Container(
                        decoration: BoxDecoration(
                          color: isSelected ? const Color(0xFF1E3A8A) : (dotColor?.withValues(alpha: 0.14) ?? Colors.transparent),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: dotColor ?? const Color(0xFFE2E8F0),
                            width: dotColor != null ? 1.5 : 1,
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
                            if (dotColor != null)
                              Container(
                                width: 6,
                                height: 6,
                                margin: const EdgeInsets.only(top: 2),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: isSelected ? Colors.amberAccent : dotColor,
                                ),
                              ),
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
        const SizedBox(height: 12),

        // Schedule List (Color-Coded Green / Yellow / Red)
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              _selectedDay == null
                  ? 'All Scheduled & Discovered Events (${filteredEvents.length})'
                  : 'Events on ${_selectedDay!.month}/${_selectedDay!.day}/${_selectedDay!.year}',
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
            ),
            if (_selectedDay != null)
              TextButton(
                onPressed: () => setState(() => _selectedDay = null),
                child: const Text('Show All'),
              ),
          ],
        ),
        const SizedBox(height: 6),

        if (filteredEvents.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('No events on this date yet.'),
            ),
          )
        else
          ...filteredEvents.map((ev) {
            final st = _statusForEvent(ev);
            final borderCol = _statusBorderColor(st);
            final bgCol = _statusBgColor(st);
            final txtCol = _statusTextColor(st);

            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: bgCol,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: borderCol, width: 1.5),
              ),
              child: ListTile(
                onTap: widget.onOpenEvent != null ? () => widget.onOpenEvent!(ev) : null,
                leading: CircleAvatar(
                  backgroundColor: borderCol,
                  child: Icon(
                    st == ScheduleEventStatus.registered
                        ? Icons.check_circle
                        : st == ScheduleEventStatus.unregistered
                            ? Icons.event_available
                            : Icons.event_busy,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
                title: Text(
                  (ev['title'] ?? 'Event').toString(),
                  style: TextStyle(fontWeight: FontWeight.w800, color: txtCol),
                ),
                subtitle: Text(
                  '${ev['date_range'] ?? ''} • ${ev['city_state'] ?? ''} • ${_statusLabel(st)}',
                  style: TextStyle(fontSize: 12, color: txtCol),
                ),
                trailing: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.8),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: borderCol),
                  ),
                  child: Text(
                    _statusLabel(st).toUpperCase(),
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: txtCol),
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }
}

class _LegendItem extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendItem({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
      ],
    );
  }
}