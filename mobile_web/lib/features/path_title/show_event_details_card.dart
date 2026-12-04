import 'package:flutter/material.dart';

List<String> classPresetsForSport(String sport, String dogSex) {
  switch (sport.toLowerCase()) {
    case 'conformation':
      return <String>[
        dogSex.toUpperCase() == 'M' ? 'Open Dog' : 'Open Bitch',
        dogSex.toUpperCase() == 'M' ? 'Open Bitch' : 'Open Dog',
        'Puppy 6–9 Mos',
        'Puppy 9–12 Mos',
        '12–18 Months',
        'Novice',
        'Amateur-Owner-Handler',
        'Bred-By-Exhibitor Puppy',
        'Bred-By-Exhibitor Adult',
        'American-Bred',
        'Best of Breed / Specials (GCH)',
        'Veterans',
      ];
    case 'agility':
      return const <String>[
        'Novice Standard (NA)',
        'Open Standard (OA)',
        'Excellent / Master Standard (AX/MX)',
        'Novice JWW (NAJ)',
        'Open JWW (OAJ)',
        'Excellent / Master JWW (AXJ/MXJ)',
        'Master Double Q (Std + JWW)',
        'FAST',
        'Time 2 Beat (T2B)',
        'Premier Standard / JWW',
      ];
    case 'rally':
      return const <String>[
        'Rally Novice A',
        'Rally Novice B',
        'Rally Intermediate',
        'Rally Advanced A',
        'Rally Advanced B',
        'Rally Excellent A',
        'Rally Excellent B',
        'Rally Master',
        'Rally Choice',
        'RACH Triple Q',
      ];
    case 'obedience':
      return const <String>[
        'Beginner Novice A / B',
        'Novice A',
        'Novice B',
        'Open A',
        'Open B',
        'Utility A',
        'Utility B',
        'UDX Double Q (Open B + Utility B)',
      ];
    case 'scent_work':
      return const <String>[
        'Container Novice',
        'Container Advanced',
        'Container Excellent',
        'Interior Novice / Adv / Exc',
        'Exterior Novice / Adv / Exc',
        'Buried Novice / Adv / Exc',
        'Handler Discrimination',
        'Detective',
      ];
    case 'fast_cat':
      return const <String>['100-Yard Dash — Run 1', '100-Yard Dash — Run 2'];
    case 'therapy':
      return const <String>['Hospital / Clinical Visit', 'School / Reading Visit', 'Assisted Living Visit'];
    default:
      return const <String>['Regular Class'];
  }
}

class ShowEventDetailsCard extends StatelessWidget {
  final bool editingDetails;
  final bool savingDetails;
  final bool isHighlight;
  final String sport;
  final String dogSex;
  final String eventName;
  final String dateLabel;
  final String className;
  final String judgeName;
  final String resultBadge;
  final String notes;
  final bool majorOrQ;
  final TextEditingController eventCtrl;
  final TextEditingController dateCtrl;
  final TextEditingController classCtrl;
  final TextEditingController judgeCtrl;
  final TextEditingController ptsCtrl;
  final TextEditingController notesCtrl;
  final ValueChanged<String> onSelectPresetClass;
  final ValueChanged<bool> onToggleMajorOrQ;
  final VoidCallback onSaveDetails;

  const ShowEventDetailsCard({
    super.key,
    required this.editingDetails,
    required this.savingDetails,
    required this.isHighlight,
    required this.sport,
    required this.dogSex,
    required this.eventName,
    required this.dateLabel,
    required this.className,
    required this.judgeName,
    required this.resultBadge,
    required this.notes,
    required this.majorOrQ,
    required this.eventCtrl,
    required this.dateCtrl,
    required this.classCtrl,
    required this.judgeCtrl,
    required this.ptsCtrl,
    required this.notesCtrl,
    required this.onSelectPresetClass,
    required this.onToggleMajorOrQ,
    required this.onSaveDetails,
  });

  @override
  Widget build(BuildContext context) {
    final List<String> classPresets = classPresetsForSport(sport, dogSex);

    if (editingDetails) {
      return Container(
        width: double.infinity,
        margin: const EdgeInsets.only(top: 8, bottom: 14),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFF93C5FD)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Edit Logged Show Details', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: eventCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Show / Trial Name',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: dateCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Date (YYYY-MM-DD)',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: classPresets.contains(classCtrl.text) ? classCtrl.text : null,
              hint: const Text('Pick Standard AKC Class...'),
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Quick-Select Class',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              items: classPresets
                  .map((String c) => DropdownMenuItem<String>(
                        value: c,
                        child: Text(c, style: const TextStyle(fontSize: 13)),
                      ))
                  .toList(),
              onChanged: (String? v) {
                if (v != null) onSelectPresetClass(v);
              },
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: classCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Class Name',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: judgeCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Judge Name',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                SizedBox(
                  width: 110,
                  child: TextField(
                    controller: ptsCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: sport == 'conformation' ? 'Points' : 'Legs / Pts',
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: majorOrQ,
                    onChanged: (bool? v) => onToggleMajorOrQ(v ?? false),
                    title: Text(
                      sport == 'conformation' ? '3–5 Pt Major Win' : 'Qualifying Leg (Q)',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            TextField(
              controller: notesCtrl,
              decoration: const InputDecoration(
                labelText: 'Ringside Notes / Awards',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: savingDetails ? null : onSaveDetails,
                icon: const Icon(Icons.save, size: 16),
                label: Text(savingDetails ? 'Saving...' : 'Save Show Changes'),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 8, bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(eventName, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                    const SizedBox(height: 4),
                    Text(
                      'Date: $dateLabel  •  Sport: ${sport.toUpperCase()}',
                      style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
                    ),
                    Text(
                      'Class: $className  •  Judge: $judgeName',
                      style: const TextStyle(fontSize: 12, color: Color(0xFF475569), fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Chip(
                visualDensity: VisualDensity.compact,
                backgroundColor: isHighlight ? Colors.amber.shade200 : const Color(0xFFE2E8F0),
                label: Text(
                  resultBadge,
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 11),
                ),
              ),
            ],
          ),
          if (notes.trim().isNotEmpty) ...[
            const Divider(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.notes, size: 15, color: Colors.blueGrey),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    notes.trim(),
                    style: const TextStyle(fontSize: 12, color: Color(0xFF334155)),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}