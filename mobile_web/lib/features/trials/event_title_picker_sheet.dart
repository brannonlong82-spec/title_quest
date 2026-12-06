import 'package:flutter/material.dart';
import '../../core/api_client.dart';
import 'event_title_eligibility.dart';

class EventTitlePickerSheet extends StatefulWidget {
  final JsonObj event;
  final List<dynamic> dogs;
  final List<JsonObj> rulesCatalog;
  final int? initialDogIndex;
  final ValueChanged<EventTitleOption> onSelectTitle;

  const EventTitlePickerSheet({
    super.key,
    required this.event,
    required this.dogs,
    this.rulesCatalog = const [],
    this.initialDogIndex,
    required this.onSelectTitle,
  });

  @override
  State<EventTitlePickerSheet> createState() => _EventTitlePickerSheetState();
}

class _EventTitlePickerSheetState extends State<EventTitlePickerSheet> {
  int? _selectedDogIdx;
  bool _showLockedPrereqs = true;

  @override
  void initState() {
    super.initState();
    _selectedDogIdx = widget.initialDogIndex;
  }

  @override
  Widget build(BuildContext context) {
    final eventTitle = (widget.event['title'] ?? 'Selected Event').toString();
    final isUpcoming = EventTitleEligibility.isUpcomingOrActiveTrial(widget.event);

    final allOptions = EventTitleEligibility.computeAvailableTitles(
      event: widget.event,
      dogs: widget.dogs,
      rulesCatalog: widget.rulesCatalog,
      focusDogIndex: _selectedDogIdx,
    );

    final visibleOptions = _showLockedPrereqs
        ? allOptions
        : allOptions.where((o) => o.status == TitleEligibilityStatus.eligibleNow).toList();

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.emoji_events, color: Color(0xFF1E3A8A)),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Available Titles for This Event',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                      ),
                      Text(
                        '$eventTitle • ${isUpcoming ? "Upcoming Trial" : "Event"}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, color: Colors.blueGrey),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 8),

            if (widget.dogs.length > 1) ...[
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ChoiceChip(
                      visualDensity: VisualDensity.compact,
                      label: const Text('All Roster Dogs', style: TextStyle(fontSize: 12)),
                      selected: _selectedDogIdx == null,
                      onSelected: (_) => setState(() => _selectedDogIdx = null),
                    ),
                    const SizedBox(width: 6),
                    ...List.generate(widget.dogs.length, (i) {
                      final d = widget.dogs[i];
                      return Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          visualDensity: VisualDensity.compact,
                          label: Text('${d.callName}', style: const TextStyle(fontSize: 12)),
                          selected: _selectedDogIdx == i,
                          onSelected: (_) => setState(() => _selectedDogIdx = i),
                        ),
                      );
                    }),
                  ],
                ),
              ),
              const SizedBox(height: 6),
            ],

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${visibleOptions.length} matching title${visibleOptions.length == 1 ? "" : "s"}',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF334155)),
                ),
                Row(
                  children: [
                    const Text('Show next-tier steps', style: TextStyle(fontSize: 11, color: Colors.blueGrey)),
                    Switch(
                      value: _showLockedPrereqs,
                      onChanged: (v) => setState(() => _showLockedPrereqs = v),
                    ),
                  ],
                ),
              ],
            ),
            const Divider(height: 12),

            if (visibleOptions.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 28),
                child: Center(
                  child: Text(
                    'No eligible titles match this event\'s sports/classes for the selected dog.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: Colors.blueGrey),
                  ),
                ),
              )
            else
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: visibleOptions.length,
                  itemBuilder: (context, index) {
                    final opt = visibleOptions[index];
                    final isEligible = opt.status == TitleEligibilityStatus.eligibleNow;

                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: isEligible ? const Color(0xFFDCFCE7) : const Color(0xFFFEF3C7),
                          child: Text(
                            opt.code,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                              color: isEligible ? const Color(0xFF15803D) : const Color(0xFFB45309),
                            ),
                          ),
                        ),
                        title: Text(
                          '${opt.name} (${opt.code}) • ${opt.dogCallName}',
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                        ),
                        subtitle: Text(
                          opt.reason,
                          style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
                        ),
                        trailing: FilledButton.tonal(
                          onPressed: () {
                            Navigator.pop(context);
                            widget.onSelectTitle(opt);
                          },
                          child: Text(isEligible ? 'Select' : 'View Path'),
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}