import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../core/api_client.dart';
import 'file_bytes_reader.dart';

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
  String category;
  final TextEditingController titleCtrl;
  final TextEditingController resultCtrl;
  final TextEditingController regNumCtrl;
  final TextEditingController dateCtrl;
  final TextEditingController expiresCtrl;
  final TextEditingController providerCtrl;
  final TextEditingController detailsCtrl;

  _HealthEntryDraft({
    required this.uid,
    this.category = 'ofa_clearance',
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
  final List<dynamic> dogs;
  final String currentTier;
  final Future<void> Function(JsonObj payload, String? targetDogId) onImportConfirmed;
  final VoidCallback? onOpenRegistryImport;
  final String? initialDogId;

  const AddNewDataSheet({
    super.key,
    required this.api,
    required this.dogs,
    this.currentTier = 'beta',
    required this.onImportConfirmed,
    this.onOpenRegistryImport,
    this.initialDogId,
  });

  @override
  State<AddNewDataSheet> createState() => _AddNewDataSheetState();
}

class _AddNewDataSheetState extends State<AddNewDataSheet> {
  final PageController _pageCtrl = PageController();
  int _step = 0;

  // Target dog state (auto-suggested from unique identifiers on imported docs)
  bool _isNewDog = true;
  String? _selectedDogId;
  String? _matchBanner;
  bool _suggestedMismatch = false;
  String? _suggestedDogId;

  // Multi-file upload & OCR state
  bool _extracting = false;
  bool _saving = false;
  int _processedCount = 0;
  int _totalFiles = 0;
  String _currentFileName = '';
  final List<String> _uploadedFileNames = [];
  final List<String> _warnings = [];
  final Set<String> _autoFilledFields = {};
  final Set<String> _activeSections = {'identification'};
  String _sourceSystem = 'manual';
  String _sourceReference = '';

  // Form controllers (full-width on mobile so nothing clips)
  final _callNameCtrl = TextEditingController();
  final _regNameCtrl = TextEditingController();
  final _breedCtrl = TextEditingController();
  final _dobCtrl = TextEditingController();
  String _sex = 'Female';

  final _colorCtrl = TextEditingController();
  final _registryCtrl = TextEditingController();
  final _microchipCtrl = TextEditingController();

  final _sireCtrl = TextEditingController();
  final _damCtrl = TextEditingController();
  final _breederCtrl = TextEditingController();
  final _ownerCtrl = TextEditingController();

  final List<_TitleEntryDraft> _titles = [];
  final List<_HealthEntryDraft> _healthItems = [];
  final _noteCtrl = TextEditingController();

  int _uidSeq = 1;
  String _nextUid(String prefix) => '${prefix}_${_uidSeq++}';

  @override
  void initState() {
    super.initState();
    if (widget.initialDogId != null && widget.initialDogId!.isNotEmpty) {
      _isNewDog = false;
      _selectedDogId = widget.initialDogId;
      _applySelectedDogAsNameSourceOfTruth();
    } else if (widget.dogs.isNotEmpty) {
      _isNewDog = false;
      _selectedDogId = _dogId(widget.dogs.first);
      _applySelectedDogAsNameSourceOfTruth();
    } else {
      _isNewDog = true;
    }
    _titles.add(_TitleEntryDraft(uid: _nextUid('t')));
    _healthItems.add(_HealthEntryDraft(uid: _nextUid('h')));
  }

  @override
  void dispose() {
    _pageCtrl.dispose();
    _callNameCtrl.dispose();
    _regNameCtrl.dispose();
    _breedCtrl.dispose();
    _dobCtrl.dispose();
    _colorCtrl.dispose();
    _registryCtrl.dispose();
    _microchipCtrl.dispose();
    _sireCtrl.dispose();
    _damCtrl.dispose();
    _breederCtrl.dispose();
    _ownerCtrl.dispose();
    _noteCtrl.dispose();
    for (final t in _titles) {
      t.dispose();
    }
    for (final h in _healthItems) {
      h.dispose();
    }
    super.dispose();
  }

  String _normId(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  String _dogStr(dynamic d, String key, String Function(dynamic) getter) {
    if (d == null) return '';
    if (d is Map) return (d[key] ?? '').toString().trim();
    try {
      return getter(d).trim();
    } catch (_) {
      return '';
    }
  }

  String _dogId(dynamic d) => _dogStr(d, 'id', (x) => (x.id ?? '').toString());
  String _dogCallName(dynamic d) => _dogStr(d, 'call_name', (x) => (x.callName ?? '').toString());
  String _dogRegName(dynamic d) => _dogStr(d, 'registered_name', (x) => (x.registeredName ?? '').toString());
  String _dogBreed(dynamic d) => _dogStr(d, 'breed', (x) => (x.breed ?? '').toString());
  String _dogAkc(dynamic d) => _dogStr(d, 'akc_number', (x) => (x.akcNumber ?? '').toString());
  String _dogChip(dynamic d) => _dogStr(d, 'microchip_number', (x) => (x.microchipNumber ?? '').toString());
  String _dogDob(dynamic d) => _dogStr(d, 'date_of_birth', (x) => (x.dateOfBirth ?? '').toString());
  String _dogSex(dynamic d) => _dogStr(d, 'sex', (x) => (x.sex ?? '').toString());

  dynamic get _selectedDogObj {
    if (_isNewDog || widget.dogs.isEmpty) return null;
    for (final d in widget.dogs) {
      if (_dogId(d) == _selectedDogId) return d;
    }
    return widget.dogs.first;
  }

  void _applySelectedDogAsNameSourceOfTruth() {
    final dog = _selectedDogObj;
    if (dog == null) return;
    _selectedDogId = _dogId(dog);
    _callNameCtrl.text = _dogCallName(dog);
    _regNameCtrl.text = _dogRegName(dog);
    if (_breedCtrl.text.trim().isEmpty) {
      _breedCtrl.text = _dogBreed(dog);
    }
  }

  void _goToStep(int step) {
    setState(() => _step = step);
    _pageCtrl.animateToPage(
      step,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  String _inferMime(String ext) {
    switch (ext.toLowerCase()) {
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      case 'pdf':
        return 'application/pdf';
      default:
        return 'image/jpeg';
    }
  }

  void _fillIfEmpty(TextEditingController ctrl, dynamic val, String fieldKey, {bool force = false}) {
    final s = (val ?? '').toString().trim();
    if (s.isNotEmpty && (force || ctrl.text.trim().isEmpty)) {
      ctrl.text = s;
      _autoFilledFields.add(fieldKey);
    }
  }

  /// Compares unique identifiers from the parsed document against existing roster dogs.
  void _checkRosterMatch(JsonObj parsed) {
    if (widget.dogs.isEmpty) {
      _isNewDog = true;
      _matchBanner = 'No existing dogs on roster — this will create a new dog profile.';
      return;
    }

    final docChip = _normId((parsed['microchip_number'] ?? '').toString());
    final docAkc = _normId((parsed['akc_number'] ?? parsed['registration_number'] ?? '').toString());
    final docReg = _normId((parsed['registered_name'] ?? '').toString());
    final docDob = (parsed['date_of_birth'] ?? parsed['dob'] ?? '').toString().trim();
    final docSex = (parsed['sex'] ?? '').toString().trim().toLowerCase();
    final docSexChar = docSex.isNotEmpty ? docSex[0] : '';

    dynamic matchedDog;
    String matchReason = '';

    for (final d in widget.dogs) {
      final dChip = _normId(_dogChip(d));
      if (docChip.length >= 6 && dChip.isNotEmpty && dChip == docChip) {
        matchedDog = d;
        matchReason = 'Microchip #';
        break;
      }
      final dAkc = _normId(_dogAkc(d));
      if (docAkc.length >= 5 && dAkc.isNotEmpty && dAkc == docAkc) {
        matchedDog = d;
        matchReason = 'AKC / Registry #';
        break;
      }
      final dReg = _normId(_dogRegName(d));
      if (docReg.length >= 6 && dReg.isNotEmpty && dReg == docReg) {
        matchedDog = d;
        matchReason = 'Registered Name';
        break;
      }
    }

    if (matchedDog == null && docDob.length >= 8 && docSexChar.isNotEmpty) {
      for (final d in widget.dogs) {
        final dDob = _dogDob(d);
        final dSex = _dogSex(d).toLowerCase();
        final dSexChar = dSex.isNotEmpty ? dSex[0] : '';
        if (dDob.startsWith(docDob) && dSexChar == docSexChar) {
          matchedDog = d;
          matchReason = 'DOB & Sex';
          break;
        }
      }
    }

    if (matchedDog != null) {
      final mId = _dogId(matchedDog);
      final mName = _dogCallName(matchedDog).isNotEmpty ? _dogCallName(matchedDog) : _dogRegName(matchedDog);
      if (!_isNewDog && _selectedDogId == mId) {
        _suggestedMismatch = false;
        _suggestedDogId = null;
        _matchBanner = 'Matched $mName by $matchReason.';
      } else {
        _suggestedMismatch = true;
        _suggestedDogId = mId;
        _matchBanner = 'This document matches existing dog "$mName" ($matchReason). Switch target?';
      }
    } else if (!_isNewDog && (docAkc.isNotEmpty || docChip.isNotEmpty || docReg.isNotEmpty)) {
      _suggestedMismatch = false;
      _suggestedDogId = null;
      _matchBanner = 'Identifiers in this document do not match the selected dog — double-check if this is a New Dog.';
    }
  }

  Future<void> _pickMultipleAndScan() async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp', 'pdf', 'txt'],
        allowMultiple: true,
      );
      if (files.isEmpty) return;

      setState(() {
        _extracting = true;
        _processedCount = 0;
        _totalFiles = files.length;
        _warnings.clear();
        _uploadedFileNames.clear();
        _sourceSystem = 'ocr_file_import';
      });

      for (final file in files) {
        if (!mounted) return;
        setState(() => _currentFileName = file.name);
        _uploadedFileNames.add(file.name);

        List<int>? bytes;
        try {
          bytes = await file.readAsBytes();
        } catch (_) {}
        if (bytes == null || bytes.isEmpty) {
          bytes = await readPlatformFileBytes(file);
        }
        if (bytes == null || bytes.isEmpty) {
          _warnings.add('Could not read bytes from "${file.name}".');
          setState(() => _processedCount++);
          continue;
        }

        final ext = (file.extension ?? 'jpg').toLowerCase();
        final mime = _inferMime(ext);
        final b64 = base64Encode(bytes);

        try {
          final res = await widget.api.submitOcrScan(
            userKey: (!_isNewDog && _selectedDogId != null) ? _selectedDogId! : 'default-user',
            tier: widget.currentTier,
            rawText: '',
            imageBase64: b64,
            mimeType: mime,
          );
          final parsed = (res['parsed'] as Map<String, dynamic>?) ?? res;
          _applyParsedDocument(parsed);
        } catch (e) {
          _warnings.add('${file.name}: ${e.toString().replaceFirst('Exception: ', '')}');
        }

        if (mounted) {
          setState(() => _processedCount++);
        }
      }

      _sourceReference = _uploadedFileNames.join(', ');
      if (!mounted) return;
      setState(() => _extracting = false);
      _goToStep(2);
    } catch (e) {
      if (mounted) {
        setState(() {
          _extracting = false;
          _warnings.add('Could not open files: ${e.toString().replaceFirst('Exception: ', '')}');
        });
      }
    }
  }

  void _applyParsedDocument(JsonObj parsed) {
    final warning = (parsed['warning'] ?? '').toString().trim();
    if (warning.isNotEmpty) _warnings.add(warning);

    _checkRosterMatch(parsed);

    // Protect existing dog names as source of truth if user picked an existing dog
    if (_isNewDog) {
      _fillIfEmpty(_callNameCtrl, parsed['call_name'] ?? parsed['call_name_hint'], 'call_name');
      _fillIfEmpty(_regNameCtrl, parsed['registered_name'], 'registered_name');
    } else {
      _applySelectedDogAsNameSourceOfTruth();
    }

    _fillIfEmpty(_breedCtrl, parsed['breed'], 'breed');
    _fillIfEmpty(_dobCtrl, parsed['date_of_birth'] ?? parsed['dob'], 'dob');

    final sexRaw = (parsed['sex'] ?? '').toString().trim().toLowerCase();
    if (sexRaw.startsWith('m')) {
      _sex = 'Male';
      _autoFilledFields.add('sex');
    } else if (sexRaw.startsWith('f')) {
      _sex = 'Female';
      _autoFilledFields.add('sex');
    }

    _fillIfEmpty(_colorCtrl, parsed['color'] ?? parsed['coat_color'], 'color');
    _fillIfEmpty(_registryCtrl, parsed['akc_number'] ?? parsed['registration_number'], 'registry');
    _fillIfEmpty(_microchipCtrl, parsed['microchip_number'], 'microchip');

    final sire = (parsed['sire_name'] ?? '').toString().trim();
    final dam = (parsed['dam_name'] ?? '').toString().trim();
    final breeder = (parsed['breeder_name'] ?? '').toString().trim();
    final owner = (parsed['owner_name'] ?? '').toString().trim();
    if (sire.isNotEmpty || dam.isNotEmpty || breeder.isNotEmpty || owner.isNotEmpty) {
      _activeSections.add('pedigree');
      _fillIfEmpty(_sireCtrl, sire, 'sire');
      _fillIfEmpty(_damCtrl, dam, 'dam');
      _fillIfEmpty(_breederCtrl, breeder, 'breeder');
      _fillIfEmpty(_ownerCtrl, owner, 'owner');
    }

    final rawHealth = (parsed['health_records'] as List<dynamic>?) ?? const [];
    if (rawHealth.isNotEmpty) {
      _activeSections.add('health');
      if (_healthItems.length == 1 && !_healthItems.first.hasContent) {
        _healthItems.clear();
      }
      for (final item in rawHealth) {
        if (item is Map) {
          _healthItems.add(_HealthEntryDraft(
            uid: _nextUid('h'),
            category: (item['category'] ?? 'ofa_clearance').toString(),
            title: (item['title'] ?? '').toString(),
            result: (item['result_value'] ?? '').toString(),
            regNum: (item['registry_number'] ?? '').toString(),
            date: (item['recorded_date'] ?? item['administered_date'] ?? '').toString(),
            expires: (item['expires_date'] ?? item['next_due_date'] ?? '').toString(),
            provider: (item['provider_name'] ?? '').toString(),
            details: (item['notes'] ?? '').toString(),
          ));
        }
      }
    }

    final rawAssessment = parsed['assessment'];
    if (rawAssessment is Map && rawAssessment.isNotEmpty) {
      _activeSections.add('titles');
      final eventName = (rawAssessment['event_name'] ?? '').toString().trim();
      final classOrTitle = (rawAssessment['class_name'] ?? rawAssessment['title_code'] ?? '').toString().trim();
      final score = (rawAssessment['score'] ?? '').toString().trim();
      if (eventName.isNotEmpty || classOrTitle.isNotEmpty || score.isNotEmpty) {
        if (_titles.length == 1 && !_titles.first.hasContent) {
          _titles.clear();
        }
        _titles.add(_TitleEntryDraft(
          uid: _nextUid('t'),
          eventName: eventName,
          eventDate: (rawAssessment['event_date'] ?? '').toString().trim(),
          className: classOrTitle,
          judgeName: (rawAssessment['evaluator_name'] ?? '').toString().trim(),
          pointsOrLegs: score,
        ));
      }
    }

    final summaryNote = (parsed['extracted_text'] ?? '').toString().trim();
    if (summaryNote.isNotEmpty) {
      _activeSections.add('notes');
      _noteCtrl.text = _noteCtrl.text.trim().isEmpty
          ? summaryNote
          : '${_noteCtrl.text.trim()}\n---\n$summaryNote';
    }
  }

  Future<void> _pickDob() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse(_dobCtrl.text.trim()) ?? DateTime(now.year - 2, now.month, now.day),
      firstDate: DateTime(1995),
      lastDate: now,
    );
    if (picked != null && mounted) {
      final m = picked.month.toString().padLeft(2, '0');
      final d = picked.day.toString().padLeft(2, '0');
      setState(() {
        _dobCtrl.text = '${picked.year}-$m-$d';
        _autoFilledFields.add('dob');
      });
    }
  }

  Future<void> _save() async {
    if (_isNewDog && _callNameCtrl.text.trim().isEmpty && _regNameCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter at least a Call Name or Registered Name for your new dog.')),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final targetId = _isNewDog ? null : _selectedDogId;
      final colors = _colorCtrl.text.trim().isNotEmpty ? [_colorCtrl.text.trim()] : <String>[];
      final regs = _registryCtrl.text.trim().isNotEmpty ? [_registryCtrl.text.trim()] : <String>[];
      final chips = _microchipCtrl.text.trim().isNotEmpty ? [_microchipCtrl.text.trim()] : <String>[];

      final payload = <String, dynamic>{
        'call_name': _callNameCtrl.text.trim(),
        'registered_name': _regNameCtrl.text.trim(),
        'breed': _breedCtrl.text.trim(),
        'date_of_birth': _dobCtrl.text.trim(),
        'sex': _sex,
        'color': _colorCtrl.text.trim(),
        'coat_colors': colors,
        'akc_number': _registryCtrl.text.trim(),
        'registry_numbers': regs,
        'microchip_number': _microchipCtrl.text.trim(),
        'microchip_numbers': chips,
        'sire_name': _sireCtrl.text.trim(),
        'dam_name': _damCtrl.text.trim(),
        'breeder_name': _breederCtrl.text.trim(),
        'owner_name': _ownerCtrl.text.trim(),
        'title_entries': _titles.where((t) => t.hasContent).map((t) => t.toJson()).toList(),
        'health_records': _healthItems.where((h) => h.hasContent).map((h) => h.toJson()).toList(),
        'notes': _noteCtrl.text.trim(),
        'source_system': _sourceSystem,
        'source_reference': _sourceReference,
        'imported_at': DateTime.now().toUtc().toIso8601String(),
      };

      await widget.onImportConfirmed(payload, targetId);
      if (mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _aiFilledPill(String fieldKey) {
    if (!_autoFilledFields.contains(fieldKey)) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0xFFDCFCE7),
        borderRadius: BorderRadius.circular(8),
      ),
      child: const Text(
        'AI Filled',
        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF166534)),
      ),
    );
  }

  Widget _labeledField({
    required String label,
    required TextEditingController controller,
    String? hint,
    String? fieldKey,
    int maxLines = 1,
    bool readOnly = false,
    VoidCallback? onTap,
    Widget? suffixIcon,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF334155))),
            if (fieldKey != null) _aiFilledPill(fieldKey),
          ],
        ),
        const SizedBox(height: 5),
        TextField(
          controller: controller,
          maxLines: maxLines,
          readOnly: readOnly,
          onTap: onTap,
          decoration: InputDecoration(
            hintText: hint,
            isDense: true,
            suffixIcon: suffixIcon,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
      ],
    );
  }

  Widget _buildStepperHeader() {
    const titles = [
      'Step 1 of 3 — Which dog is this for?',
      'Step 2 of 3 — Upload files or enter manually',
      'Step 3 of 3 — Review & Confirm',
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (_step > 0)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _goToStep(_step - 1),
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _step == 2 ? 'Review & Confirm' : 'Update My Team',
                      style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
                    ),
                    Text(
                      titles[_step],
                      style: const TextStyle(fontSize: 12, color: Color(0xFF64748B), fontWeight: FontWeight.w600),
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
          Row(
            children: List.generate(3, (i) {
              final active = i <= _step;
              return Expanded(
                child: Container(
                  height: 4,
                  margin: EdgeInsets.only(right: i < 2 ? 6 : 0),
                  decoration: BoxDecoration(
                    color: active ? const Color(0xFF1E3A8A) : const Color(0xFFE2E8F0),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildStep1() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      children: [
        Row(
          children: [
            Expanded(
              child: _targetCard(
                selected: _isNewDog,
                icon: Icons.pets_rounded,
                title: 'Add a New Dog',
                subtitle: 'Create a fresh profile',
                onTap: () {
                  setState(() {
                    _isNewDog = true;
                    _callNameCtrl.clear();
                    _regNameCtrl.clear();
                    _matchBanner = null;
                  });
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _targetCard(
                selected: !_isNewDog,
                icon: Icons.edit_note_rounded,
                title: 'Update Existing',
                subtitle: 'Add to your roster',
                onTap: widget.dogs.isEmpty
                    ? null
                    : () {
                        setState(() {
                          _isNewDog = false;
                          _selectedDogId ??= _dogId(widget.dogs.first);
                          _applySelectedDogAsNameSourceOfTruth();
                        });
                      },
              ),
            ),
          ],
        ),
        if (!_isNewDog && widget.dogs.isNotEmpty) ...[
          const SizedBox(height: 16),
          const Text('Select Dog', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Color(0xFF334155))),
          const SizedBox(height: 8),
          ...widget.dogs.map((d) {
            final id = _dogId(d);
            final name = _dogCallName(d).isNotEmpty ? _dogCallName(d) : 'Dog';
            final breed = _dogBreed(d);
            final selected = id == _selectedDogId;
            return InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () {
                setState(() {
                  _selectedDogId = id;
                  _applySelectedDogAsNameSourceOfTruth();
                });
              },
              child: Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: selected ? const Color(0xFFEFF6FF) : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: selected ? const Color(0xFF1E3A8A) : const Color(0xFFE2E8F0),
                    width: selected ? 1.8 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 16,
                      backgroundColor: const Color(0xFF1E3A8A).withValues(alpha: 0.12),
                      child: Text(
                        name.substring(0, 1).toUpperCase(),
                        style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF1E3A8A)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                          if (breed.isNotEmpty)
                            Text(breed, style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                        ],
                      ),
                    ),
                    Icon(
                      selected ? Icons.check_circle : Icons.circle_outlined,
                      color: selected ? const Color(0xFF1E3A8A) : const Color(0xFF94A3B8),
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: const Row(
            children: [
              Icon(Icons.auto_awesome, size: 18, color: Color(0xFF1E3A8A)),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'No need to pick categories — upload your PDFs or gallery images on Step 2 and the app will automatically classify every field and check for matching dogs.',
                  style: TextStyle(fontSize: 12, color: Color(0xFF475569)),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _targetCard({
    required bool selected,
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback? onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Opacity(
        opacity: onTap == null ? 0.45 : 1,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: selected ? const Color(0xFFEFF6FF) : const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? const Color(0xFF1E3A8A) : const Color(0xFFE2E8F0),
              width: selected ? 2 : 1,
            ),
          ),
          child: Column(
            children: [
              Icon(icon, size: 30, color: selected ? const Color(0xFF1E3A8A) : const Color(0xFF475569)),
              const SizedBox(height: 8),
              Text(title, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
              const SizedBox(height: 2),
              Text(subtitle, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B))),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStep2() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      children: [
        _intakeOptionCard(
          icon: Icons.upload_file_rounded,
          title: 'Upload PDF(s) or Gallery Image(s)',
          subtitle: 'Select one or multiple files at once — AKC certs, OFA clearances, DNA reports, or scorecards',
          badge: 'AI Auto-Sort',
          onTap: _extracting ? null : _pickMultipleAndScan,
        ),
        if (widget.onOpenRegistryImport != null) ...[
          const SizedBox(height: 10),
          _intakeOptionCard(
            icon: Icons.link_rounded,
            title: 'Import from Registry or Web URL',
            subtitle: 'AKC.org, OFA.org, K9-Data, UKC, ASCA, Embark',
            onTap: _extracting
                ? null
                : () {
                    Navigator.pop(context);
                    widget.onOpenRegistryImport!();
                  },
          ),
        ],
        const SizedBox(height: 10),
        _intakeOptionCard(
          icon: Icons.keyboard_rounded,
          title: 'Enter Manually',
          subtitle: 'Go straight to the form fields',
          onTap: _extracting
              ? null
              : () {
                  _activeSections.addAll(['identification', 'pedigree', 'titles', 'health', 'notes']);
                  _goToStep(2);
                },
        ),
        if (_warnings.isNotEmpty && !_extracting) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFFFFBEB),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFFDE68A)),
            ),
            child: Text(
              _warnings.join('\n'),
              style: const TextStyle(fontSize: 12, color: Color(0xFF92400E), fontWeight: FontWeight.w600),
            ),
          ),
        ],
        if (_extracting) ...[
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFBFDBFE)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Reading $_currentFileName (${_processedCount + 1} of $_totalFiles)...',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: Color(0xFF1E3A8A)),
                ),
                const SizedBox(height: 8),
                LinearProgressIndicator(
                  value: _totalFiles == 0 ? null : _processedCount / _totalFiles,
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _intakeOptionCard({
    required IconData icon,
    required String title,
    required String subtitle,
    String? badge,
    required VoidCallback? onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFF1E3A8A).withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: const Color(0xFF1E3A8A), size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
                  const SizedBox(height: 2),
                  Text(subtitle, style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                ],
              ),
            ),
            if (badge != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFDCFCE7),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(badge, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: Color(0xFF166534))),
              )
            else
              const Icon(Icons.chevron_right_rounded, color: Color(0xFF94A3B8)),
          ],
        ),
      ),
    );
  }

  Widget _buildStep3() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      children: [
        if (_matchBanner != null) ...[
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _suggestedMismatch ? const Color(0xFFFFFBEB) : const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: _suggestedMismatch ? const Color(0xFFFDE68A) : const Color(0xFFBFDBFE),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _matchBanner!,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: _suggestedMismatch ? const Color(0xFF92400E) : const Color(0xFF1E3A8A),
                  ),
                ),
                if (_suggestedMismatch && _suggestedDogId != null) ...[
                  const SizedBox(height: 6),
                  TextButton.icon(
                    onPressed: () {
                      setState(() {
                        _isNewDog = false;
                        _selectedDogId = _suggestedDogId;
                        _suggestedMismatch = false;
                        _applySelectedDogAsNameSourceOfTruth();
                        _matchBanner = 'Switched target to ${_dogCallName(_selectedDogObj)}.';
                      });
                    },
                    icon: const Icon(Icons.swap_horiz_rounded, size: 16),
                    label: const Text('Switch to Matched Dog'),
                  ),
                ],
              ],
            ),
          ),
        ],
        if (_warnings.isNotEmpty) ...[
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFFFFBEB),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFFDE68A)),
            ),
            child: Text(
              _warnings.join('\n'),
              style: const TextStyle(fontSize: 12, color: Color(0xFF92400E), fontWeight: FontWeight.w600),
            ),
          ),
        ],

        _sectionCard(
          title: 'Identification',
          initiallyExpanded: _activeSections.contains('identification'),
          children: [
            _labeledField(label: 'Call Name', controller: _callNameCtrl, hint: 'e.g. Juno', fieldKey: 'call_name'),
            const SizedBox(height: 10),
            _labeledField(label: 'Registered Name', controller: _regNameCtrl, hint: 'Official AKC / UKC registered name', fieldKey: 'registered_name'),
            const SizedBox(height: 10),
            _labeledField(label: 'Breed', controller: _breedCtrl, hint: 'e.g. Golden Retriever', fieldKey: 'breed'),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _labeledField(
                    label: 'DOB (YYYY-MM-DD)',
                    controller: _dobCtrl,
                    hint: 'YYYY-MM-DD',
                    fieldKey: 'dob',
                    readOnly: true,
                    onTap: _pickDob,
                    suffixIcon: const Icon(Icons.calendar_today_outlined, size: 16),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Sex', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF334155))),
                      const SizedBox(height: 5),
                      DropdownButtonFormField<String>(
                        initialValue: _sex,
                        isExpanded: true,
                        decoration: InputDecoration(
                          isDense: true,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        items: const [
                          DropdownMenuItem(value: 'Female', child: Text('Female')),
                          DropdownMenuItem(value: 'Male', child: Text('Male')),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _sex = v);
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _labeledField(label: 'Coat Color / Marking', controller: _colorCtrl, hint: 'e.g. Light Golden', fieldKey: 'color'),
            const SizedBox(height: 10),
            _labeledField(label: 'AKC / Registry / DNA #', controller: _registryCtrl, hint: 'e.g. SS44549402', fieldKey: 'registry'),
            const SizedBox(height: 10),
            _labeledField(label: 'Microchip / Tattoo #', controller: _microchipCtrl, hint: '15-digit microchip #', fieldKey: 'microchip'),
          ],
        ),

        _sectionCard(
          title: 'Pedigree & Lineage',
          initiallyExpanded: _activeSections.contains('pedigree'),
          children: [
            _labeledField(label: 'Sire', controller: _sireCtrl, hint: 'Full registered name of sire', fieldKey: 'sire'),
            const SizedBox(height: 10),
            _labeledField(label: 'Dam', controller: _damCtrl, hint: 'Full registered name of dam', fieldKey: 'dam'),
            const SizedBox(height: 10),
            _labeledField(label: 'Breeder(s)', controller: _breederCtrl, hint: 'Breeder name(s)', fieldKey: 'breeder'),
            const SizedBox(height: 10),
            _labeledField(label: 'Owner(s)', controller: _ownerCtrl, hint: 'Owner name(s)', fieldKey: 'owner'),
          ],
        ),

        _sectionCard(
          title: 'Titles & Event Results',
          initiallyExpanded: _activeSections.contains('titles'),
          children: [
            ..._titles.map((t) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Column(
                    children: [
                      _labeledField(label: 'Event / Club Name', controller: t.eventNameCtrl, hint: 'e.g. Virginia Kennel Club'),
                      const SizedBox(height: 8),
                      _labeledField(label: 'Class / Element / Title', controller: t.classNameCtrl, hint: 'e.g. CCA'),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(child: _labeledField(label: 'Date', controller: t.eventDateCtrl, hint: 'YYYY-MM-DD')),
                          const SizedBox(width: 8),
                          Expanded(child: _labeledField(label: 'Points / Score', controller: t.pointsOrLegsCtrl, hint: 'e.g. 2 pts')),
                        ],
                      ),
                    ],
                  ),
                )),
          ],
        ),

        _sectionCard(
          title: 'Health, Clearances & Exams',
          initiallyExpanded: _activeSections.contains('health'),
          children: [
            ..._healthItems.map((h) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Column(
                    children: [
                      _labeledField(label: 'Test / Vaccine Name', controller: h.titleCtrl, hint: 'e.g. OFA Hips'),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(child: _labeledField(label: 'Result', controller: h.resultCtrl, hint: 'Good / Normal')),
                          const SizedBox(width: 8),
                          Expanded(child: _labeledField(label: 'OFA / Cert #', controller: h.regNumCtrl, hint: 'Certificate #')),
                        ],
                      ),
                      const SizedBox(height: 8),
                      _labeledField(label: 'Date / Notes', controller: h.detailsCtrl, hint: 'Evaluator, clinic, or findings'),
                    ],
                  ),
                )),
          ],
        ),

        _sectionCard(
          title: 'Notes & Source Links',
          initiallyExpanded: _activeSections.contains('notes'),
          children: [
            _labeledField(label: 'Extracted Summary / Notes', controller: _noteCtrl, hint: 'Add context or link...', maxLines: 4),
          ],
        ),
      ],
    );
  }

  Widget _sectionCard({
    required String title,
    required bool initiallyExpanded,
    required List<Widget> children,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      child: ExpansionTile(
        initiallyExpanded: initiallyExpanded,
        tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        title: Text(title, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w900, color: Color(0xFF0F172A))),
        children: children,
      ),
    );
  }

  Widget _buildBottomBar() {
    final targetLabel = _isNewDog
        ? (_callNameCtrl.text.trim().isNotEmpty ? 'Add ${_callNameCtrl.text.trim()} to My Team' : 'Add Dog to My Team')
        : 'Save Updates to ${_selectedDogObj != null ? _dogCallName(_selectedDogObj) : 'Dog'}';

    return Container(
      padding: EdgeInsets.fromLTRB(20, 12, 20, MediaQuery.of(context).viewInsets.bottom + 16),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
      ),
      child: SizedBox(
        width: double.infinity,
        height: 48,
        child: _step == 0
            ? FilledButton.icon(
                onPressed: () => _goToStep(1),
                icon: const Icon(Icons.arrow_forward_rounded),
                label: const Text('Continue to Step 2', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
              )
            : _step == 1
                ? OutlinedButton.icon(
                    onPressed: _extracting
                        ? null
                        : () {
                            _activeSections.addAll(['identification', 'pedigree', 'titles', 'health', 'notes']);
                            _goToStep(2);
                          },
                    icon: const Icon(Icons.keyboard_rounded),
                    label: const Text('Skip to Manual Entry', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                  )
                : FilledButton.icon(
                    onPressed: _saving ? null : _save,
                    icon: const Icon(Icons.check_circle_outline_rounded),
                    label: Text(_saving ? 'Saving...' : targetLabel, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                  ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.of(context).size.height * 0.92;
    return Container(
      height: height,
      decoration: const BoxDecoration(
        color: Color(0xFFF4F6FA),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          _buildStepperHeader(),
          Expanded(
            child: PageView(
              controller: _pageCtrl,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                _buildStep1(),
                _buildStep2(),
                _buildStep3(),
              ],
            ),
          ),
          _buildBottomBar(),
        ],
      ),
    );
  }
}