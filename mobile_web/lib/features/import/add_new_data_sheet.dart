import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/api_client.dart';
import '../../core/widgets/k9_tactile_button.dart';
import '../../models/dog_profile.dart';
import 'import_conflict_helper.dart';

class _TitleEntryDraft {
  final String uid;
  String sport = 'conformation';
  final TextEditingController eventNameCtrl;
  final TextEditingController eventDateCtrl;
  final TextEditingController classNameCtrl;
  final TextEditingController judgeNameCtrl;
  final TextEditingController pointsOrLegsCtrl;

  _TitleEntryDraft({
    required this.uid,
    String eventName = '',
    String eventDate = '',
    String className = '',
    String judgeName = '',
    String pointsOrLegs = '',
  })  : eventNameCtrl = TextEditingController(text: eventName),
        eventDateCtrl = TextEditingController(text: eventDate),
        classNameCtrl = TextEditingController(text: className),
        judgeNameCtrl = TextEditingController(text: judgeName),
        pointsOrLegsCtrl = TextEditingController(text: pointsOrLegs);

  bool get hasContent =>
      eventNameCtrl.text.trim().isNotEmpty ||
      classNameCtrl.text.trim().isNotEmpty ||
      pointsOrLegsCtrl.text.trim().isNotEmpty;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'sport': sport,
        'event_name': eventNameCtrl.text.trim(),
        'event_date': eventDateCtrl.text.trim(),
        'class_name': classNameCtrl.text.trim(),
        'judge_name': judgeNameCtrl.text.trim(),
        'points_or_legs': pointsOrLegsCtrl.text.trim(),
      };

  void dispose() {
    eventNameCtrl.dispose();
    eventDateCtrl.dispose();
    classNameCtrl.dispose();
    judgeNameCtrl.dispose();
    pointsOrLegsCtrl.dispose();
  }
}

class _HealthEntryDraft {
  final String uid;
  String category = 'ofa_clearance';
  final TextEditingController titleCtrl;
  final TextEditingController resultCtrl;
  final TextEditingController regNumCtrl;
  final TextEditingController dateCtrl;
  final TextEditingController expiresCtrl;
  final TextEditingController providerCtrl;
  final TextEditingController detailsCtrl;

  _HealthEntryDraft({
    required this.uid,
    String title = '',
    String result = '',
    String regNum = '',
    String date = '',
    String expires = '',
    String provider = '',
    String details = '',
  })  : titleCtrl = TextEditingController(text: title),
        resultCtrl = TextEditingController(text: result),
        regNumCtrl = TextEditingController(text: regNum),
        dateCtrl = TextEditingController(text: date),
        expiresCtrl = TextEditingController(text: expires),
        providerCtrl = TextEditingController(text: provider),
        detailsCtrl = TextEditingController(text: details);

  bool get hasContent =>
      titleCtrl.text.trim().isNotEmpty ||
      resultCtrl.text.trim().isNotEmpty ||
      regNumCtrl.text.trim().isNotEmpty;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'category': category,
        'title': titleCtrl.text.trim(),
        'result_value': resultCtrl.text.trim(),
        'registry_number': regNumCtrl.text.trim(),
        'recorded_date': dateCtrl.text.trim(),
        'expires_date': expiresCtrl.text.trim(),
        'provider_name': providerCtrl.text.trim(),
        'notes': detailsCtrl.text.trim(),
      };

  void dispose() {
    titleCtrl.dispose();
    resultCtrl.dispose();
    regNumCtrl.dispose();
    dateCtrl.dispose();
    expiresCtrl.dispose();
    providerCtrl.dispose();
    detailsCtrl.dispose();
  }
}

class AddNewDataSheet extends StatefulWidget {
  final TitleQuestApi api;
  final List<DogProfile> dogs;
  final String userKey;
  final String currentTier;
  final VoidCallback? onOpenRegistryImport;
  final Future<void> Function(JsonObj payload, String? targetDogId) onSaveData;

  const AddNewDataSheet({
    super.key,
    required this.api,
    required this.dogs,
    required this.userKey,
    required this.currentTier,
    this.onOpenRegistryImport,
    required this.onSaveData,
  });

  @override
  State<AddNewDataSheet> createState() => _AddNewDataSheetState();
}

class _AddNewDataSheetState extends State<AddNewDataSheet> {
  final _imagePicker = ImagePicker();
  int _uidSeq = 0;

  bool _isNewDog = false;
  String? _selectedDogId;

  final Set<String> _selectedCategories = <String>{'identification'};

  static const List<(String, String)> _categoryDefs = [
    ('identification', 'Identification'),
    ('titles', 'Titles & Results'),
    ('health', 'Health, Clearances & Heat'),
    ('pedigree', 'Pedigree & Lineage'),
    ('provenance', 'Provenance & Notes'),
  ];

  static const List<(String, String)> _sportOptions = [
    ('conformation', 'Conformation'),
    ('agility', 'Agility'),
    ('rally', 'Rally'),
    ('obedience', 'Obedience'),
    ('scent_work', 'Scent Work'),
    ('fast_cat', 'Fast CAT'),
    ('therapy', 'Therapy Dog'),
  ];

  static const List<(String, String)> _healthCategories = [
    ('ofa_clearance', 'OFA / CHIC Clearance'),
    ('dna_panel', 'DNA / Genetic Panel'),
    ('vaccine', 'Vaccine / Titer'),
    ('vet_exam', 'Vet / Eye / Cardiac Exam'),
  ];

  // Single-value identity & lineage fields
  final _callNameCtrl = TextEditingController();
  final _regNameCtrl = TextEditingController();
  final _breedCtrl = TextEditingController();
  final _dobCtrl = TextEditingController();
  String _sex = 'F';
  final _sireCtrl = TextEditingController();
  final _damCtrl = TextEditingController();

  // Repeatable (+) multi-value field lists
  final List<TextEditingController> _colorCtrls = [];
  final List<TextEditingController> _registryCtrls = [];
  final List<TextEditingController> _microchipCtrls = [];
  final List<_TitleEntryDraft> _titleEntries = [];
  final List<_HealthEntryDraft> _healthEntries = [];
  final List<TextEditingController> _heatNoteCtrls = [];
  final List<TextEditingController> _breederCtrls = [];
  final List<TextEditingController> _ownerCtrls = [];
  final List<TextEditingController> _noteCtrls = [];

  String _sourceSystem = 'manual';
  String _sourceReference = '';
  String? _attachedFileName;
  bool _parsingDoc = false;
  bool _saving = false;
  String? _error;

  String _nextUid() => 'row_${++_uidSeq}';

  @override
  void initState() {
    super.initState();
    if (widget.dogs.isNotEmpty) {
      _selectedDogId = widget.dogs.first.id;
    }
    _colorCtrls.add(TextEditingController());
    _registryCtrls.add(TextEditingController());
    _microchipCtrls.add(TextEditingController());
    _titleEntries.add(_TitleEntryDraft(uid: _nextUid()));
    _healthEntries.add(_HealthEntryDraft(uid: _nextUid()));
    _heatNoteCtrls.add(TextEditingController());
    _breederCtrls.add(TextEditingController());
    _ownerCtrls.add(TextEditingController());
    _noteCtrls.add(TextEditingController());
  }

  @override
  void dispose() {
    _callNameCtrl.dispose();
    _regNameCtrl.dispose();
    _breedCtrl.dispose();
    _dobCtrl.dispose();
    _sireCtrl.dispose();
    _damCtrl.dispose();
    for (final c in _colorCtrls) {
      c.dispose();
    }
    for (final c in _registryCtrls) {
      c.dispose();
    }
    for (final c in _microchipCtrls) {
      c.dispose();
    }
    for (final t in _titleEntries) {
      t.dispose();
    }
    for (final h in _healthEntries) {
      h.dispose();
    }
    for (final c in _heatNoteCtrls) {
      c.dispose();
    }
    for (final c in _breederCtrls) {
      c.dispose();
    }
    for (final c in _ownerCtrls) {
      c.dispose();
    }
    for (final c in _noteCtrls) {
      c.dispose();
    }
    super.dispose();
  }

  void _fillIfNotEmpty(TextEditingController ctrl, dynamic rawVal) {
    final val = (rawVal ?? '').toString().trim();
    if (val.isNotEmpty) {
      ctrl.text = val;
    }
  }

  void _populateStringList(List<TextEditingController> ctrls, List<String> incoming) {
    final cleaned = incoming.map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    if (cleaned.isEmpty) return;
    int idx = 0;
    for (final val in cleaned) {
      if (ctrls.any((c) => c.text.trim().toLowerCase() == val.toLowerCase())) {
        continue;
      }
      while (idx < ctrls.length && ctrls[idx].text.trim().isNotEmpty) {
        idx++;
      }
      if (idx < ctrls.length) {
        ctrls[idx].text = val;
      } else {
        ctrls.add(TextEditingController(text: val));
      }
      idx++;
    }
  }

  List<String> _collectNonEmpty(List<TextEditingController> ctrls) =>
      ctrls.map((c) => c.text.trim()).where((s) => s.isNotEmpty).toList();

  Future<void> _runDocumentExtraction({
    required String fileName,
    required String mimeType,
    required String base64Data,
  }) async {
    setState(() {
      _parsingDoc = true;
      _error = null;
      _attachedFileName = fileName;
      _sourceSystem = 'ocr_document';
      _sourceReference = fileName;
    });

    try {
      final existingNotes = _collectNonEmpty(_noteCtrls).join('\n');
      final res = await widget.api.postJson(
        '/ocr/scan',
        <String, dynamic>{
          'user_key': widget.userKey,
          'tier': widget.currentTier,
          'raw_text': existingNotes,
          'image_base64': base64Data,
          'mime_type': mimeType,
          'source_system': 'ocr_document',
          'source_reference': fileName,
        },
      );

      final warnMsg = (res['warning'] ?? '').toString().trim();
      final parsed = (res['parsed'] as Map?) ?? res;
      if (!mounted) return;
      if (warnMsg.isNotEmpty) {
        _error = warnMsg;
      }

      setState(() {
        final rawOwners = parsed['owners'];
        final ownersList = rawOwners is List
            ? rawOwners.map((e) => e.toString()).toList()
            : <String>[];

        final hasPedigree = (parsed['sire_name'] ?? '').toString().trim().isNotEmpty ||
            (parsed['dam_name'] ?? '').toString().trim().isNotEmpty ||
            (parsed['breeder_name'] ?? '').toString().trim().isNotEmpty ||
            ownersList.isNotEmpty;
        if (hasPedigree) _selectedCategories.add('pedigree');

        final healthList = parsed['health_records'];
        if (healthList is List && healthList.isNotEmpty) {
          _selectedCategories.add('health');
        }

        final assessment = parsed['assessment'];
        if (assessment is Map &&
            ((assessment['event_name'] ?? '').toString().trim().isNotEmpty ||
                (assessment['class_name'] ?? '').toString().trim().isNotEmpty)) {
          _selectedCategories.add('titles');
        }

        _fillIfNotEmpty(_callNameCtrl, parsed['call_name'] ?? parsed['call_name_hint']);
        _fillIfNotEmpty(_regNameCtrl, parsed['registered_name']);
        if (!_isNewDog && widget.dogs.isNotEmpty) {
          final extCall = (_callNameCtrl.text).trim().toLowerCase();
          final extReg = (_regNameCtrl.text).trim().toLowerCase();
          final extAkc = (parsed['akc_number'] ?? '').toString().trim().toLowerCase();
          for (final d in widget.dogs) {
            final dCall = d.callName.trim().toLowerCase();
            final dReg = d.registeredName.trim().toLowerCase();
            final dAkc = d.akcNumber.trim().toLowerCase();
            if ((extAkc.isNotEmpty && dAkc == extAkc) ||
                (extCall.isNotEmpty && dCall == extCall) ||
                (extReg.isNotEmpty && (dReg == extReg || (dCall.isNotEmpty && extReg.contains(dCall))))) {
              _selectedDogId = d.id;
              break;
            }
          }
        }
        _fillIfNotEmpty(_breedCtrl, parsed['breed']);
        _fillIfNotEmpty(_dobCtrl, parsed['date_of_birth']);
        final s = (parsed['sex'] ?? '').toString().trim().toUpperCase();
        if (s == 'M' || s == 'F') _sex = s;

        final rawColors = (parsed['color'] ?? '').toString().split(',');
        _populateStringList(_colorCtrls, rawColors);

        final regNums = <String>[
          (parsed['akc_number'] ?? '').toString(),
          (parsed['dna_profile_number'] ?? '').toString(),
          (parsed['chic_number'] ?? '').toString(),
        ];
        _populateStringList(_registryCtrls, regNums);

        final chips = (parsed['microchip_number'] ?? '').toString().split(',');
        _populateStringList(_microchipCtrls, chips);

        _fillIfNotEmpty(_sireCtrl, parsed['sire_name']);
        _fillIfNotEmpty(_damCtrl, parsed['dam_name']);
        _populateStringList(
          _breederCtrls,
          (parsed['breeder_name'] ?? '').toString().split(','),
        );
        _populateStringList(_ownerCtrls, ownersList);

        if (assessment is Map) {
          final evName = (assessment['event_name'] ?? '').toString().trim();
          final clsName = (assessment['class_name'] ?? '').toString().trim();
          if (evName.isNotEmpty || clsName.isNotEmpty) {
            final target = _titleEntries.firstWhere(
              (t) => !t.hasContent,
              orElse: () {
                final added = _TitleEntryDraft(uid: _nextUid());
                _titleEntries.add(added);
                return added;
              },
            );
            _fillIfNotEmpty(target.eventNameCtrl, evName);
            _fillIfNotEmpty(target.eventDateCtrl, assessment['event_date']);
            _fillIfNotEmpty(target.classNameCtrl, clsName);
            _fillIfNotEmpty(target.judgeNameCtrl, assessment['evaluator_name']);
            _fillIfNotEmpty(target.pointsOrLegsCtrl, assessment['score']);
          }
        }

        if (healthList is List && healthList.isNotEmpty) {
          for (final rawH in healthList) {
            if (rawH is Map) {
              final hTitle = (rawH['title'] ?? '').toString().trim();
              final hRes = (rawH['result_value'] ?? '').toString().trim();
              final hReg = (rawH['registry_number'] ?? '').toString().trim();
              if (hTitle.isEmpty && hRes.isEmpty && hReg.isEmpty) continue;

              final rawCat = (rawH['category'] ?? 'ofa_clearance').toString().trim();
              final validCat = _healthCategories.any((c) => c.$1 == rawCat)
                  ? rawCat
                  : 'ofa_clearance';

              final targetH = _healthEntries.firstWhere(
                (h) => !h.hasContent,
                orElse: () {
                  final added = _HealthEntryDraft(uid: _nextUid());
                  _healthEntries.add(added);
                  return added;
                },
              );
              targetH.category = validCat;
              _fillIfNotEmpty(targetH.titleCtrl, hTitle);
              _fillIfNotEmpty(targetH.resultCtrl, hRes);
              _fillIfNotEmpty(targetH.regNumCtrl, hReg.isNotEmpty ? hReg : (parsed['chic_number'] ?? parsed['dna_profile_number'] ?? ''));
              _fillIfNotEmpty(targetH.dateCtrl, rawH['recorded_date'] ?? rawH['administered_date']);
              _fillIfNotEmpty(targetH.expiresCtrl, rawH['expires_date'] ?? rawH['next_due_date']);
              _fillIfNotEmpty(targetH.providerCtrl, rawH['provider_name'] ?? parsed['vendor_or_clinic']);
              _fillIfNotEmpty(targetH.detailsCtrl, rawH['notes']);
            }
          }
        }

        final docNote = (parsed['notes'] ?? parsed['extracted_text'] ?? '').toString().trim();
        if (docNote.isNotEmpty) {
          _populateStringList(_noteCtrls, [docNote]);
        }
      });
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Document auto-fill notice: ${e.toString().replaceFirst('Exception: ', '')}');
      }
    } finally {
      if (mounted) {
        setState(() => _parsingDoc = false);
      }
    }
  }

  Future<void> _pickCameraOrGallery(ImageSource source) async {
    try {
      final XFile? picked = await _imagePicker.pickImage(source: source, imageQuality: 85);
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      final lower = picked.name.toLowerCase();
      final mime = lower.endsWith('.png') ? 'image/png' : 'image/jpeg';
      await _runDocumentExtraction(
        fileName: picked.name,
        mimeType: mime,
        base64Data: base64Encode(bytes),
      );
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not load image: $e');
    }
  }

  Future<void> _pickFileDocument() async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png', 'webp', 'txt'],
      );
      if (files.isEmpty) return;
      final file = files.first;
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) return;

      final lower = file.name.toLowerCase();
      String mime = 'application/octet-stream';
      if (lower.endsWith('.pdf')) {
        mime = 'application/pdf';
      } else if (lower.endsWith('.png')) {
        mime = 'image/png';
      } else if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) {
        mime = 'image/jpeg';
      } else if (lower.endsWith('.webp')) {
        mime = 'image/webp';
      } else if (lower.endsWith('.txt')) {
        mime = 'text/plain';
      }

      await _runDocumentExtraction(
        fileName: file.name,
        mimeType: mime,
        base64Data: base64Encode(bytes),
      );
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not pick file: $e');
    }
  }

  bool _matchesExistingDogName(String candidateName) {
    final needle = candidateName.trim().toLowerCase();
    if (needle.isEmpty) return false;
    for (final d in widget.dogs) {
      final call = d.callName.trim().toLowerCase();
      final reg = d.registeredName.trim().toLowerCase();
      if (call == needle || reg == needle) return true;
    }
    return false;
  }

  Future<bool> _confirmCreateNewDogPrompt(String labelName) async {
    final display = labelName.trim().isNotEmpty ? labelName.trim() : 'this dog';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Dog Not Found on Current Roster'),
        content: Text(
          '"$display" was not found among your existing dogs. Would you like to create a new dog profile for this record?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Create New Dog'),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final colors = _collectNonEmpty(_colorCtrls);
      final registries = _collectNonEmpty(_registryCtrls);
      final microchips = _collectNonEmpty(_microchipCtrls);
      final breeders = _collectNonEmpty(_breederCtrls);
      final owners = _collectNonEmpty(_ownerCtrls);
      final heatNotes = _collectNonEmpty(_heatNoteCtrls);
      final notesList = _collectNonEmpty(_noteCtrls);

      final titleMaps = _titleEntries
          .where((t) => t.hasContent)
          .map((t) => t.toJson())
          .toList();

      final healthMaps = _healthEntries
          .where((h) => h.hasContent)
          .map((h) => h.toJson())
          .toList();

      Map<String, dynamic> payload = <String, dynamic>{
        'call_name': _callNameCtrl.text.trim(),
        'registered_name': _regNameCtrl.text.trim(),
        'breed': _breedCtrl.text.trim(),
        'color': colors.join(', '),
        'colors': colors,
        'sex': _sex,
        if (_dobCtrl.text.trim().isNotEmpty) 'date_of_birth': _dobCtrl.text.trim(),
        'akc_number': registries.isNotEmpty ? registries.first : '',
        'extra_registries': registries,
        'microchip_number': microchips.join(', '),
        'microchips': microchips,
        'sire_name': _sireCtrl.text.trim(),
        'dam_name': _damCtrl.text.trim(),
        'breeder_name': breeders.join(', '),
        'breeders': breeders,
        'owners': owners,
        'title_entries': titleMaps,
        'health_entries': healthMaps,
        'heat_notes': heatNotes,
        'progesterone_notes': heatNotes.join(' | '),
        'notes_list': notesList,
        'notes': notesList.join('\n'),
        'source_system': _sourceSystem,
        'source_reference': _sourceReference,
        'imported_at': DateTime.now().toUtc().toIso8601String(),
      };

      bool createNewDog = _isNewDog || widget.dogs.isEmpty;
      String? effectiveDogId = _selectedDogId;

      if (!createNewDog) {
        final matchList = widget.dogs.where((d) => d.id == effectiveDogId).toList();
        if (matchList.isEmpty) {
          final candidate = (payload['call_name'] ?? payload['registered_name'] ?? '').toString().trim();
          if (!_matchesExistingDogName(candidate)) {
            final shouldCreate = await _confirmCreateNewDogPrompt(candidate);
            if (!shouldCreate) return;
            createNewDog = true;
            effectiveDogId = null;
          } else {
            effectiveDogId = widget.dogs.first.id;
          }
        } else {
          final existingDog = matchList.first;
          final incomingCall = (payload['call_name'] ?? '').toString().trim();
          final incomingReg = (payload['registered_name'] ?? '').toString().trim();
          final candidateName = incomingCall.isNotEmpty ? incomingCall : incomingReg;
          final sameDog = candidateName.isEmpty ||
              candidateName.toLowerCase() == existingDog.callName.trim().toLowerCase() ||
              candidateName.toLowerCase() == existingDog.registeredName.trim().toLowerCase() ||
              _matchesExistingDogName(candidateName);

          DogProfile targetDogObj = existingDog;
          if (candidateName.isNotEmpty &&
              candidateName.toLowerCase() != existingDog.callName.trim().toLowerCase() &&
              candidateName.toLowerCase() != existingDog.registeredName.trim().toLowerCase()) {
            for (final d in widget.dogs) {
              final cLow = candidateName.toLowerCase();
              if (d.callName.trim().toLowerCase() == cLow || d.registeredName.trim().toLowerCase() == cLow) {
                targetDogObj = d;
                effectiveDogId = d.id;
                break;
              }
            }
          }

          if (!sameDog) {
            final shouldCreate = await _confirmCreateNewDogPrompt(candidateName);
            if (!shouldCreate) return;
            createNewDog = true;
            effectiveDogId = null;
          } else {
            payload = await applyImportWithConflictCheck(
              context: context,
              dogName: targetDogObj.callName,
              existingDog: targetDogObj.toJson(),
              incomingFields: payload,
              existingSource: 'Current Profile',
              incomingSource: _sourceReference.isNotEmpty ? _sourceReference : 'Add New Data Entry',
            );
            payload['health_entries'] = healthMaps;
            payload['title_entries'] = titleMaps;
          }
        }
      }

      if (createNewDog && (payload['call_name'] ?? '').toString().trim().isEmpty) {
        final reg = (payload['registered_name'] ?? '').toString().trim();
        payload['call_name'] = reg.isNotEmpty ? reg.split(RegExp(r'\s+')).last : 'New Dog';
      }

      await widget.onSaveData(JsonObj.from(payload), createNewDog ? null : effectiveDogId);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Widget _buildRepeatableStringSection({
    required String headerLabel,
    required String fieldLabelPrefix,
    required String hintText,
    required List<TextEditingController> controllers,
    required String addTooltip,
    int maxLines = 1,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              headerLabel,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF334155)),
            ),
            TextButton.icon(
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              ),
              onPressed: () => setState(() => controllers.add(TextEditingController())),
              icon: const Icon(Icons.add_circle_outline, size: 16),
              label: Text(addTooltip, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ...List.generate(controllers.length, (idx) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    controller: controllers[idx],
                    maxLines: maxLines,
                    decoration: InputDecoration(
                      labelText: controllers.length > 1
                          ? '$fieldLabelPrefix #${idx + 1}'
                          : fieldLabelPrefix,
                      hintText: hintText,
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                if (controllers.length > 1) ...[
                  const SizedBox(width: 4),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Remove row',
                    onPressed: () {
                      setState(() {
                        final removed = controllers.removeAt(idx);
                        removed.dispose();
                      });
                    },
                    icon: Icon(Icons.remove_circle_outline, size: 20, color: Colors.red.shade600),
                  ),
                ],
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _buildTitleEntryCard(int idx, _TitleEntryDraft item) {
    return Container(
      key: ValueKey(item.uid),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFCBD5E1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Title / Event #${idx + 1}',
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFF1E3A8A)),
              ),
              if (_titleEntries.length > 1)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Remove Title / Event',
                  onPressed: () {
                    setState(() {
                      final removed = _titleEntries.removeAt(idx);
                      removed.dispose();
                    });
                  },
                  icon: Icon(Icons.delete_outline, size: 18, color: Colors.red.shade700),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: DropdownButtonFormField<String>(
                  key: ValueKey('${item.uid}_sport_${item.sport}'),
                  initialValue: item.sport,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Sport',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: _sportOptions
                      .map((s) => DropdownMenuItem(value: s.$1, child: Text(s.$2, style: const TextStyle(fontSize: 13))))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => item.sport = v);
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: TextField(
                  controller: item.eventDateCtrl,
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
          TextField(
            controller: item.eventNameCtrl,
            decoration: const InputDecoration(
              labelText: 'Trial / Show / Host Club Name',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: item.classNameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Class / Element / Title',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: item.judgeNameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Judge / Evaluator',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: item.pointsOrLegsCtrl,
            decoration: const InputDecoration(
              labelText: 'Points / Legs / Score',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHealthEntryCard(int idx, _HealthEntryDraft item) {
    return Container(
      key: ValueKey(item.uid),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFCBD5E1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Clearance / Exam #${idx + 1}',
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFF065F46)),
              ),
              if (_healthEntries.length > 1)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Remove Clearance / Exam',
                  onPressed: () {
                    setState(() {
                      final removed = _healthEntries.removeAt(idx);
                      removed.dispose();
                    });
                  },
                  icon: Icon(Icons.delete_outline, size: 18, color: Colors.red.shade700),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: DropdownButtonFormField<String>(
                  key: ValueKey('${item.uid}_cat_${item.category}'),
                  initialValue: item.category,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Record Type',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: _healthCategories
                      .map((c) => DropdownMenuItem(value: c.$1, child: Text(c.$2, style: const TextStyle(fontSize: 12.5))))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => item.category = v);
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: TextField(
                  controller: item.dateCtrl,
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
          TextField(
            controller: item.titleCtrl,
            decoration: const InputDecoration(
              labelText: 'Clearance / Test / Vaccine Title (e.g. OFA Hips, CAER Eyes, Rabies)',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: item.resultCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Result / Grade (e.g. Excellent, Normal, Clear)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: item.regNumCtrl,
                  decoration: const InputDecoration(
                    labelText: 'OFA / DNA / Cert #',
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
              Expanded(
                flex: 3,
                child: TextField(
                  controller: item.providerCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Evaluator / Vet / Lab (e.g. OFA, Dr. Keller, Embark)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: TextField(
                  controller: item.expiresCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Expires / Due (Optional)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: item.detailsCtrl,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Extracted Details / Age at Eval / Findings',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          16,
          20,
          MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Add New Data',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const Text(
                'Select New or Current Dog, choose categories, load a document to auto-populate, or tap + on any multi-value section to add multiple entries at once.',
                style: TextStyle(fontSize: 12, color: Colors.blueGrey),
              ),
              const SizedBox(height: 12),

              const Text('1. Target Dog', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
              const SizedBox(height: 6),
              if (widget.dogs.isNotEmpty && !_isNewDog)
                DropdownButtonFormField<String>(
                  key: ValueKey('target_dog_$_selectedDogId'),
                  initialValue: _selectedDogId,
                  decoration: const InputDecoration(
                    labelText: 'Existing Dog',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: widget.dogs
                      .map((d) => DropdownMenuItem<String>(
                            value: d.id,
                            child: Text('${d.callName} (${d.breed})'),
                          ))
                      .toList(),
                  onChanged: (val) => setState(() => _selectedDogId = val),
                ),
              const SizedBox(height: 6),
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => setState(() {
                  _isNewDog = !_isNewDog;
                  if (!_isNewDog && _selectedDogId == null && widget.dogs.isNotEmpty) {
                    _selectedDogId = widget.dogs.first.id;
                  }
                }),
                child: Row(
                  children: [
                    Checkbox(
                      value: _isNewDog,
                      visualDensity: VisualDensity.compact,
                      onChanged: (val) => setState(() {
                        _isNewDog = val ?? false;
                        if (!_isNewDog && _selectedDogId == null && widget.dogs.isNotEmpty) {
                          _selectedDogId = widget.dogs.first.id;
                        }
                      }),
                    ),
                    const Expanded(
                      child: Text(
                        'This is a new dog (check to create a new dog profile)',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              const Text('2. Select Information Categories', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: _categoryDefs.map((cat) {
                  final active = _selectedCategories.contains(cat.$1);
                  return FilterChip(
                    label: Text(cat.$2, style: const TextStyle(fontSize: 12)),
                    selected: active,
                    onSelected: (sel) {
                      setState(() {
                        if (sel) {
                          _selectedCategories.add(cat.$1);
                        } else if (_selectedCategories.length > 1) {
                          _selectedCategories.remove(cat.$1);
                        }
                      });
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),

              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFCBD5E1)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '3. Load Document to Auto-Populate (Optional)',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _parsingDoc ? null : () => _pickCameraOrGallery(ImageSource.camera),
                          icon: const Icon(Icons.camera_alt_outlined, size: 16),
                          label: const Text('Camera', style: TextStyle(fontSize: 12)),
                        ),
                        OutlinedButton.icon(
                          onPressed: _parsingDoc ? null : () => _pickCameraOrGallery(ImageSource.gallery),
                          icon: const Icon(Icons.photo_library_outlined, size: 16),
                          label: const Text('Photo / Scan', style: TextStyle(fontSize: 12)),
                        ),
                        OutlinedButton.icon(
                          onPressed: _parsingDoc ? null : _pickFileDocument,
                          icon: const Icon(Icons.upload_file_outlined, size: 16),
                          label: const Text('PDF / File', style: TextStyle(fontSize: 12)),
                        ),
                        if (widget.onOpenRegistryImport != null)
                          OutlinedButton.icon(
                            onPressed: _parsingDoc
                                ? null
                                : () {
                                    Navigator.pop(context);
                                    widget.onOpenRegistryImport!();
                                  },
                            icon: const Icon(Icons.cloud_download_outlined, size: 16),
                            label: const Text('Registry / Web URL', style: TextStyle(fontSize: 12)),
                          ),
                      ],
                    ),
                    if (_parsingDoc) ...[
                      const SizedBox(height: 8),
                      const LinearProgressIndicator(),
                    ],
                    if (_attachedFileName != null && !_parsingDoc) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Auto-populated from $_attachedFileName — review, edit, or tap + to add more rows below.',
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF059669)),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // === IDENTIFICATION ===
              if (_selectedCategories.contains('identification')) ...[
                const Text('Identification', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
                const SizedBox(height: 8),
                TextField(
                  controller: _callNameCtrl,
                  decoration: const InputDecoration(labelText: 'Call Name', border: OutlineInputBorder(), isDense: true),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _regNameCtrl,
                  decoration: const InputDecoration(labelText: 'Registered Name', border: OutlineInputBorder(), isDense: true),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: _breedCtrl,
                        decoration: const InputDecoration(labelText: 'Breed', border: OutlineInputBorder(), isDense: true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: _dobCtrl,
                        decoration: const InputDecoration(labelText: 'DOB (YYYY-MM-DD)', border: OutlineInputBorder(), isDense: true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 114,
                      child: DropdownButtonFormField<String>(
                        key: ValueKey('add_data_sex_$_sex'),
                        isExpanded: true,
                        initialValue: _sex,
                        decoration: const InputDecoration(labelText: 'Sex', border: OutlineInputBorder(), isDense: true),
                        items: const [
                          DropdownMenuItem(value: 'F', child: Text('Female')),
                          DropdownMenuItem(value: 'M', child: Text('Male')),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _sex = v);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _buildRepeatableStringSection(
                  headerLabel: 'Coat Colors / Markings',
                  fieldLabelPrefix: 'Coat Color / Marking',
                  hintText: 'e.g., Golden, Cream, Black Tri',
                  controllers: _colorCtrls,
                  addTooltip: 'Add Color',
                ),
                _buildRepeatableStringSection(
                  headerLabel: 'Registry & DNA Numbers (AKC, UKC, ASCA, DNA)',
                  fieldLabelPrefix: 'Registry / DNA #',
                  hintText: 'e.g., SR12345601 or UKC P987654',
                  controllers: _registryCtrls,
                  addTooltip: 'Add Registry #',
                ),
                _buildRepeatableStringSection(
                  headerLabel: 'Microchip / Tattoo Numbers',
                  fieldLabelPrefix: 'Microchip / Tattoo #',
                  hintText: 'e.g., 985112009876543',
                  controllers: _microchipCtrls,
                  addTooltip: 'Add Microchip #',
                ),
                const Divider(height: 18),
              ],

              // === TITLES & RESULTS ===
              if (_selectedCategories.contains('titles')) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Titles & Event Results', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
                    FilledButton.tonalIcon(
                      style: FilledButton.styleFrom(visualDensity: VisualDensity.compact),
                      onPressed: () => setState(() => _titleEntries.add(_TitleEntryDraft(uid: _nextUid()))),
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text('Add Title / Event', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ...List.generate(
                  _titleEntries.length,
                  (idx) => _buildTitleEntryCard(idx, _titleEntries[idx]),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => setState(() => _titleEntries.add(_TitleEntryDraft(uid: _nextUid()))),
                    icon: const Icon(Icons.add_circle_outline, size: 17),
                    label: const Text('Add Another Title / Event'),
                  ),
                ),
                const Divider(height: 18),
              ],

              // === HEALTH, CLEARANCES & HEAT ===
              if (_selectedCategories.contains('health')) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(
                      child: Text('Health, Clearances & Exams', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
                    ),
                    FilledButton.tonalIcon(
                      style: FilledButton.styleFrom(visualDensity: VisualDensity.compact),
                      onPressed: () => setState(() => _healthEntries.add(_HealthEntryDraft(uid: _nextUid()))),
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text('Add Clearance / Exam', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ...List.generate(
                  _healthEntries.length,
                  (idx) => _buildHealthEntryCard(idx, _healthEntries[idx]),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => setState(() => _healthEntries.add(_HealthEntryDraft(uid: _nextUid()))),
                    icon: const Icon(Icons.add_circle_outline, size: 17),
                    label: const Text('Add Another Clearance / Test / Exam'),
                  ),
                ),
                const SizedBox(height: 6),
                _buildRepeatableStringSection(
                  headerLabel: 'Heat Cycles, Progesterone & Whelping Readings',
                  fieldLabelPrefix: 'Heat / Progesterone Reading',
                  hintText: 'e.g., 2026-11-14 • Progesterone 5.4 ng/mL (Ovulation)',
                  controllers: _heatNoteCtrls,
                  addTooltip: 'Add Heat / Prog Entry',
                ),
                const Divider(height: 18),
              ],

              // === PEDIGREE & LINEAGE ===
              if (_selectedCategories.contains('pedigree')) ...[
                const Text('Pedigree & Lineage', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
                const SizedBox(height: 8),
                TextField(
                  controller: _sireCtrl,
                  decoration: const InputDecoration(labelText: 'Sire', border: OutlineInputBorder(), isDense: true),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _damCtrl,
                  decoration: const InputDecoration(labelText: 'Dam', border: OutlineInputBorder(), isDense: true),
                ),
                const SizedBox(height: 10),
                _buildRepeatableStringSection(
                  headerLabel: 'Breeders / Co-Breeders',
                  fieldLabelPrefix: 'Breeder',
                  hintText: 'Breeder or Co-Breeder full name',
                  controllers: _breederCtrls,
                  addTooltip: 'Add Co-Breeder',
                ),
                _buildRepeatableStringSection(
                  headerLabel: 'Owners / Co-Owners',
                  fieldLabelPrefix: 'Owner / Co-Owner',
                  hintText: 'Registered owner or co-owner name',
                  controllers: _ownerCtrls,
                  addTooltip: 'Add Co-Owner',
                ),
                const Divider(height: 18),
              ],

              // === PROVENANCE & NOTES ===
              _buildRepeatableStringSection(
                headerLabel: 'Provenance Links & Notes',
                fieldLabelPrefix: 'Note or Source URL',
                hintText: 'OFA URL, K9-Data link, Embark link, or ringside/clinic note',
                controllers: _noteCtrls,
                addTooltip: 'Add Note / Link',
                maxLines: 2,
              ),

              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(_error!, style: TextStyle(color: Colors.red.shade700, fontSize: 12, fontWeight: FontWeight.w600)),
              ],
              const SizedBox(height: 16),

              K9TactileButton(
                label: _saving ? 'Saving All Entries...' : 'Save Data to Profile',
                icon: Icons.save_outlined,
                variant: K9TactileVariant.primary,
                borderColor: const Color(0xFFD97706),
                borderWidth: 1.5,
                expand: true,
                loading: _saving,
                onPressed: _saving ? null : _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}