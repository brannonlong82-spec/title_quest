import '../../core/utils/k9_haptics.dart';
import 'package:flutter/material.dart';
import '../../core/api_client.dart';
import '../../models/dog_profile.dart';
import '../path_title/path_to_title_view.dart';

class QuickLogSheet extends StatefulWidget {
  final TitleQuestApi api;
  final List<DogProfile> dogs;
  final int initialDogIndex;
  final String akcDivision;
  final Map<String, List<ShowHistoryItem>> historyByDogId;
  final String? prefillEvent;
  final String? prefillClass;
  final String? prefillJudge;
  final Future<void> Function() onSaved;

  const QuickLogSheet({
    super.key,
    required this.api,
    required this.dogs,
    required this.initialDogIndex,
    required this.akcDivision,
    required this.historyByDogId,
    this.prefillEvent,
    this.prefillClass,
    this.prefillJudge,
    required this.onSaved,
  });

  @override
  State<QuickLogSheet> createState() => _QuickLogSheetState();
}

class _QuickLogSheetState extends State<QuickLogSheet> {
  static const Map<String, String> _sportLabels = <String, String>{
    'conformation': 'Conformation',
    'agility': 'Agility',
    'rally': 'Rally',
    'obedience': 'Obedience',
    'scent_work': 'Scent Work',
    'fast_cat': 'Fast CAT',
    'therapy': 'Therapy Dog',
  };

  static const Map<String, List<String>> _eventsBySport = <String, List<String>>{
    'agility': <String>[
      'Novice Standard (NA)',
      'Open Standard (OA)',
      'Excellent / Master Standard (AX/MX)',
      'Novice Jumpers With Weaves (NAJ)',
      'Open Jumpers With Weaves (OAJ)',
      'Excellent / Master JWW (AXJ/MXJ)',
      'Master Double Q (Std + JWW)',
      'FAST — Novice / Open / Master',
      'Time 2 Beat (T2B)',
      'Premier Standard',
      'Premier Jumpers (PAD/PJD)',
    ],
    'rally': <String>[
      'Rally Novice A (RN)',
      'Rally Novice B (RN)',
      'Rally Intermediate (RI)',
      'Rally Advanced A (RA)',
      'Rally Advanced B (RA)',
      'Rally Excellent A (RE)',
      'Rally Excellent B (RE)',
      'Rally Master (RM)',
      'Rally Choice (RC)',
      'RACH Triple Q (Adv B + Exc B + Master)',
    ],
    'obedience': <String>[
      'Beginner Novice A / B (BN)',
      'Novice A (CD)',
      'Novice B (CD)',
      'Preferred Novice (PCD)',
      'Graduate Novice (GN)',
      'Open A (CDX)',
      'Open B (CDX)',
      'Preferred Open (PCDX)',
      'Graduate Open (GO)',
      'Utility A (UD)',
      'Utility B (UD)',
      'UDX Double Q (Open B + Utility B)',
    ],
    'scent_work': <String>[
      'Container — Novice (SCN)',
      'Container — Advanced (SCA)',
      'Container — Excellent (SCE)',
      'Container — Master (SCM)',
      'Interior — Novice (SIN)',
      'Interior — Advanced (SIA)',
      'Interior — Excellent (SIE)',
      'Interior — Master (SIM)',
      'Exterior — Novice (SEN)',
      'Exterior — Advanced (SEA)',
      'Exterior — Excellent (SEE)',
      'Exterior — Master (SEM)',
      'Buried — Novice (SBN)',
      'Buried — Advanced (SBA)',
      'Buried — Excellent (SBE)',
      'Buried — Master (SBM)',
      'Handler Discrimination (SHDN/A/E/M)',
      'Detective (SWT)',
    ],
    'fast_cat': <String>[
      '100-Yard Dash — Run 1',
      '100-Yard Dash — Run 2',
    ],
    'therapy': <String>[
      'Hospital / Medical Facility Visit',
      'School / Reading Program Visit',
      'Nursing Home / Assisted Living Visit',
      'Community / Campus Therapy Visit',
    ],
    'conformation': <String>[
      'Puppy 6–9 Mos',
      'Puppy 9–12 Mos',
      '12–18 Months',
      'Bred-By-Exhibitor',
      'American-Bred',
      'Open Dog',
      'Open Bitch',
      'Best of Breed / Specials (GCH)',
    ],
  };

  late int _dogIdx;
  late List<String> _selectedSports;
  late Map<String, String> _selectedClassBySport;
  String _selectedShowPreset = '__custom__';

  final TextEditingController _eventCtrl = TextEditingController();
  final TextEditingController _customClassCtrl = TextEditingController();
  final TextEditingController _judgeCtrl = TextEditingController();
  final TextEditingController _scoreCtrl = TextEditingController();
  final TextEditingController _notesCtrl = TextEditingController();

  DateTime _eventDate = DateTime.now();
  int _dogsDefeated = 10;
  int _livePoints = 3;
  bool _liveMajor = true;
  String _perfOutcome = 'q';
  String _placement = 'none';
  bool _saving = false;

  List<JsonObj> _dogGoals = <JsonObj>[];
  List<JsonObj> _knownShowOptions = <JsonObj>[];

  DogProfile get _dog => widget.dogs[_dogIdx];
  String get _primarySelectedSport => _selectedSports.first;

  @override
  void initState() {
    super.initState();
    _dogIdx = widget.initialDogIndex.clamp(0, widget.dogs.length - 1);
    final String initSport = _normalizeSport(_dog.activeSport);
    _selectedSports = <String>[initSport];
    _selectedClassBySport = <String, String>{
      initSport: _defaultClassForSport(initSport, _dog.sex),
    };

    if (widget.prefillEvent != null && widget.prefillEvent!.trim().isNotEmpty) {
      _eventCtrl.text = widget.prefillEvent!.trim();
    }
    if (widget.prefillJudge != null && widget.prefillJudge!.trim().isNotEmpty) {
      _judgeCtrl.text = widget.prefillJudge!.trim();
    }
    if (widget.prefillClass != null && widget.prefillClass!.trim().isNotEmpty) {
      final List<String> opts = _classesForSport(initSport);
      if (opts.contains(widget.prefillClass!.trim())) {
        _selectedClassBySport[initSport] = widget.prefillClass!.trim();
      } else {
        _selectedClassBySport[initSport] = '__custom_class__';
        _customClassCtrl.text = widget.prefillClass!.trim();
      }
    }

    _buildShowPresets();
    _loadDogGoalsAndSchedule();
    _recalcConformationPoints();
  }

  @override
  void dispose() {
    _eventCtrl.dispose();
    _customClassCtrl.dispose();
    _judgeCtrl.dispose();
    _scoreCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  String _normalizeSport(String raw) {
    final String s = raw.trim().toLowerCase();
    return _sportLabels.containsKey(s) ? s : 'conformation';
  }

  List<String> _classesForSport(String sport) {
    return _eventsBySport[sport] ?? const <String>['Regular Qualifying Class'];
  }

  String _defaultClassForSport(String sport, String sex) {
    if (sport == 'conformation') {
      return sex.toUpperCase() == 'M' ? 'Open Dog' : 'Open Bitch';
    }
    return _classesForSport(sport).first;
  }

  void _buildShowPresets() {
    final Map<String, JsonObj> seen = <String, JsonObj>{};

    for (final List<ShowHistoryItem> logs in widget.historyByDogId.values) {
      for (final ShowHistoryItem item in logs) {
        final String name = item.eventName.trim();
        if (name.isNotEmpty && !seen.containsKey(name.toLowerCase())) {
          seen[name.toLowerCase()] = <String, dynamic>{
            'key': 'hist:${name.toLowerCase()}',
            'event_name': name,
            'subtitle': 'Recent Logged Show',
            'judge_name': item.judgeName,
            'sport': item.sport,
            'class_name': item.className,
          };
        }
      }
    }

    _knownShowOptions = seen.values.toList();
    if (_eventCtrl.text.trim().isEmpty && _knownShowOptions.isNotEmpty) {
      final JsonObj first = _knownShowOptions.first;
      _selectedShowPreset = first['key'] as String;
      _eventCtrl.text = (first['event_name'] ?? '').toString();
    }
  }

  Future<void> _loadDogGoalsAndSchedule() async {
    try {
      final List<JsonObj> goals = await widget.api.fetchDogGoals(_dog.id);
      if (mounted) {
        setState(() => _dogGoals = goals);
      }
    } catch (_) {}

    try {
      final JsonObj sched = await widget.api.fetchShowSchedule();
      final List<dynamic> runs = (sched['runs'] as List<dynamic>?) ?? const [];
      final Map<String, JsonObj> merged = <String, JsonObj>{};

      for (final dynamic raw in runs) {
        if (raw is Map) {
          final String evName = (raw['event_name'] ?? '').toString().trim();
          if (evName.isEmpty) continue;
          final String dogName = (raw['dog_name'] ?? '').toString().trim();
          final String cls = (raw['class_name'] ?? '').toString().trim();
          final String judge = (raw['judge_name'] ?? '').toString().trim();
          final String sport = (raw['sport'] ?? '').toString().trim().toLowerCase();
          final String k = 'sched:$evName|$cls|$dogName';
          merged[k] = <String, dynamic>{
            'key': k,
            'event_name': evName,
            'subtitle': '${dogName.isNotEmpty ? "$dogName • " : ""}${cls.isNotEmpty ? cls : "Scheduled Run"}',
            'judge_name': judge,
            'sport': sport,
            'class_name': cls,
          };
        }
      }

      for (final JsonObj existing in _knownShowOptions) {
        merged.putIfAbsent(existing['key'] as String, () => existing);
      }

      if (mounted && merged.isNotEmpty) {
        setState(() {
          _knownShowOptions = merged.values.toList();
          if (_eventCtrl.text.trim().isEmpty) {
            final JsonObj first = _knownShowOptions.first;
            _selectedShowPreset = first['key'] as String;
            _eventCtrl.text = (first['event_name'] ?? '').toString();
          }
        });
      }
    } catch (_) {}
  }

  Future<void> _recalcConformationPoints() async {
    if (!_selectedSports.contains('conformation')) return;
    try {
      final JsonObj res = await widget.api.calculatePoints(
        division: widget.akcDivision.isNotEmpty ? widget.akcDivision : 'Division 4 (Midwest)',
        breed: _dog.breed,
        sex: _dog.sex,
        dogsDefeated: _dogsDefeated,
      );
      if (mounted) {
        setState(() {
          _livePoints = (res['points_earned'] as num?)?.toInt() ?? 0;
          _liveMajor = res['is_major'] == true;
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

  void _onSelectDog(int idx) {
    setState(() {
      _dogIdx = idx;
      final String initSport = _normalizeSport(_dog.activeSport);
      _selectedSports = <String>[initSport];
      _selectedClassBySport = <String, String>{
        initSport: _defaultClassForSport(initSport, _dog.sex),
      };
      _dogGoals = <JsonObj>[];
    });
    _loadDogGoalsAndSchedule();
    _recalcConformationPoints();
  }

  Future<void> _openMultiSportDropdown(List<String> orderedSports, Set<String> goalSports) async {
    final Set<String> tempSelected = Set<String>.from(_selectedSports);

    await showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => StatefulBuilder(
        builder: (BuildContext ctx, StateSetter setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Select Sport / Venue Disciplines', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              SizedBox(height: 2),
              Text(
                'Check one or multiple sports if qualifying across disciplines',
                style: TextStyle(fontSize: 12, color: Colors.blueGrey, fontWeight: FontWeight.normal),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: orderedSports.map((String sp) {
                final bool checked = tempSelected.contains(sp);
                final bool isGoal = goalSports.contains(sp);
                return CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: checked,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: Row(
                    children: [
                      Text(
                        _sportLabels[sp] ?? sp.toUpperCase(),
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                      ),
                      if (isGoal) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFDBEAFE),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text(
                            'ACTIVE GOAL',
                            style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Color(0xFF1E3A8A)),
                          ),
                        ),
                      ],
                    ],
                  ),
                  onChanged: (bool? val) {
                    setDialogState(() {
                      if (val == true) {
                        tempSelected.add(sp);
                      } else if (tempSelected.length > 1) {
                        tempSelected.remove(sp);
                      }
                    });
                  },
                );
              }).toList(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                setState(() {
                  _selectedSports = orderedSports.where((String s) => tempSelected.contains(s)).toList();
                  for (final String sp in _selectedSports) {
                    _selectedClassBySport.putIfAbsent(sp, () => _defaultClassForSport(sp, _dog.sex));
                  }
                });
                if (_selectedSports.contains('conformation')) {
                  _recalcConformationPoints();
                }
                Navigator.pop(ctx);
              },
              child: Text('Done (${tempSelected.length})'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickDate() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _eventDate,
      firstDate: DateTime(2015),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null && mounted) {
      setState(() => _eventDate = picked);
    }
  }

  String _formatIsoDate(DateTime d) {
    final String m = d.month.toString().padLeft(2, '0');
    final String day = d.day.toString().padLeft(2, '0');
    return '${d.year}-$m-$day';
  }

  Future<void> _submitLog() async {
    final String eventName = _eventCtrl.text.trim().isEmpty
        ? 'AKC Sanctioned Trial'
        : _eventCtrl.text.trim();
    final String judge = _judgeCtrl.text.trim().isEmpty ? 'AKC Judge' : _judgeCtrl.text.trim();
    final double parsedScore = double.tryParse(_scoreCtrl.text.trim()) ?? 0.0;
    final int? parsedPlace = _placement == 'none' ? null : int.tryParse(_placement);

    setState(() => _saving = true);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);

    try {
      for (final String sp in _selectedSports) {
        final bool isConf = sp == 'conformation';
        final String rawCls = _selectedClassBySport[sp] ?? _defaultClassForSport(sp, _dog.sex);
        final String resolvedClass = rawCls == '__custom_class__'
            ? (_customClassCtrl.text.trim().isEmpty
                ? (_sportLabels[sp] ?? 'Regular Class')
                : _customClassCtrl.text.trim())
            : rawCls;

        int pointsToSave = 0;
        if (isConf) {
          pointsToSave = _livePoints;
        } else if (sp == 'fast_cat' && _perfOutcome == 'q') {
          pointsToSave = parsedScore.round() > 0 ? parsedScore.round() : 10;
        } else if (_perfOutcome == 'q') {
          pointsToSave = 1;
        }

        await widget.api.saveQuickLogEntry(<String, dynamic>{
          'dog_id': _dog.id,
          'event_name': eventName,
          'event_date': _formatIsoDate(_eventDate),
          'sport': sp,
          'class_name': resolvedClass,
          'outcome': isConf ? (_livePoints > 0 ? 'winners' : 'shown') : _perfOutcome,
          'score': parsedScore,
          'placement': ?parsedPlace,
          'points_earned': pointsToSave,
          'is_major': isConf ? _liveMajor : false,
          'dogs_defeated': isConf ? _dogsDefeated : 0,
          'judge_name': judge,
          'notes': _notesCtrl.text.trim(),
        });
      }

      if ((_selectedSports.contains('conformation') && _liveMajor) || (_selectedSports.any((String s) => s != 'conformation') && _perfOutcome == 'q')) { K9Haptics.celebrate(); } else { K9Haptics.success(); }
      await widget.onSaved();
      if (mounted) Navigator.pop(context);

      final String sportsSummary = _selectedSports.map((String s) => _sportLabels[s] ?? s).join(', ');
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            _selectedSports.length > 1
                ? 'Logged $eventName across ${_selectedSports.length} sports ($sportsSummary) for ${_dog.callName}!'
                : 'Logged $eventName ($sportsSummary) for ${_dog.callName}!',
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
      }
      messenger.showSnackBar(
        SnackBar(content: Text('Could not save log: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool hasConformation = _selectedSports.contains('conformation');
    final bool hasPerformance = _selectedSports.any((String s) => s != 'conformation');

    final Set<String> goalSports = <String>{
      _normalizeSport(_dog.activeSport),
      ..._dogGoals.map((JsonObj g) => _normalizeSport((g['sport'] ?? '').toString())),
    };
    final List<String> orderedSports = <String>[
      ...goalSports,
      ..._sportLabels.keys.where((String k) => !goalSports.contains(k)),
    ];

    final String selectedSportsSummary = _selectedSports
        .map((String s) => _sportLabels[s] ?? s.toUpperCase())
        .join('  •  ');

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 18,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Ringside Quick-Log',
                        style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
                      ),
                      Text(
                        'Select dog, one or more sports, and the event/class for each Q or win',
                        style: TextStyle(fontSize: 11, color: Colors.blueGrey),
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
            const SizedBox(height: 10),

            // 1. Dog Selector Strip
            SizedBox(
              height: 40,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: widget.dogs.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, int idx) => ChoiceChip(
                  label: Text(widget.dogs[idx].callName),
                  selected: idx == _dogIdx,
                  onSelected: (_) { K9Haptics.tap(); _onSelectDog(idx); },
                ),
              ),
            ),
            const SizedBox(height: 12),

            // 2. Multi-Select Sport / Venue Discipline Dropdown
            const Text(
              '1. Sport / Venue Discipline (Select One or Multiple)',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF334155)),
            ),
            const SizedBox(height: 6),
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => _openMultiSportDropdown(orderedSports, goalSports),
              child: InputDecorator(
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  isDense: true,
                  prefixIcon: Icon(Icons.flag_outlined, size: 19),
                  suffixIcon: Icon(Icons.arrow_drop_down),
                ),
                child: Text(
                  selectedSportsSummary,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
              ),
            ),
            if (_selectedSports.length > 1) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: _selectedSports.map((String sp) {
                  return InputChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(_sportLabels[sp] ?? sp, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                    onDeleted: () {
                      setState(() {
                        _selectedSports.remove(sp);
                        _selectedClassBySport.remove(sp);
                      });
                    },
                  );
                }).toList(),
              ),
            ],
            const SizedBox(height: 12),

            // 3. Qualifying Event / Class Selector for each selected sport
            Text(
              _selectedSports.length > 1
                  ? '2. Qualifying Event / Class per Selected Sport'
                  : (hasConformation
                      ? '2. Conformation Class'
                      : '2. Qualifying Event / Class (What the Q Was In)'),
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF334155)),
            ),
            const SizedBox(height: 6),
            ..._selectedSports.map((String sp) {
              final List<String> classOptions = _classesForSport(sp);
              final String currentVal = _selectedClassBySport[sp] ?? _defaultClassForSport(sp, _dog.sex);
              return Padding(
                padding: EdgeInsets.only(bottom: _selectedSports.length > 1 ? 8 : 0),
                child: DropdownButtonFormField<String>(
                  key: ValueKey<String>('cls_${sp}_$currentVal'),
                  initialValue: classOptions.contains(currentVal) ? currentVal : '__custom_class__',
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: _selectedSports.length > 1 ? '${_sportLabels[sp]} Class / Event' : null,
                    border: const OutlineInputBorder(),
                    isDense: true,
                    prefixIcon: const Icon(Icons.emoji_events_outlined, size: 19),
                  ),
                  items: [
                    ...classOptions.map(
                      (String c) => DropdownMenuItem<String>(
                        value: c,
                        child: Text(c, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                      ),
                    ),
                    const DropdownMenuItem<String>(
                      value: '__custom_class__',
                      child: Text(
                        'Other / Custom Event or Class...',
                        style: TextStyle(fontSize: 13, fontStyle: FontStyle.italic),
                      ),
                    ),
                  ],
                  onChanged: (String? val) {
                    if (val != null) {
                      setState(() => _selectedClassBySport[sp] = val);
                    }
                  },
                ),
              );
            }),
            if (_selectedClassBySport.values.contains('__custom_class__')) ...[
              const SizedBox(height: 8),
              TextField(
                controller: _customClassCtrl,
                decoration: const InputDecoration(
                  labelText: 'Enter Custom Event / Class Name',
                  hintText: 'e.g., Team Relay, Wildcard, Veterans, UKC Novice',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ],
            const SizedBox(height: 12),

            // 4. Show / Trial Picker
            const Text(
              '3. Show / Trial & Date',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF334155)),
            ),
            const SizedBox(height: 6),
            if (_knownShowOptions.isNotEmpty) ...[
              DropdownButtonFormField<String>(
                key: ValueKey<String>('show_$_selectedShowPreset'),
                initialValue: _knownShowOptions.any((JsonObj o) => o['key'] == _selectedShowPreset)
                    ? _selectedShowPreset
                    : '__custom__',
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Quick-Pick Scheduled or Recent Trial',
                  border: OutlineInputBorder(),
                  isDense: true,
                  prefixIcon: Icon(Icons.calendar_month_outlined, size: 19),
                ),
                items: [
                  ..._knownShowOptions.map((JsonObj opt) {
                    final String k = opt['key'] as String;
                    final String name = (opt['event_name'] ?? '').toString();
                    final String sub = (opt['subtitle'] ?? '').toString();
                    return DropdownMenuItem<String>(
                      value: k,
                      child: Text(
                        sub.isNotEmpty ? '$name ($sub)' : name,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13),
                      ),
                    );
                  }),
                  const DropdownMenuItem<String>(
                    value: '__custom__',
                    child: Text(
                      '+ Enter a New Show / Trial Name...',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
                onChanged: (String? val) {
                  if (val == null) return;
                  setState(() {
                    _selectedShowPreset = val;
                    if (val == '__custom__') {
                      _eventCtrl.clear();
                    } else {
                      final JsonObj match = _knownShowOptions.firstWhere((JsonObj o) => o['key'] == val);
                      _eventCtrl.text = (match['event_name'] ?? '').toString();
                      final String j = (match['judge_name'] ?? '').toString();
                      if (j.isNotEmpty && _judgeCtrl.text.trim().isEmpty) {
                        _judgeCtrl.text = j;
                      }
                      final String sp = (match['sport'] ?? '').toString();
                      if (sp.isNotEmpty && _sportLabels.containsKey(sp)) {
                        if (!_selectedSports.contains(sp)) {
                          _selectedSports.add(sp);
                        }
                        final String cls = (match['class_name'] ?? '').toString();
                        final List<String> opts = _classesForSport(sp);
                        _selectedClassBySport.putIfAbsent(
                          sp,
                          () => opts.contains(cls) ? cls : _defaultClassForSport(sp, _dog.sex),
                        );
                      }
                    }
                  });
                },
              ),
              const SizedBox(height: 8),
            ],
            if (_knownShowOptions.isEmpty || _selectedShowPreset == '__custom__')
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: TextField(
                  controller: _eventCtrl,
                  decoration: const InputDecoration(
                    labelText: 'New Host Club / Trial Name *',
                    hintText: 'e.g., Heartland Kennel Club',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
                ),
                onPressed: _pickDate,
                icon: const Icon(Icons.event, size: 16),
                label: Text(
                  'Trial Date: ${_formatIsoDate(_eventDate)} (Tap to Change)',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
            ),
            const SizedBox(height: 12),

            // 5. Outcome / Points / Score
            if (hasConformation) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Row(
                  children: [
                    const Text('Dogs Defeated:', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                    IconButton(
                      onPressed: () {
                        K9Haptics.impact(); setState(() => _dogsDefeated = (_dogsDefeated - 1).clamp(0, 200));
                        _recalcConformationPoints();
                      },
                      icon: const Icon(Icons.remove_circle_outline),
                    ),
                    Text('$_dogsDefeated', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
                    IconButton(
                      onPressed: () {
                        K9Haptics.impact(); setState(() => _dogsDefeated++);
                        _recalcConformationPoints();
                      },
                      icon: const Icon(Icons.add_circle_outline),
                    ),
                    const Spacer(),
                    Chip(
                      visualDensity: VisualDensity.compact,
                      backgroundColor: _liveMajor ? Colors.amber.shade200 : Colors.blue.shade100,
                      label: Text(
                        _liveMajor ? '$_livePoints-Pt MAJOR' : '$_livePoints Pt(s)',
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
              if (hasPerformance) const SizedBox(height: 10),
            ],
            if (hasPerformance) ...[
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'q', icon: Icon(Icons.verified, size: 16), label: Text('Q (Qualifying Leg)')),
                    ButtonSegment(value: 'nq', label: Text('NQ')),
                    ButtonSegment(value: 'absent', label: Text('Absent')),
                  ],
                  selected: {_perfOutcome},
                  onSelectionChanged: (Set<String> s) => setState(() => _perfOutcome = s.first),
                ),
              ),
              if (_perfOutcome == 'q') ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _scoreCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(
                          labelText: _primarySelectedSport == 'fast_cat'
                              ? 'Points Earned (optional)'
                              : 'Score / Time (optional)',
                          hintText: _primarySelectedSport == 'rally' ? 'e.g., 98' : 'e.g., 100',
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _placement,
                        decoration: const InputDecoration(
                          labelText: 'Placement',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: const [
                          DropdownMenuItem(value: 'none', child: Text('Q Only')),
                          DropdownMenuItem(value: '1', child: Text('1st Place')),
                          DropdownMenuItem(value: '2', child: Text('2nd Place')),
                          DropdownMenuItem(value: '3', child: Text('3rd Place')),
                          DropdownMenuItem(value: '4', child: Text('4th Place')),
                        ],
                        onChanged: (String? v) {
                          if (v != null) setState(() => _placement = v);
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ],
            const SizedBox(height: 10),

            // 6. Judge & Ringside Notes
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _judgeCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Judge Name',
                      hintText: 'e.g., R. Vance',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _notesCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Notes (optional)',
                      hintText: 'Clean run / ribbon info',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton.icon(
                onPressed: _saving ? null : _submitLog,
                icon: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.check_circle),
                label: Text(
                  _saving
                      ? 'Saving...'
                      : (_selectedSports.length > 1
                          ? 'Save ${_selectedSports.length} Qualifying Results'
                          : (hasConformation ? 'Save Conformation Result' : 'Save Qualifying Leg / Result')),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}