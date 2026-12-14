import 'package:flutter/material.dart';
import 'path_title_models.dart';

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
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Logged Events & Certificates',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  Text(
                    'Tap any event card below to view/edit show details, add photos, or attach certificates',
                    style: TextStyle(fontSize: 11, color: Colors.blueGrey),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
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
              child: Text('No shows logged yet for this dog. Tap + Log Show to record a result!'),
            ),
          )
        else
          ...history.map((ShowHistoryItem item) {
            final String logKey = logKeyForEvent(item, item.eventName);
            final int photoCount = albumCounts[logKey] ?? 0;
            final String judgeDisplay = item.judgeName.trim().isNotEmpty
                ? 'Judge: ${item.judgeName.trim()}'
                : 'Judge: Not listed';

            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => onOpenEventCard(item),
                child: LayoutBuilder(
                  builder: (BuildContext ctx, BoxConstraints box) {
                    final bool narrow = box.maxWidth < 560;

                    final Widget detailsCol = Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              item.eventName,
                              softWrap: true,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 14,
                                height: 1.25,
                              ),
                            ),
                            if (item.sport.trim().isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF1F5F9),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  item.sport.toUpperCase().replaceAll('_', ' '),
                                  style: const TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF475569),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${item.dateLabel} \u2022 ${item.className}',
                          softWrap: true,
                          style: const TextStyle(
                            fontSize: 12.5,
                            height: 1.3,
                            color: Color(0xFF334155),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          judgeDisplay,
                          softWrap: true,
                          style: const TextStyle(
                            fontSize: 12,
                            height: 1.3,
                            color: Color(0xFF64748B),
                          ),
                        ),
                        if (item.notes.trim().isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            item.notes.trim(),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            softWrap: true,
                            style: const TextStyle(
                              fontSize: 11,
                              color: Colors.blueGrey,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        ],
                      ],
                    );

                    final Widget actionsWrap = Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () => onOpenEventCard(item),
                          icon: const Icon(Icons.photo_library_outlined, size: 14),
                          label: Text(
                            photoCount > 0 ? 'Open Card ($photoCount)' : 'Open Card',
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: item.isMajorOrQ ? Colors.amber.shade200 : Colors.grey.shade200,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(
                            item.resultBadge,
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11),
                          ),
                        ),
                        if (onDeleteLog != null && item.id.isNotEmpty)
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                            tooltip: 'Delete log',
                            icon: Icon(Icons.delete_outline, size: 18, color: Colors.red.shade400),
                            onPressed: () async {
                              final bool? ok = await showDialog<bool>(
                                context: context,
                                builder: (BuildContext dialogCtx) => AlertDialog(
                                  title: const Text('Delete Show Log?'),
                                  content: Text('Remove "${item.eventName}" from this dog\'s history?'),
                                  actions: [
                                    TextButton(
                                      onPressed: () => Navigator.pop(dialogCtx, false),
                                      child: const Text('Cancel'),
                                    ),
                                    FilledButton(
                                      style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
                                      onPressed: () => Navigator.pop(dialogCtx, true),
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
                    );

                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      child: narrow
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    CircleAvatar(
                                      radius: 18,
                                      backgroundColor: item.isMajorOrQ
                                          ? Colors.green.shade100
                                          : Colors.blueGrey.shade100,
                                      child: Icon(
                                        item.isMajorOrQ ? Icons.emoji_events : Icons.pets,
                                        color: item.isMajorOrQ
                                            ? Colors.green.shade800
                                            : Colors.blueGrey.shade700,
                                        size: 18,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(child: detailsCol),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Padding(
                                  padding: const EdgeInsets.only(left: 46),
                                  child: actionsWrap,
                                ),
                              ],
                            )
                          : Row(
                              children: [
                                CircleAvatar(
                                  backgroundColor: item.isMajorOrQ
                                      ? Colors.green.shade100
                                      : Colors.blueGrey.shade100,
                                  child: Icon(
                                    item.isMajorOrQ ? Icons.emoji_events : Icons.pets,
                                    color: item.isMajorOrQ
                                        ? Colors.green.shade800
                                        : Colors.blueGrey.shade700,
                                    size: 20,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(child: detailsCol),
                                const SizedBox(width: 8),
                                actionsWrap,
                              ],
                            ),
                    );
                  },
                ),
              ),
            );
          }),
      ],
    );
  }
}