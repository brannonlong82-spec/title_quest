import 'package:flutter/material.dart';
import '../../core/api_client.dart';

class DogChangeLogEntry {
  final String id;
  final String dogId;
  final String changedByLabel;
  final String actionType;
  final String category;
  final String fieldName;
  final String fieldLabel;
  final String oldValue;
  final String newValue;
  final String sourceSystem;
  final String sourceReference;
  final String changedAt;

  const DogChangeLogEntry({
    required this.id,
    required this.dogId,
    required this.changedByLabel,
    required this.actionType,
    required this.category,
    required this.fieldName,
    required this.fieldLabel,
    required this.oldValue,
    required this.newValue,
    required this.sourceSystem,
    required this.sourceReference,
    required this.changedAt,
  });

  factory DogChangeLogEntry.fromJson(JsonObj j) {
    return DogChangeLogEntry(
      id: (j['id'] ?? '').toString(),
      dogId: (j['dog_id'] ?? '').toString(),
      changedByLabel: (j['changed_by_label'] ?? 'user').toString(),
      actionType: (j['action_type'] ?? 'updated').toString(),
      category: (j['category'] ?? 'identification').toString(),
      fieldName: (j['field_name'] ?? '').toString(),
      fieldLabel: (j['field_label'] ?? j['field_name'] ?? 'Field').toString(),
      oldValue: (j['old_value'] ?? '').toString(),
      newValue: (j['new_value'] ?? '').toString(),
      sourceSystem: (j['source_system'] ?? 'manual').toString(),
      sourceReference: (j['source_reference'] ?? '').toString(),
      changedAt: (j['changed_at'] ?? '').toString(),
    );
  }
}

class DogChangeHistorySheet extends StatefulWidget {
  final TitleQuestApi api;
  final String dogId;
  final String dogName;

  const DogChangeHistorySheet({
    super.key,
    required this.api,
    required this.dogId,
    required this.dogName,
  });

  @override
  State<DogChangeHistorySheet> createState() => _DogChangeHistorySheetState();
}

class _DogChangeHistorySheetState extends State<DogChangeHistorySheet> {
  bool _loading = true;
  String? _error;
  String _selectedCategory = 'all';
  List<DogChangeLogEntry> _entries = const [];

  static const List<(String, String)> _categories = [
    ('all', 'All'),
    ('identification', 'ID & Profile'),
    ('titles', 'Titles'),
    ('health', 'Health'),
    ('pedigree', 'Pedigree'),
  ];

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await widget.api.getJson('/api/v1/dogs/${widget.dogId}/change-logs?limit=100');
      final rawList = (res['change_logs'] as List<dynamic>?) ?? const [];
      final parsed = rawList
          .whereType<Map>()
          .map((m) => DogChangeLogEntry.fromJson(JsonObj.from(m)))
          .toList();
      if (mounted) {
        setState(() {
          _entries = parsed;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString().replaceFirst('Exception: ', '');
          _loading = false;
        });
      }
    }
  }

  String _formatTimestamp(String raw) {
    final dt = DateTime.tryParse(raw);
    if (dt == null) return raw;
    final local = dt.toLocal();
    final mm = local.month.toString().padLeft(2, '0');
    final dd = local.day.toString().padLeft(2, '0');
    final hh = local.hour.toString().padLeft(2, '0');
    final min = local.minute.toString().padLeft(2, '0');
    return '${local.year}-$mm-$dd $hh:$min';
  }

  String _actionBadgeLabel(String action) {
    switch (action) {
      case 'created':
        return 'CREATED';
      case 'imported_autofill':
        return 'AUTO-FILLED';
      case 'conflict_resolved':
        return 'CONFLICT RESOLVED';
      case 'deleted':
        return 'DELETED';
      default:
        return 'UPDATED';
    }
  }

  Color _actionBadgeColor(String action) {
    switch (action) {
      case 'created':
        return const Color(0xFF15803D);
      case 'imported_autofill':
        return const Color(0xFF1D4ED8);
      case 'conflict_resolved':
        return const Color(0xFFB45309);
      case 'deleted':
        return const Color(0xFFB91C1C);
      default:
        return const Color(0xFF334155);
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _selectedCategory == 'all'
        ? _entries
        : _entries.where((e) => e.category.toLowerCase() == _selectedCategory).toList();

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${widget.dogName} — Change History',
                        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
                      ),
                      const Text(
                        'Every edit, document import, and conflict choice with timestamps',
                        style: TextStyle(fontSize: 12, color: Colors.blueGrey),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: _loadHistory,
                  tooltip: 'Refresh history',
                  icon: const Icon(Icons.refresh),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _categories.map((c) {
                  final selected = _selectedCategory == c.$1;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(c.$2, style: const TextStyle(fontSize: 12)),
                      selected: selected,
                      onSelected: (_) => setState(() => _selectedCategory = c.$1),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 12),
            Flexible(
              child: _loading
                  ? const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()))
                  : _error != null
                      ? Center(
                          child: Text(
                            'Could not load change history: $_error',
                            style: TextStyle(color: Colors.red.shade700, fontSize: 13),
                          ),
                        )
                      : filtered.isEmpty
                          ? const Center(
                              child: Padding(
                                padding: EdgeInsets.all(24),
                                child: Text(
                                  'No recorded changes in this category yet.',
                                  style: TextStyle(color: Colors.blueGrey),
                                ),
                              ),
                            )
                          : ListView.separated(
                              shrinkWrap: true,
                              itemCount: filtered.length,
                              separatorBuilder: (_, _) => const SizedBox(height: 8),
                              itemBuilder: (ctx, idx) {
                                final item = filtered[idx];
                                final badgeColor = _actionBadgeColor(item.actionType);
                                final oldDisp = item.oldValue.isEmpty ? '(empty)' : item.oldValue;
                                final newDisp = item.newValue.isEmpty ? '(cleared)' : item.newValue;
                                final sourceDisp = item.sourceReference.isNotEmpty
                                    ? '${item.sourceSystem} • ${item.sourceReference}'
                                    : item.sourceSystem;

                                return Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF8FAFC),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: const Color(0xFFE2E8F0)),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: badgeColor.withValues(alpha: 0.12),
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              _actionBadgeLabel(item.actionType),
                                              style: TextStyle(
                                                color: badgeColor,
                                                fontWeight: FontWeight.w800,
                                                fontSize: 10,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              item.fieldLabel,
                                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                                            ),
                                          ),
                                          Text(
                                            _formatTimestamp(item.changedAt),
                                            style: const TextStyle(fontSize: 11, color: Colors.blueGrey),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        '$oldDisp  ->  $newDisp',
                                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        'By ${item.changedByLabel} • Source: $sourceDisp',
                                        style: const TextStyle(fontSize: 11, color: Colors.blueGrey),
                                      ),
                                    ],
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