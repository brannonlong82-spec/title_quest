import 'package:flutter/material.dart';
import '../../core/api_client.dart';
import '../../models/dog_profile.dart';

class HeatTrackerSheet extends StatefulWidget {
  final TitleQuestApi api;
  final List<DogProfile> dogs;
  final DogProfile? initialDog;

  const HeatTrackerSheet({
    super.key,
    required this.api,
    required this.dogs,
    this.initialDog,
  });

  @override
  State<HeatTrackerSheet> createState() => _HeatTrackerSheetState();
}

class _HeatTrackerSheetState extends State<HeatTrackerSheet> {
  late List<DogProfile> _females;
  late DogProfile _selectedDog;
  List<JsonObj> _cycles = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    final femaleList = widget.dogs.where((d) => d.sex.toUpperCase() == 'F').toList();
    _females = femaleList.isNotEmpty ? femaleList : widget.dogs;
    _selectedDog = (widget.initialDog != null && _females.any((d) => d.id == widget.initialDog!.id))
        ? widget.initialDog!
        : _females.first;
    _loadCycles();
  }

  Future<void> _loadCycles() async {
    setState(() => _loading = true);
    try {
      final list = await widget.api.fetchHeatCycles(_selectedDog.id);
      if (mounted) setState(() => _cycles = list);
    } catch (_) {} finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  int _cycleDay(String startDateStr) {
    final start = DateTime.tryParse(startDateStr);
    if (start == null) return 1;
    final diff = DateTime.now().difference(start).inDays + 1;
    return diff < 1 ? 1 : diff;
  }

  void _openLogNewCycleDialog() {
    final startCtrl = TextEditingController(text: DateTime.now().toIso8601String().substring(0, 10));
    final sireCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    String method = 'natural';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('Log Heat Cycle — ${_selectedDog.callName}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: startCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Day 1 of Proestrus (YYYY-MM-DD)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: sireCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Planned Sire (Optional)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: method,
                  decoration: const InputDecoration(
                    labelText: 'Breeding Method',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: const [
                    DropdownMenuItem(value: 'natural', child: Text('Natural Breeding')),
                    DropdownMenuItem(value: 'fresh_ai', child: Text('Fresh Side-by-Side AI')),
                    DropdownMenuItem(value: 'chilled_ai', child: Text('Chilled Shipped Semen AI')),
                    DropdownMenuItem(value: 'frozen_surgical', child: Text('Frozen / TCI / Surgical AI')),
                  ],
                  onChanged: (v) => setDialogState(() => method = v ?? 'natural'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: notesCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Notes (Behavior, swelling, flagging)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                Navigator.pop(ctx);
                await widget.api.createHeatCycle({
                  'dog_id': _selectedDog.id,
                  'start_date': startCtrl.text.trim(),
                  'sire_name': sireCtrl.text.trim(),
                  'breeding_method': method,
                  'notes': notesCtrl.text.trim(),
                });
                await _loadCycles();
              },
              child: const Text('Start Cycle Tracking'),
            ),
          ],
        ),
      ),
    );
  }

  void _openLogProgesteroneDialog(String cycleId) {
    final dateCtrl = TextEditingController(text: DateTime.now().toIso8601String().substring(0, 10));
    final levelCtrl = TextEditingController(text: '5.4');
    final notesCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Log Progesterone Test'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: dateCtrl,
              decoration: const InputDecoration(
                labelText: 'Draw Date (YYYY-MM-DD)',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: levelCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Progesterone Level (ng/mL)',
                helperText: '5.0–8.0 ng/mL = Ovulation • 10–20 ng/mL = Prime Mating',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: notesCtrl,
              decoration: const InputDecoration(
                labelText: 'Lab / Clinic Notes',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              final level = double.tryParse(levelCtrl.text.trim()) ?? 1.0;
              Navigator.pop(ctx);
              await widget.api.addProgesteroneLog(cycleId, {
                'test_date': dateCtrl.text.trim(),
                'level_ng_ml': level,
                'notes': notesCtrl.text.trim(),
              });
              await _loadCycles();
            },
            child: const Text('Save Progesterone'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.88,
      minChildSize: 0.6,
      maxChildSize: 0.95,
      expand: false,
      builder: (ctx, scrollCtrl) => Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Breeder Heat & Ovulation Tracker',
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
                ),
                IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(ctx)),
              ],
            ),
            SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _females.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, idx) {
                  final f = _females[idx];
                  return ChoiceChip(
                    label: Text(f.callName),
                    selected: f.id == _selectedDog.id,
                    onSelected: (_) {
                      setState(() => _selectedDog = f);
                      _loadCycles();
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: _openLogNewCycleDialog,
              icon: const Icon(Icons.favorite),
              label: Text('Log Day 1 of Heat Cycle for ${_selectedDog.callName}'),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _cycles.isEmpty
                      ? const Center(
                          child: Text(
                            'No heat cycles logged yet.\nTap above on Day 1 of proestrus to project ovulation & prime mating dates.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.blueGrey),
                          ),
                        )
                      : ListView.builder(
                          controller: scrollCtrl,
                          itemCount: _cycles.length,
                          itemBuilder: (_, idx) {
                            final c = _cycles[idx];
                            final dayNum = _cycleDay(c['start_date'].toString());
                            final ovulation = (c['ovulation_date'] ?? '').toString();
                            final whelp = (c['projected_whelping_date'] ?? '').toString();
                            final progLogs = (c['progesterone_logs'] as List<dynamic>? ?? []);

                            return Card(
                              margin: const EdgeInsets.only(bottom: 12),
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          'Started ${c['start_date']} • Day $dayNum',
                                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                                        ),
                                        Chip(
                                          backgroundColor: ovulation.isNotEmpty
                                              ? const Color(0xFFFEF3C7)
                                              : const Color(0xFFEDE9FE),
                                          label: Text(
                                            ovulation.isNotEmpty ? 'OVULATION CONFIRMED' : 'ACTIVE CYCLE',
                                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFECFDF5),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(color: const Color(0xFFA7F3D0)),
                                      ),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Prime Mating Window: ${c['prime_window_start']} to ${c['prime_window_end']}',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w800,
                                              color: Color(0xFF065F46),
                                            ),
                                          ),
                                          if (ovulation.isNotEmpty)
                                            Text('Ovulation Date: $ovulation • Est. Whelping (63d): $whelp'),
                                          Text('Next Projected Heat (~6 mos): ${c['next_expected_heat']}'),
                                        ],
                                      ),
                                    ),
                                    if ((c['sire_name'] ?? '').toString().isNotEmpty) ...[
                                      const SizedBox(height: 6),
                                      Text('Planned Sire: ${c['sire_name']} (${c['breeding_method']})'),
                                    ],
                                    const Divider(height: 18),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          'Progesterone Tests (${progLogs.length})',
                                          style: const TextStyle(fontWeight: FontWeight.bold),
                                        ),
                                        OutlinedButton.icon(
                                          onPressed: () => _openLogProgesteroneDialog(c['id'].toString()),
                                          icon: const Icon(Icons.science, size: 16),
                                          label: const Text('+ Progesterone'),
                                        ),
                                      ],
                                    ),
                                    ...progLogs.map((p) {
                                      final pm = p as Map<String, dynamic>;
                                      return Padding(
                                        padding: const EdgeInsets.only(top: 6),
                                        child: Text(
                                          '• ${pm['test_date']}: ${pm['level_ng_ml']} ng/mL — ${pm['status_label']}',
                                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                                        ),
                                      );
                                    }),
                                  ],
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