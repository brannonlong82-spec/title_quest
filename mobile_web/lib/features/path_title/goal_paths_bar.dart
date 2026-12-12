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
    // Conformation
    {'sport': 'conformation', 'code': 'CH', 'name': 'Champion', 'req': 15},
    {'sport': 'conformation', 'code': 'GCH', 'name': 'Grand Champion', 'req': 25},
    {'sport': 'conformation', 'code': 'GCHB', 'name': 'Grand Champion Bronze', 'req': 100},
    {'sport': 'conformation', 'code': 'GCHS', 'name': 'Grand Champion Silver', 'req': 200},
    {'sport': 'conformation', 'code': 'GCHG', 'name': 'Grand Champion Gold', 'req': 400},
    {'sport': 'conformation', 'code': 'GCHP', 'name': 'Grand Champion Platinum', 'req': 800},

    // Scent Work — Overall Level Titles (includes all 4 elements x 3 legs)
    {'sport': 'scent_work', 'code': 'SWN', 'name': 'Scent Work Novice (All 4 Elements)', 'req': 12},
    {'sport': 'scent_work', 'code': 'SWA', 'name': 'Scent Work Advanced (All 4 Elements)', 'req': 12},
    {'sport': 'scent_work', 'code': 'SWE', 'name': 'Scent Work Excellent (All 4 Elements)', 'req': 12},
    {'sport': 'scent_work', 'code': 'SWM', 'name': 'Scent Work Master (All 4 Elements)', 'req': 12},
    {'sport': 'scent_work', 'code': 'SWD', 'name': 'Scent Work Detective', 'req': 10},

    // Scent Work — Container Elements
    {'sport': 'scent_work', 'code': 'SCN', 'name': 'Scent Work Container Novice', 'req': 3},
    {'sport': 'scent_work', 'code': 'SCA', 'name': 'Scent Work Container Advanced', 'req': 3},
    {'sport': 'scent_work', 'code': 'SCE', 'name': 'Scent Work Container Excellent', 'req': 3},
    {'sport': 'scent_work', 'code': 'SCM', 'name': 'Scent Work Container Master', 'req': 3},

    // Scent Work — Interior Elements
    {'sport': 'scent_work', 'code': 'SIN', 'name': 'Scent Work Interior Novice', 'req': 3},
    {'sport': 'scent_work', 'code': 'SIA', 'name': 'Scent Work Interior Advanced', 'req': 3},
    {'sport': 'scent_work', 'code': 'SIE', 'name': 'Scent Work Interior Excellent', 'req': 3},
    {'sport': 'scent_work', 'code': 'SIM', 'name': 'Scent Work Interior Master', 'req': 3},

    // Scent Work — Exterior Elements
    {'sport': 'scent_work', 'code': 'SEN', 'name': 'Scent Work Exterior Novice', 'req': 3},
    {'sport': 'scent_work', 'code': 'SEA', 'name': 'Scent Work Exterior Advanced', 'req': 3},
    {'sport': 'scent_work', 'code': 'SEE', 'name': 'Scent Work Exterior Excellent', 'req': 3},
    {'sport': 'scent_work', 'code': 'SEM', 'name': 'Scent Work Exterior Master', 'req': 3},

    // Scent Work — Buried Elements
    {'sport': 'scent_work', 'code': 'SBN', 'name': 'Scent Work Buried Novice', 'req': 3},
    {'sport': 'scent_work', 'code': 'SBA', 'name': 'Scent Work Buried Advanced', 'req': 3},
    {'sport': 'scent_work', 'code': 'SBE', 'name': 'Scent Work Buried Excellent', 'req': 3},
    {'sport': 'scent_work', 'code': 'SBM', 'name': 'Scent Work Buried Master', 'req': 3},

    // Scent Work — Handler Discrimination
    {'sport': 'scent_work', 'code': 'SHDN', 'name': 'Handler Discrimination Novice', 'req': 3},
    {'sport': 'scent_work', 'code': 'SHDA', 'name': 'Handler Discrimination Advanced', 'req': 3},
    {'sport': 'scent_work', 'code': 'SHDE', 'name': 'Handler Discrimination Excellent', 'req': 3},
    {'sport': 'scent_work', 'code': 'SHDM', 'name': 'Handler Discrimination Master', 'req': 3},

    // Agility
    {'sport': 'agility', 'code': 'NA', 'name': 'Novice Agility', 'req': 3},
    {'sport': 'agility', 'code': 'OA', 'name': 'Open Agility', 'req': 3},
    {'sport': 'agility', 'code': 'AX', 'name': 'Agility Excellent', 'req': 3},
    {'sport': 'agility', 'code': 'MX', 'name': 'Master Agility Excellent', 'req': 10},
    {'sport': 'agility', 'code': 'MACH', 'name': 'Master Agility Champion', 'req': 20},

    // Rally
    {'sport': 'rally', 'code': 'RN', 'name': 'Rally Novice', 'req': 3},
    {'sport': 'rally', 'code': 'RI', 'name': 'Rally Intermediate', 'req': 3},
    {'sport': 'rally', 'code': 'RA', 'name': 'Rally Advanced', 'req': 3},
    {'sport': 'rally', 'code': 'RE', 'name': 'Rally Excellent', 'req': 3},
    {'sport': 'rally', 'code': 'RM', 'name': 'Rally Master', 'req': 10},
    {'sport': 'rally', 'code': 'RACH', 'name': 'Rally Champion', 'req': 20},

    // Obedience
    {'sport': 'obedience', 'code': 'CD', 'name': 'Companion Dog', 'req': 3},
    {'sport': 'obedience', 'code': 'CDX', 'name': 'Companion Dog Excellent', 'req': 3},
    {'sport': 'obedience', 'code': 'UD', 'name': 'Utility Dog', 'req': 3},

    // Fast CAT & Therapy
    {'sport': 'fast_cat', 'code': 'BCAT', 'name': 'BCAT (150 Pts)', 'req': 150},
    {'sport': 'fast_cat', 'code': 'DCAT', 'name': 'DCAT (500 Pts)', 'req': 500},
    {'sport': 'fast_cat', 'code': 'FCAT', 'name': 'FCAT (1000 Pts)', 'req': 1000},
    {'sport': 'therapy', 'code': 'THD', 'name': 'Therapy Dog (50 Visits)', 'req': 50},
    {'sport': 'therapy', 'code': 'THDA', 'name': 'Therapy Dog Advanced (100 Visits)', 'req': 100},
    {'sport': 'therapy', 'code': 'THDD', 'name': 'Therapy Dog Distinguished (400 Visits)', 'req': 400},
  ];

  String selectedSport = 'scent_work';
  List<Map<String, dynamic>> filteredPresets() =>
      presets.where((Map<String, dynamic> p) => p['sport'] == selectedSport).toList();
  Map<String, dynamic> selectedPreset = filteredPresets().first;
  bool setAsPrimary = false;

  const Map<String, String> sportLabels = {
    'scent_work': 'Scent Work',
    'conformation': 'Conformation',
    'agility': 'Agility',
    'rally': 'Rally',
    'obedience': 'Obedience',
    'fast_cat': 'Fast CAT',
    'therapy': 'Therapy Dog',
  };

  return showDialog<Map<String, dynamic>>(
    context: context,
    builder: (BuildContext ctx) => StatefulBuilder(
      builder: (BuildContext ctx, StateSetter setDialogState) {
        final List<Map<String, dynamic>> options = filteredPresets();
        if (!options.contains(selectedPreset)) {
          selectedPreset = options.first;
        }
        return AlertDialog(
          title: Text('Add Title Goal Path for $dogName'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DropdownButtonFormField<String>(
                initialValue: selectedSport,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'AKC Sport', border: OutlineInputBorder()),
                items: sportLabels.entries
                    .map((MapEntry<String, String> e) => DropdownMenuItem<String>(
                          value: e.key,
                          child: Text(e.value),
                        ))
                    .toList(),
                onChanged: (String? val) {
                  if (val != null) {
                    setDialogState(() {
                      selectedSport = val;
                      selectedPreset = filteredPresets().first;
                    });
                  }
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<Map<String, dynamic>>(
                initialValue: selectedPreset,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Select AKC Title Goal', border: OutlineInputBorder()),
                items: options
                    .map((Map<String, dynamic> p) => DropdownMenuItem<Map<String, dynamic>>(
                          value: p,
                          child: Text('${p['code']} — ${p['name']}'),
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
        );
      },
    ),
  );
}