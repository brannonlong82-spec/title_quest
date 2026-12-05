import 'package:flutter/material.dart';
import 'path_title_models.dart';

import '../../core/widgets/k9_tactile_button.dart';
class LoggedEventsSection extends StatelessWidget {
  final List<ShowHistoryItem> history;
  final Map<String, int> albumCounts;
  final VoidCallback onOpenQuickLog;
  final ValueChanged<ShowHistoryItem> onOpenEventCard;
  final Future<void> Function(String logId)? onDeleteLog;

  const LoggedEventsSection({
    super.key,
    required this.history,
    required this.albumCounts,
    required this.onOpenQuickLog,
    required this.onOpenEventCard,
    this.onDeleteLog,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Logged Events & Certificates', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  Text(
                    'Tap any event card below to view/edit show details, add photos, or attach certificates',
                    style: TextStyle(fontSize: 11, color: Colors.blueGrey),
                  ),
                ],
              ),
            ),
            FilledButton.tonalIcon(
              onPressed: onOpenQuickLog,
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Log Show'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (history.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('No shows logged yet for this dog. Tap + Log Show to record results across your active paths!'),
            ),
          )
        else
          ...history.map((ShowHistoryItem item) {
            final String itemKey = logKeyForEvent(item, item.eventName);
            final int albumCount = albumCounts[itemKey] ?? 0;

            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => onOpenEventCard(item),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: item.isMajorOrQ ? Colors.green.shade100 : Colors.blueGrey.shade100,
                        child: Icon(
                          item.isMajorOrQ ? Icons.emoji_events : Icons.pets,
                          color: item.isMajorOrQ ? Colors.green.shade800 : Colors.blueGrey.shade700,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    item.eventName,
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (item.sport.isNotEmpty) ...[
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF1F5F9),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      item.sport.toUpperCase().replaceAll('_', ' '),
                                      style: const TextStyle(
                                        fontSize: 9,
                                        fontWeight: FontWeight.w800,
                                        color: Color(0xFF475569),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${item.dateLabel} • ${item.className} • Judge ${item.judgeName}',
                              style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
                            ),
                            if (item.notes.trim().isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                item.notes.trim(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Colors.blueGrey,
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Wrap(
                        spacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: albumCount > 0 ? const Color(0xFFDBEAFE) : const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: albumCount > 0 ? const Color(0xFF93C5FD) : const Color(0xFFCBD5E1),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.photo_library_outlined,
                                  size: 13,
                                  color: albumCount > 0 ? const Color(0xFF1E3A8A) : const Color(0xFF475569),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  albumCount > 0 ? 'Album ($albumCount)' : 'Open Card',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: albumCount > 0 ? const Color(0xFF1E3A8A) : const Color(0xFF475569),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Chip(
                            visualDensity: VisualDensity.compact,
                            backgroundColor: item.isMajorOrQ ? Colors.amber.shade200 : Colors.grey.shade200,
                            label: Text(
                              item.resultBadge,
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11),
                            ),
                          ),
                          if (onDeleteLog != null && item.id.isNotEmpty)
                            IconButton(
                              tooltip: 'Delete log',
                              icon: Icon(Icons.delete_outline, size: 18, color: Colors.red.shade400),
                              onPressed: () async {
                                final bool? ok = await showDialog<bool>(
                                  context: context,
                                  builder: (BuildContext ctx) => AlertDialog(
                                    title: const Text('Delete Show Log?'),
                                    content: Text('Remove "${item.eventName}" from this dog\'s history?'),
                                    actions: [
                                      TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                                      FilledButton(
                                        style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
                                        onPressed: () => Navigator.pop(ctx, true),
                                        child: const Text('Delete'),
                                      ),
                                    ],
                                  ),
                                );
                                if (ok == true) {
                                  await onDeleteLog!(item.id);
                                }
                              },
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }
}