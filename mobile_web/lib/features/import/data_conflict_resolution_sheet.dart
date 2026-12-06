import 'package:flutter/material.dart';

enum ConflictChoice { change, ignore, keepBoth }

class DataFieldConflict {
  final String fieldName;
  final String label;
  final String category;
  final String existingValue;
  final String existingSource;
  final String incomingValue;
  final String incomingSource;
  final bool supportsKeepBoth;
  ConflictChoice choice;

  DataFieldConflict({
    required this.fieldName,
    required this.label,
    required this.category,
    required this.existingValue,
    required this.existingSource,
    required this.incomingValue,
    required this.incomingSource,
    this.supportsKeepBoth = false,
    this.choice = ConflictChoice.change,
  });

  String get resolvedValue {
    switch (choice) {
      case ConflictChoice.ignore:
        return existingValue;
      case ConflictChoice.keepBoth:
        if (!supportsKeepBoth) return incomingValue;
        final parts = existingValue
            .split(',')
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toList();
        final incTrim = incomingValue.trim();
        if (incTrim.isNotEmpty &&
            !parts.any((p) => p.toLowerCase() == incTrim.toLowerCase())) {
          parts.add(incTrim);
        }
        return parts.join(', ');
      case ConflictChoice.change:
        return incomingValue;
    }
  }
}

class DataConflictResolutionSheet extends StatefulWidget {
  final String dogName;
  final List<DataFieldConflict> conflicts;

  const DataConflictResolutionSheet({
    super.key,
    required this.dogName,
    required this.conflicts,
  });

  @override
  State<DataConflictResolutionSheet> createState() => _DataConflictResolutionSheetState();
}

class _DataConflictResolutionSheetState extends State<DataConflictResolutionSheet> {
  late final List<DataFieldConflict> _items;

  @override
  void initState() {
    super.initState();
    _items = widget.conflicts
        .map((c) => DataFieldConflict(
              fieldName: c.fieldName,
              label: c.label,
              category: c.category,
              existingValue: c.existingValue,
              existingSource: c.existingSource,
              incomingValue: c.incomingValue,
              incomingSource: c.incomingSource,
              supportsKeepBoth: c.supportsKeepBoth,
              choice: c.choice,
            ))
        .toList();
  }

  void _setAll(ConflictChoice choice) {
    setState(() {
      for (final item in _items) {
        if (choice == ConflictChoice.keepBoth && !item.supportsKeepBoth) {
          item.choice = ConflictChoice.change;
        } else {
          item.choice = choice;
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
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
                        'Review Differences for ${widget.dogName}',
                        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
                      ),
                      const Text(
                        'Choose whether to change, ignore, or keep both values when a document differs.',
                        style: TextStyle(fontSize: 12, color: Colors.blueGrey),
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
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton(
                  onPressed: () => _setAll(ConflictChoice.change),
                  child: const Text('Use All New', style: TextStyle(fontSize: 12)),
                ),
                OutlinedButton(
                  onPressed: () => _setAll(ConflictChoice.ignore),
                  child: const Text('Keep All Existing', style: TextStyle(fontSize: 12)),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: _items.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (ctx, i) {
                  final c = _items[i];
                  return Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFCBD5E1)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(c.label, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                        const SizedBox(height: 6),
                        Text(
                          'Current: ${c.existingValue}${c.existingSource.isNotEmpty ? " (${c.existingSource})" : ""}',
                          style: const TextStyle(fontSize: 12.5),
                        ),
                        Text(
                          'New Doc: ${c.incomingValue}${c.incomingSource.isNotEmpty ? " (${c.incomingSource})" : ""}',
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF1E3A8A)),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            ChoiceChip(
                              label: Text('Change (${c.incomingValue})', style: const TextStyle(fontSize: 12)),
                              selected: c.choice == ConflictChoice.change,
                              onSelected: (_) => setState(() => c.choice = ConflictChoice.change),
                            ),
                            ChoiceChip(
                              label: Text('Ignore (${c.existingValue})', style: const TextStyle(fontSize: 12)),
                              selected: c.choice == ConflictChoice.ignore,
                              onSelected: (_) => setState(() => c.choice = ConflictChoice.ignore),
                            ),
                            if (c.supportsKeepBoth)
                              ChoiceChip(
                                label: const Text('Keep Both', style: TextStyle(fontSize: 12)),
                                selected: c.choice == ConflictChoice.keepBoth,
                                onSelected: (_) => setState(() => c.choice = ConflictChoice.keepBoth),
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Result: ${c.resolvedValue}',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF059669)),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: () => Navigator.pop(context, _items),
              icon: const Icon(Icons.check_circle_outline),
              label: const Text('Apply Decisions & Log Changes'),
            ),
          ],
        ),
      ),
    );
  }
}