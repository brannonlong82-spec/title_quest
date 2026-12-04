import 'package:flutter/material.dart';
import '../../core/api_client.dart';

class GoalPathsBar extends StatelessWidget {
  final List<JsonObj> allGoals;
  final String capLabel;
  final String goalFilterCode;
  final ValueChanged<String> onSelectFilterCode;
  final VoidCallback onAddGoal;
  final ValueChanged<String> onDeleteGoal;

  const GoalPathsBar({
    super.key,
    required this.allGoals,
    required this.capLabel,
    required this.goalFilterCode,
    required this.onSelectFilterCode,
    required this.onAddGoal,
    required this.onDeleteGoal,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Active Goal Paths (${allGoals.length} / $capLabel)',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF334155)),
              ),
              FilledButton.tonalIcon(
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                ),
                onPressed: onAddGoal,
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Add Goal Path', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              if (allGoals.length > 1)
                ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  label: Text(
                    'All Paths (${allGoals.length})',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                  ),
                  selected: goalFilterCode == '__ALL__',
                  onSelected: (_) => onSelectFilterCode('__ALL__'),
                ),
              ...allGoals.map((JsonObj g) {
                final String code = (g['target_code'] ?? '').toString().toUpperCase();
                final String name = (g['target_name'] ?? code).toString();
                final String sport = (g['sport'] ?? '').toString().toUpperCase().replaceAll('_', ' ');
                final String goalId = (g['id'] ?? '').toString();
                final bool selected = goalFilterCode == code;

                return InputChip(
                  visualDensity: VisualDensity.compact,
                  selected: selected,
                  selectedColor: const Color(0xFFDBEAFE),
                  avatar: Icon(
                    Icons.flag,
                    size: 15,
                    color: selected ? const Color(0xFF1E3A8A) : Colors.teal.shade700,
                  ),
                  label: Text(
                    '$code • $name ($sport)',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    ),
                  ),
                  onPressed: () {
                    final String next = (goalFilterCode == code && allGoals.length > 1) ? '__ALL__' : code;
                    onSelectFilterCode(next);
                  },
                  onDeleted: (allGoals.length > 1 && goalId.isNotEmpty && !goalId.startsWith('primary-'))
                      ? () => onDeleteGoal(goalId)
                      : null,
                );
              }),
            ],
          ),
        ],
      ),
    );
  }
}

Future<Map<String, dynamic>?> showAddGoalPathDialog(BuildContext context, String dogName) {
  const List<Map<String, dynamic>> presets = <Map<String, dynamic>>[
    {'sport': 'conformation', 'code': 'CH', 'name': 'Champion', 'req': 15},
    {'sport': 'conformation', 'code': 'GCH', 'name': 'Grand Champion', 'req': 25},
    {'sport': 'conformation', 'code': 'GCHB', 'name': 'Grand Champion Bronze', 'req': 100},
    {'sport': 'conformation', 'code': 'GCHS', 'name': 'Grand Champion Silver', 'req': 200},
    {'sport': 'conformation', 'code': 'GCHG', 'name': 'Grand Champion Gold', 'req': 400},
    {'sport': 'conformation', 'code': 'GCHP', 'name': 'Grand Champion Platinum', 'req': 800},
    {'sport': 'agility', 'code': 'NA', 'name': 'Novice Agility', 'req': 3},
    {'sport': 'agility', 'code': 'OA', 'name': 'Open Agility', 'req': 3},
    {'sport': 'agility', 'code': 'AX', 'name': 'Agility Excellent', 'req': 3},
    {'sport': 'agility', 'code': 'MX', 'name': 'Master Agility Excellent', 'req': 10},
    {'sport': 'agility', 'code': 'MACH', 'name': 'Master Agility Champion', 'req': 20},
    {'sport': 'rally', 'code': 'RN', 'name': 'Rally Novice', 'req': 3},
    {'sport': 'rally', 'code': 'RA', 'name': 'Rally Advanced', 'req': 3},
    {'sport': 'rally', 'code': 'RE', 'name': 'Rally Excellent', 'req': 3},
    {'sport': 'rally', 'code': 'RM', 'name': 'Rally Master', 'req': 10},
    {'sport': 'rally', 'code': 'RACH', 'name': 'Rally Champion', 'req': 20},
    {'sport': 'obedience', 'code': 'CD', 'name': 'Companion Dog', 'req': 3},
    {'sport': 'obedience', 'code': 'CDX', 'name': 'Companion Dog Excellent', 'req': 3},
    {'sport': 'obedience', 'code': 'UD', 'name': 'Utility Dog', 'req': 3},
    {'sport': 'scent_work', 'code': 'SCN', 'name': 'Scent Work Container Novice', 'req': 3},
    {'sport': 'scent_work', 'code': 'SCA', 'name': 'Scent Work Container Advanced', 'req': 3},
    {'sport': 'scent_work', 'code': 'SCE', 'name': 'Scent Work Container Excellent', 'req': 3},
    {'sport': 'fast_cat', 'code': 'BCAT', 'name': 'BCAT (150 Pts)', 'req': 150},
    {'sport': 'fast_cat', 'code': 'DCAT', 'name': 'DCAT (500 Pts)', 'req': 500},
    {'sport': 'fast_cat', 'code': 'FCAT', 'name': 'FCAT (1000 Pts)', 'req': 1000},
    {'sport': 'therapy', 'code': 'THD', 'name': 'Therapy Dog (50 Visits)', 'req': 50},
    {'sport': 'therapy', 'code': 'THDA', 'name': 'Therapy Dog Advanced (100 Visits)', 'req': 100},
    {'sport': 'therapy', 'code': 'THDD', 'name': 'Therapy Dog Distinguished (400 Visits)', 'req': 400},
  ];

  Map<String, dynamic> selectedPreset = presets.first;
  bool setAsPrimary = false;

  return showDialog<Map<String, dynamic>>(
    context: context,
    builder: (BuildContext ctx) => StatefulBuilder(
      builder: (BuildContext ctx, StateSetter setDialogState) => AlertDialog(
        title: Text('Add Title Goal Path for $dogName'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DropdownButtonFormField<Map<String, dynamic>>(
              initialValue: selectedPreset,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Select AKC Title Goal', border: OutlineInputBorder()),
              items: presets
                  .map((Map<String, dynamic> p) => DropdownMenuItem<Map<String, dynamic>>(
                        value: p,
                        child: Text('${p['code']} — ${p['name']} (${p['sport'].toString().toUpperCase()})'),
                      ))
                  .toList(),
              onChanged: (Map<String, dynamic>? val) {
                if (val != null) setDialogState(() => selectedPreset = val);
              },
            ),
            const SizedBox(height: 12),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: setAsPrimary,
              onChanged: (bool? v) => setDialogState(() => setAsPrimary = v ?? false),
              title: const Text('Also make this the primary headline goal on My Team', style: TextStyle(fontSize: 13)),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx, <String, dynamic>{
                'sport': selectedPreset['sport'],
                'target_code': selectedPreset['code'],
                'target_name': selectedPreset['name'],
                'required_count': selectedPreset['req'],
                'set_primary': setAsPrimary,
              });
            },
            child: const Text('Add Goal Path'),
          ),
        ],
      ),
    ),
  );
}