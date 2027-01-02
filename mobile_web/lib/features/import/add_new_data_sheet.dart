import 'dart:async';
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

class _DogBatchDraft {
  final String uid;
  bool include = true;
  bool isNonDog = false;
  bool isNewDog;
  String? targetDogId;
  String? matchReason;
  final List<String> sourceFiles = [];
  String sourceSystem = 'manual';

  final TextEditingController callNameCtrl = TextEditingController();
  final TextEditingController regNameCtrl = TextEditingController();
  final TextEditingController breedCtrl = TextEditingController();
  final TextEditingController dobCtrl = TextEditingController();
  String sex = 'Female';
  final TextEditingController colorCtrl = TextEditingController();
  final TextEditingController registryCtrl = TextEditingController();
  final TextEditingController microchipCtrl = TextEditingController();
  final TextEditingController sireCtrl = TextEditingController();
  final TextEditingController damCtrl = TextEditingController();
  final TextEditingController breederCtrl = TextEditingController();
  final TextEditingController ownerCtrl = TextEditingController();
  final TextEditingController noteCtrl = TextEditingController();

  final List<_TitleEntryDraft> titles = [];
  final List<_HealthEntryDraft> healthItems = [];
  final Set<String> autoFilledFields = {};

  _DogBatchDraft({
    required this.uid,
    this.isNewDog = true,
    this.targetDogId,
    this.matchReason,
  });

  String get displayTitle {
    final c = callNameCtrl.text.trim();
    if (c.isNotEmpty) return c;
    final r = regNameCtrl.text.trim();
    if (r.isNotEmpty) return r;
    if (sourceFiles.isNotEmpty) return sourceFiles.first;
    return 'New Dog';
  }

  void fillIfEmpty(TextEditingController ctrl, dynamic val, String fieldKey) {
    final s = (val ?? '').toString().trim();
    if (s.isNotEmpty && ctrl.text.trim().isEmpty) {
      ctrl.text = s;
      autoFilledFields.add(fieldKey);
    }
  }

  Map<String, dynamic> toPayload() {
    final colors = colorCtrl.text.trim().isNotEmpty ? [colorCtrl.text.trim()] : <String>[];
    final regs = registryCtrl.text.trim().isNotEmpty ? [registryCtrl.text.trim()] : <String>[];
    final chips = microchipCtrl.text.trim().isNotEmpty ? [microchipCtrl.text.trim()] : <String>[];
    return <String, dynamic>{
      'call_name': callNameCtrl.text.trim(),
      'registered_name': regNameCtrl.text.trim(),
      'breed': breedCtrl.text.trim(),
      'date_of_birth': dobCtrl.text.trim(),
      'sex': sex,
      'color': colorCtrl.text.trim(),
      'coat_colors': colors,
      'akc_number': registryCtrl.text.trim(),
      'registry_numbers': regs,
      'microchip_number': microchipCtrl.text.trim(),
      'microchip_numbers': chips,
      'sire_name': sireCtrl.text.trim(),
      'dam_name': damCtrl.text.trim(),
      'breeder_name': breederCtrl.text.trim(),
      'owner_name': ownerCtrl.text.trim(),
      'title_entries': titles.where((t) => t.hasContent).map((t) => t.toJson()).toList(),
      'health_records': healthItems.where((h) => h.hasContent).map((h) => h.toJson()).toList(),
      'notes': noteCtrl.text.trim(),
      'source_system': sourceSystem,
      'source_reference': sourceFiles.join(', '),
      'imported_at': DateTime.now().toUtc().toIso8601String(),
    };
  }

  void dispose() {
    callNameCtrl.dispose();
    regNameCtrl.dispose();
    breedCtrl.dispose();
    dobCtrl.dispose();
    colorCtrl.dispose();
    registryCtrl.dispose();
    microchipCtrl.dispose();
    sireCtrl.dispose();
    damCtrl.dispose();
    breederCtrl.dispose();
    ownerCtrl.dispose();
    noteCtrl.dispose();
    for (final t in titles) {
      t.dispose();
    }
    for (final h in healthItems) {
      h.dispose();
    }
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

  bool _extracting = false;
  bool _saving = false;
  int _processedCount = 0;
  int _totalFiles = 0;
  String _currentFileName = '';
  String _currentStage = '';
  double _currentFileProgress = 0.0;
  DateTime? _batchStartedAt;
  DateTime? _currentFileStartedAt;
  Timer? _etaTimer;
  int _elapsedSeconds = 0;
  final List<double> _completedFileDurations = [];
  final List<String> _warnings = [];
  final List<PlatformFile> _stagedFiles = [];
  final List<_DogBatchDraft> _drafts = [];

  int _uidSeq = 1;
  String _nextUid(String prefix) => '${prefix}_${_uidSeq++}';

  @override
  void dispose() {
    _etaTimer?.cancel();
    _pageCtrl.dispose();
    for (final d in _drafts) {
      d.dispose();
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

  dynamic _findDogById(String? id) {
    if (id == null || id.isEmpty) return null;
    for (final d in widget.dogs) {
      if (_dogId(d) == id) return d;
    }
    return null;
  }

  void _goToStep(int step) {
    setState(() => _step = step);
    _pageCtrl.animateToPage(
      step,
      duration: const Duration(milliseconds: 240),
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

  (dynamic, String?) _matchRosterDog(JsonObj parsed) {
    final docChip = _normId((parsed['microchip_number'] ?? '').toString());
    final docAkc = _normId((parsed['akc_number'] ?? parsed['registration_number'] ?? '').toString());
    final docReg = _normId((parsed['registered_name'] ?? '').toString());
    final docDob = (parsed['date_of_birth'] ?? parsed['dob'] ?? '').toString().trim();
    final docSex = (parsed['sex'] ?? '').toString().trim().toLowerCase();
    final docSexChar = docSex.isNotEmpty ? docSex[0] : '';

    for (final d in widget.dogs) {
      final dChip = _normId(_dogChip(d));
      if (docChip.length >= 6 && dChip.isNotEmpty && dChip == docChip) {
        return (d, 'Microchip #');
      }
      final dAkc = _normId(_dogAkc(d));
      if (docAkc.length >= 5 && dAkc.isNotEmpty && dAkc == docAkc) {
        return (d, 'AKC / Registry #');
      }
      final dReg = _normId(_dogRegName(d));
      if (docReg.length >= 6 && dReg.isNotEmpty && dReg == docReg) {
        return (d, 'Registered Name');
      }
    }

    if (docDob.length >= 8 && docSexChar.isNotEmpty) {
      for (final d in widget.dogs) {
        final dDob = _dogDob(d);
        final dSex = _dogSex(d).toLowerCase();
        final dSexChar = dSex.isNotEmpty ? dSex[0] : '';
        if (dDob.startsWith(docDob) && dSexChar == docSexChar) {
          return (d, 'DOB & Sex');
        }
      }
    }
    return (null, null);
  }

  _DogBatchDraft? _matchExistingDraft(JsonObj parsed, String? matchedRosterId) {
    final docChip = _normId((parsed['microchip_number'] ?? '').toString());
    final docAkc = _normId((parsed['akc_number'] ?? parsed['registration_number'] ?? '').toString());
    final docReg = _normId((parsed['registered_name'] ?? '').toString());
    final docDob = (parsed['date_of_birth'] ?? parsed['dob'] ?? '').toString().trim();
    final docSex = (parsed['sex'] ?? '').toString().trim().toLowerCase();
    final docSexChar = docSex.isNotEmpty ? docSex[0] : '';

    for (final draft in _drafts) {
      if (matchedRosterId != null && !draft.isNewDog && draft.targetDogId == matchedRosterId) {
        return draft;
      }
      final dChip = _normId(draft.microchipCtrl.text);
      if (docChip.length >= 6 && dChip.isNotEmpty && dChip == docChip) {
        return draft;
      }
      final dAkc = _normId(draft.registryCtrl.text);
      if (docAkc.length >= 5 && dAkc.isNotEmpty && dAkc == docAkc) {
        return draft;
      }
      final dReg = _normId(draft.regNameCtrl.text);
      if (docReg.length >= 6 && dReg.isNotEmpty && dReg == docReg) {
        return draft;
      }
      final dDob = draft.dobCtrl.text.trim();
      final dSexChar = draft.sex.toLowerCase().isNotEmpty ? draft.sex.toLowerCase()[0] : '';
      if (docDob.length >= 8 && docSexChar.isNotEmpty && dDob.startsWith(docDob) && dSexChar == docSexChar) {
        return draft;
      }
    }
    return null;
  }

  void _applyParsedToDraft(_DogBatchDraft draft, JsonObj parsed, String fileName) {
    if (!draft.sourceFiles.contains(fileName)) {
      draft.sourceFiles.add(fileName);
    }
    draft.sourceSystem = 'ocr_batch_import';

    // Protect existing roster dog names as source of truth
    if (draft.isNewDog) {
      draft.fillIfEmpty(draft.callNameCtrl, parsed['call_name'] ?? parsed['call_name_hint'], 'call_name');
      draft.fillIfEmpty(draft.regNameCtrl, parsed['registered_name'], 'registered_name');
    } else {
      final dog = _findDogById(draft.targetDogId);
      if (dog != null) {
        draft.callNameCtrl.text = _dogCallName(dog);
        draft.regNameCtrl.text = _dogRegName(dog);
        draft.fillIfEmpty(draft.breedCtrl, _dogBreed(dog), 'breed');
      }
    }

    draft.fillIfEmpty(draft.breedCtrl, parsed['breed'], 'breed');
    draft.fillIfEmpty(draft.dobCtrl, parsed['date_of_birth'] ?? parsed['dob'], 'dob');

    final sexRaw = (parsed['sex'] ?? '').toString().trim().toLowerCase();
    if (sexRaw.startsWith('m')) {
      draft.sex = 'Male';
      draft.autoFilledFields.add('sex');
    } else if (sexRaw.startsWith('f')) {
      draft.sex = 'Female';
      draft.autoFilledFields.add('sex');
    }

    draft.fillIfEmpty(draft.colorCtrl, parsed['color'] ?? parsed['coat_color'], 'color');
    draft.fillIfEmpty(draft.registryCtrl, parsed['akc_number'] ?? parsed['registration_number'], 'registry');
    draft.fillIfEmpty(draft.microchipCtrl, parsed['microchip_number'], 'microchip');
    draft.fillIfEmpty(draft.sireCtrl, parsed['sire_name'], 'sire');
    draft.fillIfEmpty(draft.damCtrl, parsed['dam_name'], 'dam');
    draft.fillIfEmpty(draft.breederCtrl, parsed['breeder_name'], 'breeder');
    draft.fillIfEmpty(draft.ownerCtrl, parsed['owner_name'], 'owner');

    final rawHealth = (parsed['health_records'] as List<dynamic>?) ?? const [];
    for (final item in rawHealth) {
      if (item is Map) {
        draft.healthItems.add(_HealthEntryDraft(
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

    final rawAssessment = parsed['assessment'];
    if (rawAssessment is Map && rawAssessment.isNotEmpty) {
      final eventName = (rawAssessment['event_name'] ?? '').toString().trim();
      final classOrTitle = (rawAssessment['class_name'] ?? rawAssessment['title_code'] ?? '').toString().trim();
      final score = (rawAssessment['score'] ?? '').toString().trim();
      if (eventName.isNotEmpty || classOrTitle.isNotEmpty || score.isNotEmpty) {
        draft.titles.add(_TitleEntryDraft(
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
      draft.noteCtrl.text = draft.noteCtrl.text.trim().isEmpty
          ? summaryNote
          : '${draft.noteCtrl.text.trim()}\n---\n$summaryNote';
    }
  }

  String _formatEta() {
    final remainingFiles = (_totalFiles - _processedCount).clamp(0, _totalFiles);
    if (remainingFiles == 0) return 'Finishing up...';

    final avgPerFile = _completedFileDurations.isNotEmpty
        ? _completedFileDurations.reduce((a, b) => a + b) / _completedFileDurations.length
        : 5.5;

    final currentElapsed = _currentFileStartedAt != null
        ? DateTime.now().difference(_currentFileStartedAt!).inMilliseconds / 1000.0
        : 0.0;
    final currentRem = (avgPerFile - currentElapsed).clamp(0.5, avgPerFile);
    final totalRemSec = (currentRem + (remainingFiles - 1) * avgPerFile).ceil();

    if (totalRemSec < 60) return '~$totalRemSec sec left';
    final mins = totalRemSec ~/ 60;
    final secs = totalRemSec % 60;
    return '~${mins}m ${secs}s left';
  }

  bool _looksLikeNonDog(JsonObj parsed, String fileName) {
    final docType = (parsed['document_type'] ?? '').toString().toLowerCase();
    if (docType.contains('invoice') ||
        docType.contains('receipt') ||
        docType.contains('shipping') ||
        docType.contains('supply') ||
        docType.contains('non_dog')) {
      return true;
    }
    final hasIdentity =
        (parsed['call_name'] ?? parsed['call_name_hint'] ?? '').toString().trim().isNotEmpty ||
        (parsed['registered_name'] ?? '').toString().trim().isNotEmpty ||
        (parsed['akc_number'] ?? parsed['registration_number'] ?? '').toString().trim().isNotEmpty ||
        (parsed['microchip_number'] ?? '').toString().trim().isNotEmpty;
    final hasHealth = ((parsed['health_records'] as List<dynamic>?) ?? const []).isNotEmpty;
    final hasAssess = parsed['assessment'] is Map && (parsed['assessment'] as Map).isNotEmpty;
    if (!hasIdentity && !hasHealth && !hasAssess) {
      return true;
    }
    return false;
  }

  void _mergeDraftInto(_DogBatchDraft source, _DogBatchDraft target) {
    if (source.uid == target.uid) return;
    setState(() {
      for (final f in source.sourceFiles) {
        if (!target.sourceFiles.contains(f)) target.sourceFiles.add(f);
      }
      target.fillIfEmpty(target.callNameCtrl, source.callNameCtrl.text, 'call_name');
      target.fillIfEmpty(target.regNameCtrl, source.regNameCtrl.text, 'registered_name');
      target.fillIfEmpty(target.breedCtrl, source.breedCtrl.text, 'breed');
      target.fillIfEmpty(target.dobCtrl, source.dobCtrl.text, 'dob');
      target.fillIfEmpty(target.colorCtrl, source.colorCtrl.text, 'color');
      target.fillIfEmpty(target.registryCtrl, source.registryCtrl.text, 'registry');
      target.fillIfEmpty(target.microchipCtrl, source.microchipCtrl.text, 'microchip');
      target.fillIfEmpty(target.sireCtrl, source.sireCtrl.text, 'sire');
      target.fillIfEmpty(target.damCtrl, source.damCtrl.text, 'dam');
      target.fillIfEmpty(target.breederCtrl, source.breederCtrl.text, 'breeder');
      target.fillIfEmpty(target.ownerCtrl, source.ownerCtrl.text, 'owner');

      target.titles.addAll(source.titles);
      source.titles.clear();
      target.healthItems.addAll(source.healthItems);
      source.healthItems.clear();

      final srcNote = source.noteCtrl.text.trim();
      if (srcNote.isNotEmpty) {
        target.noteCtrl.text = target.noteCtrl.text.trim().isEmpty
            ? srcNote
            : '${target.noteCtrl.text.trim()}\n---\n$srcNote';
      }

      target.include = true;
      target.isNonDog = false;
      _drafts.removeWhere((d) => d.uid == source.uid);
    });
    source.dispose();
  }

  Future<void> _addFilesToQueue() async {
    try {
      final pickedFiles = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp', 'pdf', 'txt'],
      );
      if (pickedFiles.isEmpty) return;

      const int maxFilesPerBatch = 15;
      setState(() {
        _warnings.clear();
        for (final f in pickedFiles) {
          if (_stagedFiles.length >= maxFilesPerBatch) {
            _warnings.add('Batch cap reached ($maxFilesPerBatch files max). Upload the rest next!');
            break;
          }
          final alreadyAdded = _stagedFiles.any((x) => x.name == f.name && x.size == f.size);
          if (!alreadyAdded) _stagedFiles.add(f);
        }
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _warnings.add('Could not open files: ${e.toString().replaceFirst('Exception: ', '')}');
        });
      }
    }
  }

  Future<void> _startQueuedScan() async {
    if (_stagedFiles.isEmpty) return;
    final files = List<PlatformFile>.from(_stagedFiles);
    try {
    try {


      for (final d in _drafts) {
        d.dispose();
      }

      _etaTimer?.cancel();
      _completedFileDurations.clear();
      _batchStartedAt = DateTime.now();
      _elapsedSeconds = 0;
      _etaTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted && _extracting) {
          setState(() {
            _elapsedSeconds = DateTime.now().difference(_batchStartedAt!).inSeconds;
            // Smoothly creep current-file bar toward 88% while waiting on AI response
            if (_currentFileProgress >= 0.35 && _currentFileProgress < 0.88) {
              _currentFileProgress = (_currentFileProgress + 0.06).clamp(0.0, 0.88);
            }
          });
        }
      });

      setState(() {
        _drafts.clear();
        _warnings.clear();

        _extracting = true;
        _processedCount = 0;
        _totalFiles = files.length;
        _currentStage = 'Preparing files...';
        _currentFileProgress = 0.05;
      });
      _goToStep(1);

      for (final file in files) {
        if (!mounted) return;
        _currentFileStartedAt = DateTime.now();
        setState(() {
          _currentFileName = file.name;
          _currentStage = 'Reading file bytes...';
          _currentFileProgress = 0.15;
        });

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
        setState(() {
          _currentStage = 'Analyzing with AI...';
          _currentFileProgress = 0.40;
        });
        final b64 = base64Encode(bytes);

        try {
          final res = await widget.api.submitOcrScan(
            userKey: widget.initialDogId ?? 'default-user',
            tier: widget.currentTier,
            rawText: '',
            imageBase64: b64,
            mimeType: mime,
          );
          final parsed = (res['parsed'] as Map<String, dynamic>?) ?? res;
          final warn = (parsed['warning'] ?? '').toString().trim();
          if (warn.isNotEmpty) _warnings.add('${file.name}: $warn');

          final (rosterMatch, reason) = _matchRosterDog(parsed);
          final matchedId = rosterMatch != null ? _dogId(rosterMatch) : null;
          _DogBatchDraft? draft = _matchExistingDraft(parsed, matchedId);

          final nonDog = rosterMatch == null && _looksLikeNonDog(parsed, file.name);
          if (nonDog) {
            draft = _DogBatchDraft(
              uid: _nextUid('dog'),
              isNewDog: true,
              targetDogId: null,
              matchReason: 'Non-Dog Document',
            )
              ..isNonDog = true
              ..include = false;
            _drafts.add(draft);
          } else if (draft == null) {
            draft = _DogBatchDraft(
              uid: _nextUid('dog'),
              isNewDog: rosterMatch == null,
              targetDogId: matchedId,
              matchReason: reason,
            );
            _drafts.add(draft);
          }

          _applyParsedToDraft(draft, parsed, file.name);
        } catch (e) {
          _warnings.add('${file.name}: ${e.toString().replaceFirst('Exception: ', '')}');
        }

        if (_currentFileStartedAt != null) {
          final dur = DateTime.now().difference(_currentFileStartedAt!).inMilliseconds / 1000.0;
          _completedFileDurations.add(dur);
        }
        if (mounted) {
          setState(() {
            _currentStage = 'Done';
            _currentFileProgress = 1.0;
            _processedCount++;
          });
        }
      }

      if (!mounted) return;
      _etaTimer?.cancel();
      setState(() => _extracting = false);

      if (_drafts.isEmpty) {
        final fallback = _DogBatchDraft(
          uid: _nextUid('dog'),
          isNewDog: widget.initialDogId == null,
          targetDogId: widget.initialDogId,
        );
        _drafts.add(fallback);
      }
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

  void _startManualEntry() {
    for (final d in _drafts) {
      d.dispose();
    }
    _drafts.clear();
    final initDog = _findDogById(widget.initialDogId);
    final draft = _DogBatchDraft(
      uid: _nextUid('dog'),
      isNewDog: initDog == null,
      targetDogId: initDog != null ? _dogId(initDog) : null,
    );
    if (initDog != null) {
      draft.callNameCtrl.text = _dogCallName(initDog);
      draft.regNameCtrl.text = _dogRegName(initDog);
      draft.breedCtrl.text = _dogBreed(initDog);
    }
    _drafts.add(draft);
    _goToStep(2);
  }

  Future<void> _saveAll() async {
    final selected = _drafts.where((d) => d.include).toList();
    if (selected.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select at least one dog card to save.')),
      );
      return;
    }

    for (final d in selected) {
      if (d.isNewDog && d.callNameCtrl.text.trim().isEmpty && d.regNameCtrl.text.trim().isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Please enter a Call Name or Registered Name for "${d.displayTitle}".')),
        );
        return;
      }
    }

    setState(() => _saving = true);
    try {
      for (final d in selected) {
        await widget.onImportConfirmed(d.toPayload(), d.isNewDog ? null : d.targetDogId);
      }
      if (mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _labeledField({
    required String label,
    required TextEditingController controller,
    String? hint,
    int maxLines = 1,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF334155))),
        const SizedBox(height: 4),
        TextField(
          controller: controller,
          maxLines: maxLines,
          decoration: InputDecoration(
            hintText: hint,
            isDense: true,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
      ],
    );
  }

  Widget _buildHeader() {
    final title = _step == 0
        ? 'Update My Team'
        : _step == 1
            ? 'Analyzing Files...'
            : 'Review & Save (${_drafts.length} ${_drafts.length == 1 ? 'Dog' : 'Dogs'})';
    final sub = _step == 0
        ? 'Step 1 of 3 — Upload PDFs or photos to auto-sort by dog'
        : _step == 1
            ? 'Step 2 of 3 — AI is reading and grouping your documents'
            : 'Step 3 of 3 — Verify each grouped dog card before saving';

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
                  onPressed: () => _goToStep(0),
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: Color(0xFF0F172A))),
                    Text(sub, style: const TextStyle(fontSize: 12, color: Color(0xFF64748B), fontWeight: FontWeight.w600)),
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

  Widget _buildStepUpload() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      children: [
        _intakeCard(
          icon: Icons.upload_file_rounded,
          title: 'Upload PDF(s) or Gallery Image(s)',
          subtitle: 'Drop files for one or multiple dogs at once — certificates, OFA forms, DNA reports, and scorecards',
          badge: 'Batch AI Sort',
          onTap: _extracting ? null : _addFilesToQueue,
        ),
        if (widget.onOpenRegistryImport != null) ...[
          const SizedBox(height: 10),
          _intakeCard(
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
        _intakeCard(
          icon: Icons.keyboard_rounded,
          title: 'Enter Manually',
          subtitle: 'Add or update a single dog without files',
          onTap: _extracting ? null : _startManualEntry,
        ),
        if (_stagedFiles.isNotEmpty) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFBFDBFE)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'Staged Files (${_stagedFiles.length}/15)',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: Color(0xFF1E3A8A)),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: _extracting ? null : () => setState(() => _stagedFiles.clear()),
                      child: const Text('Clear All', style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
                ..._stagedFiles.map((f) => ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.insert_drive_file_outlined, size: 18, color: Color(0xFF1E3A8A)),
                      title: Text(f.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                      trailing: IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.close, size: 16),
                        onPressed: () => setState(() => _stagedFiles.remove(f)),
                      ),
                    )),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  height: 44,
                  child: FilledButton.icon(
                    onPressed: _extracting ? null : _startQueuedScan,
                    icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                    label: Text(
                      'Analyze ${_stagedFiles.length} ${_stagedFiles.length == 1 ? "File" : "Files"}',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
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
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFBFDBFE), width: 1.5),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2.2, color: Color(0xFF1E3A8A)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Analyzing File ${(_totalFiles <= 0 ? 0 : (_processedCount + 1).clamp(1, _totalFiles))} of $_totalFiles',
                        style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: Color(0xFF1E3A8A)),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFBFDBFE)),
                      ),
                      child: Text(
                        _formatEta(),
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF1E3A8A)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  '${(_totalFiles - _processedCount).clamp(0, _totalFiles)} remaining • Elapsed: ${_elapsedSeconds}s',
                  style: const TextStyle(fontSize: 12, color: Color(0xFF475569), fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    minHeight: 8,
                    value: _totalFiles == 0
                        ? null
                        : ((_processedCount + _currentFileProgress) / _totalFiles).clamp(0.0, 1.0),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Current: $_currentFileName',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          minHeight: 5,
                          value: _currentFileProgress.clamp(0.0, 1.0),
                          color: const Color(0xFF0F766E),
                          backgroundColor: const Color(0xFFCBD5E1),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${(_currentFileProgress * 100).round()}% • $_currentStage',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF0F766E)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _intakeCard({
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

  Widget _buildDogDraftCard(_DogBatchDraft draft) {
    final badgeText = draft.isNonDog
        ? 'Non-Dog / Skip'
        : draft.isNewDog
            ? 'New Dog'
            : 'Update: ${_dogCallName(_findDogById(draft.targetDogId))}${draft.matchReason != null ? ' (${draft.matchReason})' : ''}';
    final badgeColor = draft.isNonDog
        ? const Color(0xFF92400E)
        : (draft.isNewDog ? const Color(0xFF166534) : const Color(0xFF1E3A8A));
    final badgeBg = draft.isNonDog
        ? const Color(0xFFFFFBEB)
        : (draft.isNewDog ? const Color(0xFFDCFCE7) : const Color(0xFFEFF6FF));

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: draft.include ? const Color(0xFFCBD5E1) : const Color(0xFFE2E8F0)),
      ),
      child: ExpansionTile(
        initiallyExpanded: _drafts.length == 1,
        tilePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        leading: Checkbox(
          value: draft.include,
          onChanged: (v) => setState(() => draft.include = v ?? true),
        ),
        title: Text(
          draft.displayTitle,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(color: badgeBg, borderRadius: BorderRadius.circular(8)),
                child: Text(badgeText, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: badgeColor)),
              ),
              if (draft.sourceFiles.isNotEmpty)
                Text(
                  '${draft.sourceFiles.length} file(s)',
                  style: const TextStyle(fontSize: 11, color: Color(0xFF64748B), fontWeight: FontWeight.w600),
                ),
              if (draft.healthItems.isNotEmpty)
                Text(
                  '• ${draft.healthItems.length} health',
                  style: const TextStyle(fontSize: 11, color: Color(0xFF0F766E), fontWeight: FontWeight.w700),
                ),
              if (draft.titles.isNotEmpty)
                Text(
                  '• ${draft.titles.length} event(s)',
                  style: const TextStyle(fontSize: 11, color: Color(0xFF1E3A8A), fontWeight: FontWeight.w700),
                ),
            ],
          ),
        ),
        children: [
          DropdownButtonFormField<String>(
            initialValue: draft.isNewDog ? '__new__' : (draft.targetDogId ?? '__new__'),
            isExpanded: true,
            decoration: InputDecoration(
              labelText: 'Destination',
              isDense: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            ),
            items: [
              const DropdownMenuItem(value: '__new__', child: Text('Create as New Dog')),
              ...widget.dogs.map((d) {
                final id = _dogId(d);
                return DropdownMenuItem(value: id, child: Text('Update existing: ${_dogCallName(d)}'));
              }),
            ],
            onChanged: (val) {
              setState(() {
                if (val == null || val == '__new__') {
                  draft.isNewDog = true;
                  draft.targetDogId = null;
                  draft.matchReason = null;
                } else {
                  draft.isNewDog = false;
                  draft.targetDogId = val;
                  draft.matchReason = 'Manual';
                  final dog = _findDogById(val);
                  if (dog != null) {
                    draft.callNameCtrl.text = _dogCallName(dog);
                    draft.regNameCtrl.text = _dogRegName(dog);
                  }
                }
              });
            },
          ),
          const SizedBox(height: 10),
          _labeledField(label: 'Call Name', controller: draft.callNameCtrl, hint: 'e.g. Juno'),
          const SizedBox(height: 8),
          _labeledField(label: 'Registered Name', controller: draft.regNameCtrl, hint: 'Official registered name'),
          const SizedBox(height: 8),
          _labeledField(label: 'Breed', controller: draft.breedCtrl, hint: 'e.g. Golden Retriever'),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: _labeledField(label: 'DOB (YYYY-MM-DD)', controller: draft.dobCtrl, hint: 'YYYY-MM-DD')),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Sex', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF334155))),
                    const SizedBox(height: 4),
                    DropdownButtonFormField<String>(
                      initialValue: draft.sex,
                      isExpanded: true,
                      decoration: InputDecoration(
                        isDense: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'Female', child: Text('Female')),
                        DropdownMenuItem(value: 'Male', child: Text('Male')),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => draft.sex = v);
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _labeledField(label: 'AKC / Registry #', controller: draft.registryCtrl, hint: 'e.g. SS44549402'),
          const SizedBox(height: 8),
          _labeledField(label: 'Microchip #', controller: draft.microchipCtrl, hint: '15-digit microchip #'),
          const SizedBox(height: 8),
          _labeledField(label: 'Coat Color / Marking', controller: draft.colorCtrl, hint: 'e.g. Golden'),
          if (draft.sourceFiles.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Files: ${draft.sourceFiles.join(', ')}',
              style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
            ),
          ],
          if (_drafts.length > 1) ...[
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: null,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: 'Merge this card into another dog',
                prefixIcon: const Icon(Icons.merge_type_rounded, size: 18),
                isDense: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
              items: _drafts
                  .where((other) => other.uid != draft.uid)
                  .map((other) => DropdownMenuItem(
                        value: other.uid,
                        child: Text('Merge into: ${other.displayTitle}'),
                      ))
                  .toList(),
              onChanged: (targetUid) {
                if (targetUid == null) return;
                final target = _drafts.firstWhere((o) => o.uid == targetUid);
                _mergeDraftInto(draft, target);
              },
            ),
          ],
          const SizedBox(height: 8),
          _labeledField(label: 'Notes / Extracted Summary', controller: draft.noteCtrl, maxLines: 2),
        ],
      ),
    );
  }

  Widget _buildStepAnalyzing() {
    final remaining = (_totalFiles - _processedCount).clamp(0, _totalFiles);
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFBFDBFE), width: 1.5),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF1E3A8A).withValues(alpha: 0.06),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2.8, color: Color(0xFF1E3A8A)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'File ${(_totalFiles <= 0 ? 0 : (_processedCount + 1).clamp(1, _totalFiles))} of $_totalFiles',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFBFDBFE)),
                    ),
                    child: Text(
                      _formatEta(),
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF1E3A8A)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                '$remaining ${remaining == 1 ? "file" : "files"} remaining • Elapsed: ${_elapsedSeconds}s',
                style: const TextStyle(fontSize: 13, color: Color(0xFF475569), fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  minHeight: 10,
                  value: _totalFiles == 0
                      ? null
                      : ((_processedCount + _currentFileProgress) / _totalFiles).clamp(0.0, 1.0),
                ),
              ),
              const SizedBox(height: 18),
              const Divider(height: 1),
              const SizedBox(height: 14),
              Text(
                'Current file: $_currentFileName',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        minHeight: 6,
                        value: _currentFileProgress.clamp(0.0, 1.0),
                        color: const Color(0xFF0F766E),
                        backgroundColor: const Color(0xFFE2E8F0),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '${(_currentFileProgress * 100).round()}% • $_currentStage',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF0F766E)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStepReview() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      children: [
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
        ..._drafts.map(_buildDogDraftCard),
        OutlinedButton.icon(
          onPressed: () {
            setState(() {
              _drafts.add(_DogBatchDraft(uid: _nextUid('dog'), isNewDog: true));
            });
          },
          icon: const Icon(Icons.add_rounded),
          label: const Text('Add Another Dog Card'),
        ),
      ],
    );
  }

  Widget _buildBottomBar() {
    final checkedCount = _drafts.where((d) => d.include).length;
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
            ? OutlinedButton.icon(
                onPressed: _extracting ? null : _startManualEntry,
                icon: const Icon(Icons.keyboard_rounded),
                label: const Text('Skip to Manual Entry', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
              )
            : _step == 1
                ? const Center(child: Text('Please wait while AI finishes sorting your documents...', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF64748B))))
                : FilledButton.icon(
                onPressed: (_saving || checkedCount == 0) ? null : _saveAll,
                icon: const Icon(Icons.check_circle_outline_rounded),
                label: Text(
                  _saving ? 'Saving...' : 'Save $checkedCount ${checkedCount == 1 ? 'Dog' : 'Dogs'} to My Team',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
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
          _buildHeader(),
          Expanded(
            child: PageView(
              controller: _pageCtrl,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                _buildStepUpload(),
                _buildStepAnalyzing(),
                _buildStepReview(),
              ],
            ),
          ),
          _buildBottomBar(),
        ],
      ),
    );
  }
}