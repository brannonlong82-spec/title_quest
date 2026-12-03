import 'package:flutter/material.dart';
import '../../core/api_client.dart';
import '../../models/dog_profile.dart';

class QuickLogSheet extends StatefulWidget {
  final TitleQuestApi api;
  final List<DogProfile> dogs;
  final int initialDogIndex;
  final String akcDivision;
  final String? prefillEvent;
  final String? prefillJudge;
  final Future<void> Function(String dogCallName) onSaved;

  const QuickLogSheet({
    super.key,
    required this.api,
    required this.dogs,
    required this.initialDogIndex,
    required this.akcDivision,
    this.prefillEvent,
    this.prefillJudge,
    required this.onSaved,
  });

  @override
  State<QuickLogSheet> createState() => _QuickLogSheetState();
}

class _QuickLogSheetState extends State<QuickLogSheet> {
  late int _currentDogIdx;
  late final TextEditingController _eventCtrl;
  late final TextEditingController _judgeCtrl;
  int _dogsDefeated = 11;
  int _livePoints = 3;
  bool _liveMajor = true;
  String _perfOutcome = 'q';
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _currentDogIdx = widget.initialDogIndex.clamp(0, widget.dogs.length - 1);
    _eventCtrl = TextEditingController(text: widget.prefillEvent ?? 'Heartland Kennel Club');
    _judgeCtrl = TextEditingController(text: widget.prefillJudge ?? '');
    _recalcPoints();
  }

  @override
  void dispose() {
    _eventCtrl.dispose();
    _judgeCtrl.dispose();
    super.dispose();
  }

  Future<void> _recalcPoints() async {
    final dog = widget.dogs[_currentDogIdx];
    if (dog.activeSport != 'conformation') return;
    try {
      final res = await widget.api.calculatePoints(
        division: widget.akcDivision,
        breed: dog.breed,
        sex: dog.sex,
        dogsDefeated: _dogsDefeated,
      );
      if (mounted) {
        setState(() {
          _livePoints = (res['points_earned'] as num?)?.toInt() ?? 0;
          _liveMajor = (res['is_major'] as bool?) ?? false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _livePoints = _dogsDefeated >= 11 ? 3 : (_dogsDefeated >= 2 ? 1 : 0);
          _liveMajor = _livePoints >= 3;
        });
      }
    }
  }

  Future<void> _saveLog() async {
    setState(() => _saving = true);
    final dog = widget.dogs[_currentDogIdx];
    final isConf = dog.activeSport == 'conformation';
    final judge = _judgeCtrl.text.trim().isEmpty ? 'R. Vance' : _judgeCtrl.text.trim();

    try {
      await widget.api.createShowLog({
        'dog_id': dog.id,
        'event_name': _eventCtrl.text.trim(),
        'sport': dog.activeSport,
        'class_name': isConf ? 'Open Bitch' : 'Regular Class',
        'outcome': isConf ? 'winners' : _perfOutcome,
        'points_earned': isConf ? _livePoints : (_perfOutcome == 'q' ? 1 : 0),
        'is_major': isConf ? _liveMajor : false,
        'judge_name': judge,
      });
      if (mounted) Navigator.pop(context);
      await widget.onSaved(dog.callName);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error saving log: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final dog = widget.dogs[_currentDogIdx];
    final isConf = dog.activeSport == 'conformation';

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                '15-Second Ringside Quick-Log',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
              ),
              Chip(label: Text(dog.activeSport.toUpperCase())),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 44,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: widget.dogs.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, idx) => ChoiceChip(
                label: Text(widget.dogs[idx].callName),
                selected: idx == _currentDogIdx,
                onSelected: (_) {
                  setState(() => _currentDogIdx = idx);
                  _recalcPoints();
                },
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _eventCtrl,
            decoration: const InputDecoration(
              labelText: 'Show / Trial Name',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 12),
          if (isConf) ...[
            Row(
              children: [
                const Text('Dogs Defeated: ', style: TextStyle(fontWeight: FontWeight.w600)),
                IconButton(
                  onPressed: () {
                    setState(() => _dogsDefeated = (_dogsDefeated - 1).clamp(0, 100));
                    _recalcPoints();
                  },
                  icon: const Icon(Icons.remove_circle_outline),
                ),
                Text('$_dogsDefeated', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                IconButton(
                  onPressed: () {
                    setState(() => _dogsDefeated++);
                    _recalcPoints();
                  },
                  icon: const Icon(Icons.add_circle_outline),
                ),
                const Spacer(),
                Chip(
                  backgroundColor: _liveMajor ? Colors.amber.shade200 : Colors.blue.shade100,
                  label: Text(
                    _liveMajor ? '$_livePoints-Pt MAJOR' : '$_livePoints Pt(s)',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ] else ...[
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'q', label: Text('Q (Qualifying)')),
                ButtonSegment(value: 'nq', label: Text('NQ')),
                ButtonSegment(value: 'absent', label: Text('Absent')),
              ],
              selected: {_perfOutcome},
              onSelectionChanged: (s) => setState(() => _perfOutcome = s.first),
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: _judgeCtrl,
            decoration: const InputDecoration(
              labelText: 'Judge Name (e.g., R. Vance)',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: FilledButton.icon(
              icon: const Icon(Icons.check_circle),
              label: Text(_saving ? 'Saving to Supabase...' : 'Save Result'),
              onPressed: _saving ? null : _saveLog,
            ),
          ),
        ],
      ),
    );
  }
}