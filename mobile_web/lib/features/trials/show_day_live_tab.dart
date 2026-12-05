import 'package:flutter/material.dart';
import '../../core/api_client.dart';

class ShowDayLiveTab extends StatelessWidget {
  final List<JsonObj> runs;
  final List<String> conflicts;
  final List<dynamic> dogs;
  final ValueChanged<JsonObj> onCycleHandler;
  final void Function({
    required int dogIndex,
    required String eventName,
    required String className,
    required String judgeName,
  }) onQuickLogFromSchedule;

  const ShowDayLiveTab({
    super.key,
    required this.runs,
    required this.conflicts,
    required this.dogs,
    required this.onCycleHandler,
    required this.onQuickLogFromSchedule,
  });

  @override
  Widget build(BuildContext context) {
    final rosterNames = dogs.map((d) => d.callName.toString().toLowerCase().trim()).toSet();
    final activeRuns = rosterNames.isEmpty
        ? const <JsonObj>[]
        : runs.where((r) {
            final name = (r['dog_name'] ?? '').toString().toLowerCase().trim();
            return rosterNames.contains(name);
          }).toList();

    if (activeRuns.isEmpty) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: const Column(
              children: [
                Icon(Icons.event_available, size: 40, color: Color(0xFF1E3A8A)),
                SizedBox(height: 10),
                Text(
                  'No Scheduled Runs Yet',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                ),
                SizedBox(height: 6),
                Text(
                  'Switch to Event Finder and tap "Add to Schedule" on any upcoming trial to build your Show Day Live ring timeline.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: Colors.blueGrey),
                ),
              ],
            ),
          ),
        ],
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
      children: [
        if (conflicts.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.amber.shade100,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.amber.shade700, width: 1.5),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.warning_amber_rounded, color: Colors.amber.shade900),
                    const SizedBox(width: 8),
                    Text(
                      'Ring-Time Overlap Detected (${conflicts.length})',
                      style: TextStyle(fontWeight: FontWeight.w900, color: Colors.amber.shade900),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ...conflicts.map((c) => Text('• $c', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
              ],
            ),
          )
        else
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.green.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.green.shade300),
            ),
            child: const Row(
              children: [
                Icon(Icons.check_circle, color: Colors.green, size: 20),
                SizedBox(width: 8),
                Text('Zero ring conflicts! All gate times clear.', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              ],
            ),
          ),
        ...activeRuns.map((run) {
          final handler = (run['assigned_handler'] ?? 'Me').toString();
          final dogsAhead = run['dogs_ahead'] ?? 0;
          return Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E3A8A),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${run['time_display']} • ${run['ring_number']}',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${run['dog_name']} (${run['armband']})',
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      ActionChip(
                        avatar: const Icon(Icons.person, size: 14),
                        label: Text(handler, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                        onPressed: () => onCycleHandler(run),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${run['event_name']} • ${run['class_name']} • Judge ${run['judge_name']}',
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Run Order: $dogsAhead dogs ahead of you', style: const TextStyle(fontSize: 12, color: Colors.blueGrey)),
                      FilledButton.tonalIcon(
                        onPressed: () {
                          final idx = dogs.indexWhere((d) => d.id == run['dog_id']);
                          onQuickLogFromSchedule(
                            dogIndex: idx >= 0 ? idx : 0,
                            eventName: (run['event_name'] ?? 'Upcoming Show').toString(),
                            className: (run['class_name'] ?? 'Open Class').toString(),
                            judgeName: (run['judge_name'] ?? 'TBA').toString(),
                          );
                        },
                        icon: const Icon(Icons.edit_note, size: 18),
                        label: const Text('Log Run'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }
}