import 'dog_quick_look_card.dart';
import 'dog_quick_look_sheet.dart';
import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../core/api_client.dart';
import '../import/file_bytes_reader.dart';
import '../../core/widgets/k9_empty_state.dart';
import 'health_record_pdf_exporter.dart';

class HealthRecordsTab extends StatefulWidget {
  final TitleQuestApi api;
  final String currentTier;
  final List<dynamic> dogs;
  final VoidCallback onRequestUpgrade;
  final int refreshCounter;
  final String? focusDogId;
  final ValueChanged<dynamic>? onOpenHeatTracker;

  const HealthRecordsTab({
    super.key,
    required this.api,
    required this.currentTier,
    required this.dogs,
    required this.onRequestUpgrade,
    this.refreshCounter = 0,
    this.focusDogId,
    this.onOpenHeatTracker,
  });

  @override
  State<HealthRecordsTab> createState() => _HealthRecordsTabState();
}

class _HealthRecordsTabState extends State<HealthRecordsTab> {
  String _selectedDogId = '';
  String _recordType = 'ofa_clearance';
  String _filterCategory = 'all';

  final _titleCtrl = TextEditingController();
  final _resultCtrl = TextEditingController();
  final _certCtrl = TextEditingController();
  final _adminDateCtrl = TextEditingController();
  final _dueDateCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  bool _formExpanded = false;
  List<JsonObj> _records = [];
  JsonObj? _audit;
  JsonObj? _quickLook;

  static const List<String> _categoryOrder = [
    'ofa_clearance',
    'dna_panel',
    'vaccine',
    'vet_exam',
  ];

  static const Map<String, List<String>> _presetsByCategory = {
    'ofa_clearance': ['OFA Hips', 'OFA Elbows', 'CAER Eye Exam', 'OFA Cardiac', 'OFA Patellas', 'OFA Thyroid', 'CHIC Certification'],
    'vaccine': ['Rabies (3-Year)', 'DHPP / Distemper', 'Bordetella', 'Leptospirosis', 'Canine Influenza', 'Heartworm 4Dx Test'],
    'dna_panel': ['AKC DNA Profile', 'Embark Breed + Health', 'Wisdom Panel', 'MDR1', 'PRA-PRCD', 'DM', 'vWD Type 1'],
    'vet_exam': ['Annual Wellness Exam', 'Pre-Breeding Brucellosis', 'Progesterone Baseline', 'PennHIP Eval', 'County Dog License'],
  };

  bool get _hasAccess {
    final t = widget.currentTier.toLowerCase().trim();
    return t == 'beta' || t == 'silver' || t == 'gold' || t == 'lifetime_gold';
  }

  String _dogField(dynamic d, String mapKey, String Function(dynamic) getter, [String fallback = '']) {
    if (d == null) return fallback;
    if (d is Map) {
      final v = (d[mapKey] ?? '').toString().trim();
      return v.isNotEmpty ? v : fallback;
    }
    try {
      final v = getter(d).trim();
      return v.isNotEmpty ? v : fallback;
    } catch (_) {
      return fallback;
    }
  }

  String _dogIdOf(dynamic d) => _dogField(d, 'id', (x) => (x.id ?? '').toString());
  String _dogNameOf(dynamic d) => _dogField(d, 'call_name', (x) => (x.callName ?? '').toString(), 'Dog');
  String _dogRegNameOf(dynamic d) => _dogField(d, 'registered_name', (x) => (x.registeredName ?? '').toString());
  String _dogBreedOf(dynamic d) => _dogField(d, 'breed', (x) => (x.breed ?? '').toString());
  String _dogAkcOf(dynamic d) => _dogField(d, 'akc_number', (x) => (x.akcNumber ?? '').toString());
  String _dogChipOf(dynamic d) => _dogField(d, 'microchip_number', (x) => (x.microchipNumber ?? '').toString());
  String _dogDobOf(dynamic d) => _dogField(d, 'date_of_birth', (x) => (x.dateOfBirth ?? '').toString());

  dynamic get _selectedDog {
    if (widget.dogs.isEmpty) return null;
    for (final d in widget.dogs) {
      if (_dogIdOf(d) == _selectedDogId) return d;
    }
    return widget.dogs.first;
  }

  @override
  void initState() {
    super.initState();
    if (widget.focusDogId != null && widget.focusDogId!.isNotEmpty) {
      _selectedDogId = widget.focusDogId!;
    } else if (widget.dogs.isNotEmpty) {
      _selectedDogId = _dogIdOf(widget.dogs.first);
    }
    _loadRecords();
  }

  @override
  void didUpdateWidget(covariant HealthRecordsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    bool shouldReload = false;

    if (widget.focusDogId != null &&
        widget.focusDogId!.isNotEmpty &&
        widget.focusDogId != oldWidget.focusDogId) {
      _selectedDogId = widget.focusDogId!;
      shouldReload = true;
    } else if (_selectedDogId.isEmpty && widget.dogs.isNotEmpty) {
      _selectedDogId = _dogIdOf(widget.dogs.first);
      shouldReload = true;
    }

    if (widget.refreshCounter != oldWidget.refreshCounter) {
      if (widget.focusDogId != null && widget.focusDogId!.isNotEmpty) {
        _selectedDogId = widget.focusDogId!;
      }
      shouldReload = true;
    }

    if (shouldReload) {
      _loadRecords();
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _resultCtrl.dispose();
    _certCtrl.dispose();
    _adminDateCtrl.dispose();
    _dueDateCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  String _normalizeCategory(String raw) {
    final t = raw.trim().toLowerCase();
    if (t.contains('ofa') || t.contains('chic')) return 'ofa_clearance';
    if (t.contains('dna') || t.contains('genetic')) return 'dna_panel';
    if (t.contains('vac') || t.contains('titer') || t.contains('rabies')) return 'vaccine';
    return 'vet_exam';
  }

  Future<void> _loadRecords() async {
    if (!_hasAccess || _selectedDogId.isEmpty) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    setState(() {
      _loading = true;
      _quickLook = null;
    });
    try {
      final dog = _selectedDog;
      final listFuture = widget.api.fetchHealthRecords(dogId: _selectedDogId);
      final auditFuture = widget.api
          .fetchHealthAudit(
            dogId: _selectedDogId,
            breed: _dogBreedOf(dog),
            akcNumber: _dogAkcOf(dog),
            microchipNumber: _dogChipOf(dog),
          )
          .then<JsonObj?>((v) => v)
          .catchError((_) => null);
      final quickLookFuture = widget.api
          .fetchDogQuickLook(_selectedDogId)
          .then<JsonObj?>((v) => v)
          .catchError((_) => null);

      final list = await listFuture;
      final auditRes = await auditFuture;
      final quickLookRes = await quickLookFuture;

      final deduped = <JsonObj>[];
      final seen = <String>{};
      for (final item in list) {
        final normType = _normalizeCategory((item['record_type'] ?? '').toString());
        final key = '$normType|${(item['title'] ?? '').toString().trim().toLowerCase()}|${(item['cert_number'] ?? '').toString().trim().toLowerCase()}|${(item['result_or_status'] ?? '').toString().trim().toLowerCase()}';
        if (seen.add(key)) {
          deduped.add(JsonObj.from(item)..['record_type'] = normType);
        }
      }
      if (mounted) {
        setState(() {
          _records = deduped;
          _audit = auditRes;
          _quickLook = quickLookRes;
          if (deduped.isNotEmpty) _formExpanded = false;
        });
      }
    } catch (e) {
      debugPrint('[HealthRecordsTab] fetchHealthRecords error: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pickDateInto(TextEditingController ctrl, {int defaultOffsetDays = 0}) async {
    final now = DateTime.now();
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: now.add(Duration(days: defaultOffsetDays)),
      firstDate: DateTime(2005),
      lastDate: now.add(const Duration(days: 3650)),
    );
    if (picked != null && mounted) {
      final m = picked.month.toString().padLeft(2, '0');
      final d = picked.day.toString().padLeft(2, '0');
      setState(() => ctrl.text = '${picked.year}-$m-$d');
    }
  }

  Future<void> _addRecord() async {
    if (_titleCtrl.text.trim().isEmpty || _selectedDogId.isEmpty) return;
    setState(() => _saving = true);
    try {
      await widget.api.createHealthRecord({
        'dog_id': _selectedDogId,
        'record_type': _recordType,
        'title': _titleCtrl.text.trim(),
        'result_or_status': _resultCtrl.text.trim(),
        'cert_number': _certCtrl.text.trim(),
        'administered_date': _adminDateCtrl.text.trim(),
        'next_due_date': _dueDateCtrl.text.trim(),
        'notes': _notesCtrl.text.trim(),
        'source_system': 'manual',
      });

      _titleCtrl.clear();
      _resultCtrl.clear();
      _certCtrl.clear();
      _adminDateCtrl.clear();
      _dueDateCtrl.clear();
      _notesCtrl.clear();
      await _loadRecords();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _openAddRecordDialog({
    String? presetType,
    String? presetTitle,
  }) async {
    final dog = _selectedDog;
    if (dog == null || _selectedDogId.isEmpty) return;

    if (presetType != null) _recordType = presetType;
    if (presetTitle != null) {
      _titleCtrl.text = presetTitle;
    }

    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (dialogCtx) {
        bool localSaving = false;
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            final presets = _presetsByCategory[_recordType] ?? const <String>[];
            final isOfa = _recordType == 'ofa_clearance';
            final isDna = _recordType == 'dna_panel';
            final isVaccine = _recordType == 'vaccine';
            final isVetExam = _recordType == 'vet_exam';

            final nameLabel = isVaccine
                ? 'Vaccine / Titer Name *'
                : isOfa
                    ? 'Clearance / Exam Name *'
                    : isDna
                        ? 'DNA Test / Panel Name *'
                        : 'Exam / License Name *';

            final dateLabel = isVaccine
                ? 'Date Given'
                : isDna
                    ? 'Report Date'
                    : 'Exam Date';

            final dueLabel = isVaccine
                ? 'Next Due Date'
                : isVetExam
                    ? 'Next Due / Renewal'
                    : 'Expires (Optional)';

            final categories = const [
              (key: 'ofa_clearance', label: 'OFA / CHIC', icon: Icons.verified_user_outlined),
              (key: 'dna_panel', label: 'DNA', icon: Icons.biotech_outlined),
              (key: 'vaccine', label: 'Vaccine', icon: Icons.vaccines_outlined),
              (key: 'vet_exam', label: 'Vet Exam', icon: Icons.medical_information_outlined),
            ];

            return Dialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(22),
              ),
              insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Header row with clear close button
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: const Color(0xFF1E3A8A).withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(
                              Icons.add_circle_outline,
                              color: Color(0xFF1E3A8A),
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Add Health Record',
                                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                                ),
                                Text(
                                  _dogNameOf(dog),
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Close',
                            icon: const Icon(Icons.close),
                            onPressed: () => Navigator.of(dialogCtx).pop(),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),

                      // Tappable category pills
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: categories.map((cat) {
                          final selected = _recordType == cat.key;
                          return ChoiceChip(
                            avatar: Icon(
                              cat.icon,
                              size: 16,
                              color: selected ? const Color(0xFF1E3A8A) : const Color(0xFF64748B),
                            ),
                            label: Text(
                              cat.label,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                              ),
                            ),
                            selected: selected,
                            onSelected: (_) {
                              setDialogState(() {
                                _recordType = cat.key;
                              });
                              setState(() {
                                _recordType = cat.key;
                              });
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 12),

                      // Quick preset chips
                      if (presets.isNotEmpty) ...[
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: presets
                              .map((p) => ActionChip(
                                    visualDensity: VisualDensity.compact,
                                    label: Text(
                                      p,
                                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                                    ),
                                    onPressed: () {
                                      setDialogState(() => _titleCtrl.text = p);
                                    },
                                  ))
                              .toList(),
                        ),
                        const SizedBox(height: 12),
                      ],

                      // Primary name field
                      TextField(
                        controller: _titleCtrl,
                        decoration: InputDecoration(
                          labelText: nameLabel,
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 10),

                      // Category-specific Result & Cert # fields (hidden for Vaccines)
                      if (isOfa || isDna) ...[
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _resultCtrl,
                                decoration: InputDecoration(
                                  labelText: isDna ? 'Result (Clear / Carrier)' : 'Grade / Result',
                                  hintText: isDna ? 'e.g. Clear' : 'e.g. Good / Normal',
                                  isDense: true,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: _certCtrl,
                                decoration: InputDecoration(
                                  labelText: isDna ? 'Lab / Cert #' : 'OFA / Cert #',
                                  isDense: true,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                      ],

                      // Dates row (hide Next Due for DNA panels)
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _adminDateCtrl,
                              readOnly: true,
                              onTap: () async {
                                await _pickDateInto(_adminDateCtrl);
                                setDialogState(() {});
                              },
                              decoration: InputDecoration(
                                labelText: dateLabel,
                                hintText: 'YYYY-MM-DD',
                                suffixIcon: const Icon(Icons.calendar_today, size: 16),
                                isDense: true,
                              ),
                            ),
                          ),
                          if (!isDna) ...[
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: _dueDateCtrl,
                                readOnly: true,
                                onTap: () async {
                                  await _pickDateInto(_dueDateCtrl, defaultOffsetDays: 365);
                                  setDialogState(() {});
                                },
                                decoration: InputDecoration(
                                  labelText: dueLabel,
                                  hintText: 'YYYY-MM-DD',
                                  suffixIcon: const Icon(Icons.event, size: 16),
                                  isDense: true,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 10),

                      // Vet / Clinic / Notes
                      TextField(
                        controller: _notesCtrl,
                        maxLines: 2,
                        decoration: InputDecoration(
                          labelText: isVaccine || isVetExam
                              ? 'Vet / Clinic & Notes (optional)'
                              : 'Evaluator / Clinic & Notes (optional)',
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 18),

                      // Clean bottom action bar
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          TextButton(
                            onPressed: localSaving ? null : () => Navigator.of(dialogCtx).pop(),
                            child: const Text('Cancel'),
                          ),
                          const SizedBox(width: 8),
                          FilledButton.icon(
                            onPressed: localSaving
                                ? null
                                : () async {
                                    if (_titleCtrl.text.trim().isEmpty) return;
                                    setDialogState(() => localSaving = true);
                                    await _addRecord();
                                    if (dialogCtx.mounted) {
                                      Navigator.of(dialogCtx).pop();
                                    }
                                  },
                            icon: localSaving
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                  )
                                : const Icon(Icons.save_outlined, size: 18),
                            label: Text(localSaving ? 'Saving...' : 'Save Record'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  String _inferMimeFromExtension(String ext) {
    switch (ext.toLowerCase()) {
      case 'pdf':
        return 'application/pdf';
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      default:
        return 'image/jpeg';
    }
  }

  Future<void> _openHealthAgentScanSheet() async {
    final dog = _selectedDog;
    if (dog == null) return;

    final rawTextCtrl = TextEditingController();
    String? pickedFileName;
    String? pickedBase64;
    String pickedMime = '';
    bool extracting = false;
    bool savingBatch = false;
    String? errMsg;
    JsonObj? extractedResult;
    List<bool> selectedMask = [];

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final recs = (extractedResult?['records'] as List<dynamic>? ?? [])
                .map((e) => (e as Map).cast<String, dynamic>())
                .toList();
            final warnings = (extractedResult?['identity_warnings'] as List<dynamic>? ?? [])
                .map((e) => e.toString())
                .toList();
            final clinic = (extractedResult?['vendor_or_clinic'] ?? '').toString().trim();
            final detectedDog = (extractedResult?['detected_dog_name'] ?? '').toString().trim();

            return Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                18,
                20,
                MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1E3A8A).withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.auto_awesome, color: Color(0xFF1E3A8A), size: 20),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Health Records Agent • ${_dogNameOf(dog)}',
                                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
                              ),
                              const Text(
                                'Upload an OFA certificate, multi-item vet invoice, or DNA report',
                                style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(ctx),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    OutlinedButton.icon(
                      onPressed: (extracting || savingBatch)
                          ? null
                          : () async {
                              final files = await FilePicker.pickFiles(
                                type: FileType.custom,
                                allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp', 'pdf'],
                              );
                              if (files.isNotEmpty) {
                                final f = files.first;
                                final bytes = await readPlatformFileBytes(f);
                                if (bytes != null && bytes.isNotEmpty) {
                                  final ext = f.name.contains('.')
                                      ? f.name.split('.').last.toLowerCase()
                                      : 'jpg';
                                  setSheetState(() {
                                    pickedFileName = f.name;
                                    pickedBase64 = base64Encode(bytes);
                                    pickedMime = _inferMimeFromExtension(ext);
                                    errMsg = null;
                                  });
                                } else {
                                  setSheetState(() {
                                    errMsg = 'Could not read bytes from "${f.name}".';
                                  });
                                }
                              }
                            },
                      icon: Icon(
                        pickedFileName != null ? Icons.check_circle : Icons.upload_file,
                        color: pickedFileName != null ? const Color(0xFF059669) : const Color(0xFF1E3A8A),
                      ),
                      label: Text(
                        pickedFileName != null ? 'Selected: $pickedFileName' : 'Choose Certificate / Vet Invoice (PDF or Photo)',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: rawTextCtrl,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Or paste K9-Data / OFA URL or copied test results',
                        hintText: 'e.g. GR-113404F26F-VPI, Rabies 3-Yr 2026-05-10...',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    if (errMsg != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF2F2),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFFECACA)),
                        ),
                        child: Text(
                          errMsg!,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFFB91C1C)),
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: (extracting || savingBatch)
                          ? null
                          : () async {
                              if ((pickedBase64 == null || pickedBase64!.isEmpty) &&
                                  rawTextCtrl.text.trim().isEmpty) {
                                setSheetState(() => errMsg = 'Select a photo/PDF or paste medical text first.');
                                return;
                              }
                              setSheetState(() {
                                extracting = true;
                                errMsg = null;
                              });
                              try {
                                final res = await widget.api.extractHealthWithAgent(
                                  dogId: _selectedDogId,
                                  callName: _dogNameOf(dog),
                                  breed: _dogBreedOf(dog),
                                  registeredName: _dogRegNameOf(dog),
                                  akcNumber: _dogAkcOf(dog),
                                  microchipNumber: _dogChipOf(dog),
                                  rawText: rawTextCtrl.text.trim(),
                                  imageBase64: pickedBase64 ?? '',
                                  mimeType: pickedMime,
                                  sourceSystem: 'health_agent_ocr',
                                  sourceReference: pickedFileName ?? 'Pasted Medical Text',
                                );
                                final items = (res['records'] as List<dynamic>? ?? []);
                                setSheetState(() {
                                  extractedResult = res;
                                  selectedMask = List<bool>.filled(items.length, true);
                                  extracting = false;
                                });
                              } catch (e) {
                                setSheetState(() {
                                  extracting = false;
                                  errMsg = 'Extraction failed: $e';
                                });
                              }
                            },
                      icon: extracting
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.biotech, size: 18),
                      label: Text(extracting ? 'Analyzing Medical Document...' : 'Analyze with Health Agent'),
                    ),
                    if (extractedResult != null) ...[
                      const Divider(height: 24),
                      if (warnings.isNotEmpty)
                        Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFFBEB),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFF59E0B), width: 1.2),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Row(
                                children: [
                                  Icon(Icons.warning_amber_rounded, size: 18, color: Color(0xFFB45309)),
                                  SizedBox(width: 6),
                                  Text(
                                    'Dog Identity Check Warning',
                                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: Color(0xFF92400E)),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              ...warnings.map(
                                (w) => Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Text(
                                    '• $w',
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF92400E)),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (detectedDog.isNotEmpty || clinic.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            [
                              if (detectedDog.isNotEmpty) 'Document Dog: $detectedDog',
                              if (clinic.isNotEmpty) 'Source: $clinic',
                            ].join('  •  '),
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF334155)),
                          ),
                        ),
                      if (recs.isEmpty)
                        Container(
                          margin: const EdgeInsets.symmetric(vertical: 8),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFCBD5E1)),
                          ),
                          child: Text(
                            (extractedResult?['extraction_notice'] ?? '').toString().trim().isNotEmpty
                                ? (extractedResult!['extraction_notice']).toString().trim()
                                : 'No individual medical or OFA items were detected on this document.',
                            style: const TextStyle(fontSize: 12.5, height: 1.4, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                          ),
                        )
                      else ...[
                        Text(
                          'Extracted ${recs.length} ${recs.length == 1 ? "Record" : "Records"} — Review & Save:',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 8),
                        ...List.generate(recs.length, (i) {
                          final r = recs[i];
                          final t = (r['title'] ?? 'Health Record').toString();
                          final resVal = (r['result_or_status'] ?? '').toString();
                          final cert = (r['cert_number'] ?? '').toString();
                          final adm = (r['administered_date'] ?? '').toString();
                          final due = (r['next_due_date'] ?? '').toString();
                          final subParts = <String>[
                            if (resVal.isNotEmpty) resVal,
                            if (cert.isNotEmpty) 'Cert #$cert',
                            if (adm.isNotEmpty) 'Date: $adm',
                            if (due.isNotEmpty) 'Due: $due',
                          ];
                          return CheckboxListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            value: selectedMask[i],
                            onChanged: (v) => setSheetState(() => selectedMask[i] = v ?? false),
                            title: Text(t, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                            subtitle: subParts.isEmpty
                                ? null
                                : Text(subParts.join(' • '), style: const TextStyle(fontSize: 11.5)),
                          );
                        }),
                        const SizedBox(height: 10),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF065F46)),
                          onPressed: savingBatch
                              ? null
                              : () async {
                                  final chosen = <JsonObj>[];
                                  for (int i = 0; i < recs.length; i++) {
                                    if (selectedMask[i]) chosen.add(recs[i]);
                                  }
                                  if (chosen.isEmpty) return;
                                  setSheetState(() => savingBatch = true);
                                  try {
                                    for (final item in chosen) {
                                      await widget.api.createHealthRecord({
                                        'dog_id': _selectedDogId,
                                        'record_type': (item['record_type'] ?? 'ofa_clearance').toString(),
                                        'title': (item['title'] ?? 'Health Record').toString(),
                                        'result_or_status': (item['result_or_status'] ?? '').toString(),
                                        'cert_number': (item['cert_number'] ?? '').toString(),
                                        'administered_date': (item['administered_date'] ?? '').toString(),
                                        'next_due_date': (item['next_due_date'] ?? '').toString(),
                                        'notes': (item['notes'] ?? '').toString(),
                                        'source_system': 'health_agent_ocr',
                                        'source_reference': pickedFileName ?? (clinic.isNotEmpty ? clinic : 'Health Agent'),
                                        'imported_at': DateTime.now().toUtc().toIso8601String(),
                                      });
                                    }
                                    if (ctx.mounted) Navigator.pop(ctx);
                                    await _loadRecords();
                                    if (mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            'Saved ${chosen.length} health ${chosen.length == 1 ? "record" : "records"} to ${_dogNameOf(dog)}!',
                                          ),
                                        ),
                                      );
                                    }
                                  } catch (e) {
                                    setSheetState(() {
                                      savingBatch = false;
                                      errMsg = 'Failed saving records: $e';
                                    });
                                  }
                                },
                          icon: savingBatch
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                )
                              : const Icon(Icons.save_alt, size: 18),
                          label: Text(savingBatch ? 'Saving to Vault...' : 'Save Selected to Health Vault'),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildAgentAuditCard(dynamic dog) {
    final audit = _audit;
    if (audit == null) return const SizedBox.shrink();

    final checklist = (audit['checklist'] as List<dynamic>? ?? [])
        .map((e) => (e as Map).cast<String, dynamic>())
        .toList();
    final dueAlerts = (audit['due_alerts'] as List<dynamic>? ?? []).map((e) => e.toString()).toList();
    final idWarnings = (audit['identity_warnings'] as List<dynamic>? ?? []).map((e) => e.toString()).toList();
    final completed = (audit['completed_count'] as num?)?.toInt() ?? 0;
    final requiredCount = (audit['required_count'] as num?)?.toInt() ?? checklist.length;
    final chicEligible = audit['chic_eligible'] == true;
    final chicNum = (audit['chic_number'] ?? '').toString().trim();
    final rawBreed = _dogBreedOf(dog);
    final breed = rawBreed
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .map((w) => w[0].toUpperCase() + w.substring(1).toLowerCase())
        .join(' ');

    if (checklist.isEmpty && dueAlerts.isEmpty) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            const Color(0xFF1E3A8A).withValues(alpha: 0.06),
            const Color(0xFF059669).withValues(alpha: 0.06),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: chicEligible
              ? const Color(0xFF059669).withValues(alpha: 0.45)
              : const Color(0xFF1E3A8A).withValues(alpha: 0.25),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                chicEligible ? Icons.verified : Icons.fact_check_outlined,
                size: 20,
                color: chicEligible ? const Color(0xFF059669) : const Color(0xFF1E3A8A),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  breed.isNotEmpty ? 'Breed CHIC & Compliance Audit ($breed)' : 'CHIC & Health Readiness Audit',
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: chicEligible ? const Color(0xFFDCFCE7) : Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: chicEligible ? const Color(0xFF86EFAC) : const Color(0xFFCBD5E1),
                  ),
                ),
                child: Text(
                  chicNum.isNotEmpty
                      ? 'CHIC #$chicNum'
                      : (chicEligible ? 'CHIC Complete ($completed/$requiredCount)' : '$completed / $requiredCount CHIC Met'),
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w900,
                    color: chicEligible ? const Color(0xFF166534) : const Color(0xFF1E3A8A),
                  ),
                ),
              ),
            ],
          ),
          if (checklist.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: checklist.map((item) {
                final name = (item['name'] ?? '').toString();
                final status = (item['status'] ?? 'missing').toString();
                final isMet = status == 'met';
                final isSoon = status == 'expiring_soon';
                final isExpired = status == 'expired';

                Color bg = Colors.white;
                Color border = const Color(0xFFCBD5E1);
                Color fg = const Color(0xFF475569);
                IconData ic = Icons.add_circle_outline;

                if (isMet) {
                  bg = const Color(0xFFECFDF5);
                  border = const Color(0xFF6EE7B7);
                  fg = const Color(0xFF065F46);
                  ic = Icons.check_circle;
                } else if (isSoon) {
                  bg = const Color(0xFFFFFBEB);
                  border = const Color(0xFFFCD34D);
                  fg = const Color(0xFF92400E);
                  ic = Icons.schedule;
                } else if (isExpired) {
                  bg = const Color(0xFFFEF2F2);
                  border = const Color(0xFFFCA5A5);
                  fg = const Color(0xFFB91C1C);
                  ic = Icons.error_outline;
                }

                return InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: isMet
                      ? null
                      : () {
                          setState(() {
                            _recordType = name.toLowerCase().contains('dna') ? 'dna_panel' : 'ofa_clearance';
                            _titleCtrl.text = name;
                            _formExpanded = true;
                          });
                        },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: bg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(ic, size: 14, color: fg),
                        const SizedBox(width: 5),
                        Text(
                          name,
                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: fg),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
          if (dueAlerts.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFBEB),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFFDE68A)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: dueAlerts
                    .map(
                      (a) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 1.5),
                        child: Row(
                          children: [
                            const Icon(Icons.notifications_active_outlined, size: 14, color: Color(0xFFB45309)),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                a,
                                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF92400E)),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
          ],
          if (idWarnings.isNotEmpty) ...[
            const SizedBox(height: 8),
            ...idWarnings.map(
              (w) => Text(
                'Note: $w',
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF64748B)),
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _categoryCardTitle(String t) {
    switch (t) {
      case 'ofa_clearance':
        return 'OFA & CHIC Health Clearances';
      case 'dna_panel':
        return 'DNA & Genetic Test Panels';
      case 'vaccine':
        return 'Vaccines, Rabies & Titers';
      default:
        return 'Veterinary Exams & Licenses';
    }
  }

  IconData _categoryIcon(String t) {
    switch (t) {
      case 'ofa_clearance':
        return Icons.verified_user;
      case 'dna_panel':
        return Icons.biotech;
      case 'vaccine':
        return Icons.vaccines;
      default:
        return Icons.medical_information_outlined;
    }
  }

  Color _typeBadgeColor(String t) {
    switch (t) {
      case 'ofa_clearance':
        return const Color(0xFF1E3A8A);
      case 'vaccine':
        return const Color(0xFF065F46);
      case 'dna_panel':
        return const Color(0xFF6D28D9);
      default:
        return const Color(0xFFB45309);
    }
  }

  String _formatReadableDate(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return '';
    final dt = DateTime.tryParse(s.length >= 10 ? s.substring(0, 10) : s);
    if (dt == null) return s;
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${months[dt.month - 1]} ${dt.day}, ${dt.year}';
  }

  String _formatImportedStamp(String rawIso) {
    final s = rawIso.trim();
    if (s.isEmpty) return '';
    final dt = DateTime.tryParse(s)?.toLocal();
    if (dt == null) return '';
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${months[dt.month - 1]} ${dt.day}, ${dt.year}';
  }

  String _cleanNotesForDisplay(String rawNotes) {
    if (rawNotes.trim().isEmpty) return '';
    final lines = rawNotes
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty && !l.startsWith('Imported from ') && !l.startsWith('Imported via ') && l != 'Entered manually')
        .toList();
    return lines.join('  •  ');
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 880),
        child: !_hasAccess ? _buildUpgradeGate() : _buildVaultContent(),
      ),
    );
  }

  Widget _buildUpgradeGate() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
      children: [
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                const Color(0xFF1E3A8A).withValues(alpha: 0.10),
                const Color(0xFF0F766E).withValues(alpha: 0.08),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFF1E3A8A), width: 1.5),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E3A8A),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.health_and_safety, color: Colors.white, size: 26),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Health & OFA Record Vault',
                          style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
                        ),
                        Text(
                          'Included with Silver & Gold Memberships',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF1E3A8A)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Text(
                'Keep every dog\'s official health clearances, DNA panels, and vaccine due dates ringside-ready in one place:',
                style: TextStyle(fontSize: 13.5, height: 1.4, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              _perkRow(Icons.verified_user, 'OFA & CHIC Clearances: Hips, Elbows, Eyes (CAER), Cardiac & Thyroid with certificate numbers and dates.'),
              _perkRow(Icons.biotech, 'DNA & Genetic Panels: AKC DNA / Embark results attached directly to each dog.'),
              _perkRow(Icons.vaccines, 'Vaccine & Titer Reminders: Rabies, DHPP, Bordetella & 4Dx exam and expiration dates.'),
              _perkRow(Icons.picture_as_pdf, '1-Tap Health Dossier PDF: Format, print, save, or share a complete OFA & vaccine packet.'),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton.icon(
                  onPressed: widget.onRequestUpgrade,
                  icon: const Icon(Icons.workspace_premium),
                  label: const Text(
                    r'Upgrade to Silver ($4.99/mo or $49.99/yr)',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildGroupedCategoryCard(String categoryKey, List<JsonObj> items, dynamic dog) {
    final accent = _typeBadgeColor(categoryKey);
    final dogReg = _dogRegNameOf(dog);
    final dogAkc = _dogAkcOf(dog);
    final dogChip = _dogChipOf(dog);
    final dogDob = _dogDobOf(dog);
    final dogBreed = _dogBreedOf(dog);

    final idChips = <String>[
      if (dogBreed.isNotEmpty) dogBreed,
      if (dogAkc.isNotEmpty) 'AKC #$dogAkc',
      if (dogChip.isNotEmpty) 'Chip #$dogChip',
      if (dogDob.isNotEmpty) 'DOB: ${_formatReadableDate(dogDob)}',
    ];

    final now = DateTime.now();

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent.withValues(alpha: 0.28), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.07),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(15)),
              border: Border(bottom: BorderSide(color: accent.withValues(alpha: 0.16))),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 16,
                      backgroundColor: accent.withValues(alpha: 0.15),
                      child: Icon(_categoryIcon(categoryKey), color: accent, size: 18),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _categoryCardTitle(categoryKey),
                            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: accent),
                          ),
                          if (dogReg.isNotEmpty)
                            Text(
                              dogReg,
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF334155)),
                            ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: accent.withValues(alpha: 0.25)),
                      ),
                      child: Text(
                        '${items.length} ${items.length == 1 ? "Record" : "Records"}',
                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: accent),
                      ),
                    ),
                  ],
                ),
                if (idChips.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    idChips.join('  •  '),
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF475569)),
                  ),
                ],
              ],
            ),
          ),
          ...List.generate(items.length, (idx) {
            final rec = items[idx];
            final title = (rec['title'] ?? 'Health Record').toString().trim();
            final result = (rec['result_or_status'] ?? '').toString().trim();
            final cert = (rec['cert_number'] ?? '').toString().trim();
            final adminRaw = (rec['administered_date'] ?? '').toString().trim();
            final dueRaw = (rec['next_due_date'] ?? '').toString().trim();
            final cleanNotes = _cleanNotesForDisplay((rec['notes'] ?? '').toString());
            final srcSys = (rec['source_system'] ?? '').toString().trim();
            final srcRef = (rec['source_reference'] ?? '').toString().trim();
            final impStamp = _formatImportedStamp((rec['imported_at'] ?? rec['created_at'] ?? '').toString());

            final adminFmt = _formatReadableDate(adminRaw);
            final dueFmt = _formatReadableDate(dueRaw);
            final dueDt = dueRaw.isNotEmpty
                ? DateTime.tryParse(dueRaw.length >= 10 ? dueRaw.substring(0, 10) : dueRaw)
                : null;
            final isExpired = dueDt != null && dueDt.isBefore(now);
            final isDueSoon = dueDt != null && !isExpired && dueDt.isBefore(now.add(const Duration(days: 45)));

            final fallbackRecDate = adminFmt.isNotEmpty
                ? adminFmt
                : _formatImportedStamp((rec['created_at'] ?? '').toString());

            final isImported = (srcSys.isNotEmpty && srcSys != 'manual') || srcRef.isNotEmpty;
            final sourceText = isImported
                ? 'Source: ${srcRef.isNotEmpty ? srcRef : srcSys}${impStamp.isNotEmpty ? " • Imported $impStamp" : ""}'
                : (impStamp.isNotEmpty ? 'Logged manually • $impStamp' : '');

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (idx > 0)
                  const Divider(height: 1, thickness: 1, color: Color(0xFFE2E8F0)),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  title,
                                  style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
                                ),
                                if (result.isNotEmpty)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2.5),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFDCFCE7),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: const Color(0xFF86EFAC)),
                                    ),
                                    child: Text(
                                      result.toUpperCase(),
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w900,
                                        color: Color(0xFF166534),
                                      ),
                                    ),
                                  ),
                                if (fallbackRecDate.isNotEmpty)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF1F5F9),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(color: const Color(0xFFCBD5E1)),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(Icons.calendar_today_outlined, size: 12, color: Color(0xFF334155)),
                                        const SizedBox(width: 4),
                                        Text(
                                          adminFmt.isNotEmpty ? 'Date: $adminFmt' : 'Recorded: $fallbackRecDate',
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                            color: Color(0xFF334155),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                if (dueFmt.isNotEmpty)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                                    decoration: BoxDecoration(
                                      color: isExpired
                                          ? const Color(0xFFFEF2F2)
                                          : (isDueSoon ? const Color(0xFFFFFBEB) : const Color(0xFFF8FAFC)),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: isExpired
                                            ? const Color(0xFFFCA5A5)
                                            : (isDueSoon ? const Color(0xFFFDE68A) : const Color(0xFFCBD5E1)),
                                      ),
                                    ),
                                    child: Text(
                                      isExpired
                                          ? 'EXPIRED: $dueFmt'
                                          : (isDueSoon ? 'DUE SOON: $dueFmt' : 'Valid Thru: $dueFmt'),
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: isExpired
                                            ? const Color(0xFFB91C1C)
                                            : (isDueSoon ? const Color(0xFF92400E) : const Color(0xFF334155)),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            if (cert.isNotEmpty) ...[
                              const SizedBox(height: 5),
                              Row(
                                children: [
                                  const Icon(Icons.badge_outlined, size: 14, color: Color(0xFF1E3A8A)),
                                  const SizedBox(width: 5),
                                  Flexible(
                                    child: SelectableText(
                                      'Certificate / Registry #: $cert',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFF1E293B),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                            if (cleanNotes.isNotEmpty) ...[
                              const SizedBox(height: 5),
                              Text(
                                cleanNotes,
                                style: const TextStyle(
                                  fontSize: 12,
                                  height: 1.35,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF475569),
                                ),
                              ),
                            ],
                            if (sourceText.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  Icon(
                                    isImported ? Icons.verified_outlined : Icons.edit_note,
                                    size: 13,
                                    color: isImported ? const Color(0xFF059669) : const Color(0xFF64748B),
                                  ),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(
                                      sourceText,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: isImported ? const Color(0xFF065F46) : const Color(0xFF64748B),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Delete record',
                        icon: const Icon(Icons.delete_outline, size: 19, color: Colors.redAccent),
                        onPressed: () async {
                          await widget.api.deleteHealthRecord((rec['id'] ?? '').toString());
                          await _loadRecords();
                        },
                      ),
                    ],
                  ),
                ),
              ],
            );
          }),
        ],
      ),
    );
  }

  Widget _buildVaultContent() {
    final dog = _selectedDog;
    final filteredRecords = _filterCategory == 'all'
        ? _records
        : _records.where((r) => _normalizeCategory((r['record_type'] ?? '').toString()) == _filterCategory).toList();
    final presets = _presetsByCategory[_recordType] ?? const <String>[];

    final Map<String, List<JsonObj>> grouped = {};
    for (final cat in _categoryOrder) {
      final matching = filteredRecords
          .where((r) => _normalizeCategory((r['record_type'] ?? '').toString()) == cat)
          .toList();
      if (matching.isNotEmpty) {
        grouped[cat] = matching;
      }
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 640;

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 96),
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.health_and_safety, color: Color(0xFF1E3A8A), size: 22),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Health & OFA Record Keeper',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                        ),
                      ),
                      if (dog != null) ...[
                        if (widget.onOpenHeatTracker != null &&
                            ((dog is Map ? (dog['sex'] ?? '') : (() { try { return dog.sex ?? ''; } catch (_) { return ''; } }()))
                                .toString()
                                .trim()
                                .toUpperCase()
                                .startsWith('F'))) ...[
                          FilledButton.tonalIcon(
                            style: FilledButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            ),
                            onPressed: () => widget.onOpenHeatTracker!(dog),
                            icon: const Icon(Icons.favorite, size: 16, color: Color(0xFFBE185D)),
                            label: const Text('Heat', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                          ),
                          const SizedBox(width: 6),
                        ],
                        FilledButton.tonalIcon(
                          style: FilledButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          ),
                          onPressed: _loading
                              ? null
                              : () => exportAndShareHealthRecordPdf(
                                    context: context,
                                    dog: dog,
                                    records: _records,
                                    quickLook: _quickLook,
                                    shareDirectly: false,
                                  ),
                          icon: const Icon(Icons.picture_as_pdf, size: 16),
                          label: const Text('Print / PDF', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                        ),
                        const SizedBox(width: 6),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          ),
                          onPressed: _loading
                              ? null
                              : () => exportAndShareHealthRecordPdf(
                                    context: context,
                                    dog: dog,
                                    records: _records,
                                    quickLook: _quickLook,
                                    shareDirectly: true,
                                  ),
                          icon: const Icon(Icons.share, size: 16),
                          label: const Text('Share', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                        ),
                      ],
                    ],
                  ),
                  if (widget.dogs.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: widget.dogs.map((d) {
                        final id = _dogIdOf(d);
                        return ChoiceChip(
                          visualDensity: VisualDensity.compact,
                          label: Text(
                            _dogNameOf(d),
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                          selected: id == _selectedDogId,
                          onSelected: (_) {
                            setState(() => _selectedDogId = id);
                            _loadRecords();
                          },
                        );
                      }).toList(),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 10),

            if (widget.dogs.isEmpty)
              const K9EmptyState(
                type: K9EmptyIllustrationType.health,
                title: 'Add a Dog to Start Your Health Vault',
                subtitle: 'Add a dog on My Team first to log OFA clearances, CHIC numbers, DNA panels, and vaccine due dates.',
              )
            else ...[
              DogQuickLookCard(
                dog: dog,
                quickLook: _quickLook,
                records: _records,
                dogName: _dogNameOf(dog),
                onAddCheckupTap: () => _openAddRecordDialog(
                  presetType: 'vet_exam',
                  presetTitle: 'Annual Wellness Exam',
                ),
                onAddVaccineTap: () => _openAddRecordDialog(
                  presetType: 'vaccine',
                  presetTitle: 'Rabies (3-Year)',
                ),
                onEditTap: () async {
                  final sex = _dogField(dog, 'sex', (x) => (x.sex ?? 'F').toString(), 'F');
                  final saved = await DogQuickLookSheet.show(
                    context,
                    api: widget.api,
                    dogId: _selectedDogId,
                    dogName: _dogNameOf(dog),
                    sex: sex,
                    initialData: _quickLook,
                  );
                  if (saved != null && mounted) {
                    setState(() => _quickLook = saved);
                  }
                },
              ),
              if (!_loading) _buildAgentAuditCard(dog),

              Wrap(
                spacing: 6,
                runSpacing: 6,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _filterChip('all', 'All (${_records.length})'),
                      _filterChip('ofa_clearance', 'OFA / CHIC'),
                      _filterChip('dna_panel', 'DNA Panels'),
                      _filterChip('vaccine', 'Vaccines'),
                      _filterChip('vet_exam', 'Vet Exams'),
                    ],
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          backgroundColor: const Color(0xFF1E3A8A),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        ),
                        onPressed: _openHealthAgentScanSheet,
                        icon: const Icon(Icons.auto_awesome, size: 15),
                        label: const Text(
                          'AI Scan Vet / OFA',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                      ),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        ),
                        onPressed: () => _openAddRecordDialog(),
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text(
                      'Add Manual Record',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),

              if (_formExpanded)
                Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Add Health Record for ${_dogNameOf(dog)}',
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 10),
                        DropdownButtonFormField<String>(
                          initialValue: _recordType,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Information Type',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          items: const [
                            DropdownMenuItem(value: 'ofa_clearance', child: Text('OFA & CHIC Health Clearance (Hips, Elbows, Heart, Eyes)')),
                            DropdownMenuItem(value: 'dna_panel', child: Text('DNA & Genetic Test Panel')),
                            DropdownMenuItem(value: 'vaccine', child: Text('Vaccine / Rabies / Titer')),
                            DropdownMenuItem(value: 'vet_exam', child: Text('Veterinary Exam / County License')),
                          ],
                          onChanged: (v) {
                            if (v != null) setState(() => _recordType = v);
                          },
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: presets
                              .map((p) => ActionChip(
                                    visualDensity: VisualDensity.compact,
                                    label: Text(p, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                                    onPressed: () => setState(() => _titleCtrl.text = p),
                                  ))
                              .toList(),
                        ),
                        const SizedBox(height: 10),
                        if (isWide)
                          Row(
                            children: [
                              Expanded(
                                flex: 3,
                                child: TextField(
                                  controller: _titleCtrl,
                                  decoration: const InputDecoration(
                                    labelText: 'Test / Vaccine Name *',
                                    border: OutlineInputBorder(),
                                    isDense: true,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                flex: 2,
                                child: TextField(
                                  controller: _resultCtrl,
                                  decoration: const InputDecoration(
                                    labelText: 'Result (e.g. Good / Normal)',
                                    border: OutlineInputBorder(),
                                    isDense: true,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                flex: 2,
                                child: TextField(
                                  controller: _certCtrl,
                                  decoration: const InputDecoration(
                                    labelText: 'OFA / Cert #',
                                    border: OutlineInputBorder(),
                                    isDense: true,
                                  ),
                                ),
                              ),
                            ],
                          )
                        else ...[
                          TextField(
                            controller: _titleCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Test / Vaccine Name *',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _resultCtrl,
                                  decoration: const InputDecoration(
                                    labelText: 'Result',
                                    border: OutlineInputBorder(),
                                    isDense: true,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  controller: _certCtrl,
                                  decoration: const InputDecoration(
                                    labelText: 'OFA / Cert #',
                                    border: OutlineInputBorder(),
                                    isDense: true,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _adminDateCtrl,
                                readOnly: true,
                                onTap: () => _pickDateInto(_adminDateCtrl),
                                decoration: const InputDecoration(
                                  labelText: 'Exam / Report Date',
                                  hintText: 'YYYY-MM-DD',
                                  suffixIcon: Icon(Icons.calendar_today, size: 16),
                                  border: OutlineInputBorder(),
                                  isDense: true,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: _dueDateCtrl,
                                readOnly: true,
                                onTap: () => _pickDateInto(_dueDateCtrl, defaultOffsetDays: 365),
                                decoration: const InputDecoration(
                                  labelText: 'Expires / Next Due (Optional)',
                                  hintText: 'YYYY-MM-DD',
                                  suffixIcon: Icon(Icons.event, size: 16),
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
                              child: TextField(
                                controller: _notesCtrl,
                                decoration: const InputDecoration(
                                  labelText: 'Evaluator / Clinic / Notes (optional)',
                                  border: OutlineInputBorder(),
                                  isDense: true,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            SizedBox(
                              height: 40,
                              child: FilledButton.icon(
                                onPressed: _saving ? null : _addRecord,
                                icon: const Icon(Icons.save_outlined, size: 18),
                                label: Text(_saving ? 'Saving...' : 'Save'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),

              if (_loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 32),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (grouped.isEmpty)
                const K9EmptyState(
                  compact: true,
                  type: K9EmptyIllustrationType.health,
                  title: 'No Health or OFA Records Yet',
                  subtitle: 'Tap "AI Scan Vet / OFA" above to extract a certificate/invoice or tap "Add Manual" to log one.',
                )
              else
                ...grouped.entries.map((entry) => _buildGroupedCategoryCard(entry.key, entry.value, dog)),
            ],
          ],
        );
      },
    );
  }

  Widget _filterChip(String key, String label) {
    return ChoiceChip(
      visualDensity: VisualDensity.compact,
      label: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
      selected: _filterCategory == key,
      onSelected: (_) => setState(() => _filterCategory = key),
    );
  }

  Widget _perkRow(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: const Color(0xFF065F46)),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 12.5, height: 1.35))),
        ],
      ),
    );
  }
}