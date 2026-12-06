import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/api_client.dart';
import '../../core/widgets/k9_tactile_button.dart';
import '../../models/dog_profile.dart';
import 'import_conflict_helper.dart';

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

  bool _isNewDog = true;
  String? _selectedDogId;

  final Set<String> _selectedCategories = <String>{'identification'};

  static const List<(String, String)> _categoryDefs = [
    ('identification', 'Identification'),
    ('titles', 'Titles & Results'),
    ('health', 'Health, Clearances & Heat'),
    ('pedigree', 'Pedigree & Lineage'),
    ('provenance', 'Provenance & Notes'),
  ];

  final _callNameCtrl = TextEditingController();
  final _regNameCtrl = TextEditingController();
  final _breedCtrl = TextEditingController();
  final _colorCtrl = TextEditingController();
  final _dobCtrl = TextEditingController();
  final _akcCtrl = TextEditingController();
  final _microchipCtrl = TextEditingController();
  String _sex = 'F';

  final _eventNameCtrl = TextEditingController();
  final _classNameCtrl = TextEditingController();
  final _judgeNameCtrl = TextEditingController();
  final _pointsOrLegsCtrl = TextEditingController();

  final _healthTitleCtrl = TextEditingController();
  final _healthResultCtrl = TextEditingController();
  final _healthRegNumCtrl = TextEditingController();
  final _progesteroneCtrl = TextEditingController();

  final _sireCtrl = TextEditingController();
  final _damCtrl = TextEditingController();
  final _breederCtrl = TextEditingController();

  final _notesCtrl = TextEditingController();

  String _sourceSystem = 'manual';
  String _sourceReference = '';
  String? _attachedFileName;
  bool _parsingDoc = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.dogs.isNotEmpty) {
      _selectedDogId = widget.dogs.first.id;
    }
  }

  @override
  void dispose() {
    _callNameCtrl.dispose();
    _regNameCtrl.dispose();
    _breedCtrl.dispose();
    _colorCtrl.dispose();
    _dobCtrl.dispose();
    _akcCtrl.dispose();
    _microchipCtrl.dispose();
    _eventNameCtrl.dispose();
    _classNameCtrl.dispose();
    _judgeNameCtrl.dispose();
    _pointsOrLegsCtrl.dispose();
    _healthTitleCtrl.dispose();
    _healthResultCtrl.dispose();
    _healthRegNumCtrl.dispose();
    _progesteroneCtrl.dispose();
    _sireCtrl.dispose();
    _damCtrl.dispose();
    _breederCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  void _fillIfNotEmpty(TextEditingController ctrl, dynamic rawVal) {
    final val = (rawVal ?? '').toString().trim();
    if (val.isNotEmpty) {
      ctrl.text = val;
    }
  }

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
      final res = await widget.api.postJson(
        '/ocr/scan',
        <String, dynamic>{
          'user_key': widget.userKey,
          'tier': widget.currentTier,
          'raw_text': _notesCtrl.text.trim(),
          'image_base64': base64Data,
          'mime_type': mimeType,
          'source_system': 'ocr_document',
          'source_reference': fileName,
        },
      );

      final parsed = (res['parsed'] as Map?) ?? res;
      if (!mounted) return;

      setState(() {
        final hasPedigree = (parsed['sire_name'] ?? '').toString().trim().isNotEmpty ||
            (parsed['dam_name'] ?? '').toString().trim().isNotEmpty ||
            (parsed['breeder_name'] ?? '').toString().trim().isNotEmpty;
        if (hasPedigree) _selectedCategories.add('pedigree');

        final healthList = parsed['health_records'];
        if (healthList is List && healthList.isNotEmpty) {
          _selectedCategories.add('health');
        }

        final assessment = parsed['assessment'];
        if (assessment is Map &&
            (assessment['event_name'] ?? '').toString().trim().isNotEmpty) {
          _selectedCategories.add('titles');
        }

        _fillIfNotEmpty(_callNameCtrl, parsed['call_name'] ?? parsed['call_name_hint']);
        _fillIfNotEmpty(_regNameCtrl, parsed['registered_name']);
        _fillIfNotEmpty(_breedCtrl, parsed['breed']);
        _fillIfNotEmpty(_colorCtrl, parsed['color']);
        _fillIfNotEmpty(_dobCtrl, parsed['date_of_birth']);
        _fillIfNotEmpty(_akcCtrl, parsed['akc_number']);
        _fillIfNotEmpty(_microchipCtrl, parsed['microchip_number']);
        final s = (parsed['sex'] ?? '').toString().trim().toUpperCase();
        if (s == 'M' || s == 'F') _sex = s;

        _fillIfNotEmpty(_sireCtrl, parsed['sire_name']);
        _fillIfNotEmpty(_damCtrl, parsed['dam_name']);
        _fillIfNotEmpty(_breederCtrl, parsed['breeder_name']);

        if (assessment is Map) {
          _fillIfNotEmpty(_eventNameCtrl, assessment['event_name']);
          _fillIfNotEmpty(_classNameCtrl, assessment['class_name']);
          _fillIfNotEmpty(_judgeNameCtrl, assessment['evaluator_name']);
          _fillIfNotEmpty(_pointsOrLegsCtrl, assessment['score']);
        }

        if (healthList is List && healthList.isNotEmpty && healthList.first is Map) {
          final firstH = healthList.first as Map;
          _fillIfNotEmpty(_healthTitleCtrl, firstH['title']);
          _fillIfNotEmpty(_healthResultCtrl, firstH['result_value']);
          _fillIfNotEmpty(_healthRegNumCtrl, firstH['registry_number']);
        }

        _fillIfNotEmpty(_notesCtrl, parsed['notes'] ?? parsed['extracted_text']);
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
      final result = await FilePicker.platform.pickFiles(
        withData: true,
        type: FileType.custom,
        allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png', 'webp', 'txt'],
      );
      if (result == null || result.files.isEmpty) return;
      final file = result.files.first;
      final bytes = file.bytes;
      if (bytes == null || bytes.isEmpty) return;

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

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      Map<String, dynamic> payload = <String, dynamic>{
        'call_name': _callNameCtrl.text.trim(),
        'registered_name': _regNameCtrl.text.trim(),
        'breed': _breedCtrl.text.trim(),
        'color': _colorCtrl.text.trim(),
        'sex': _sex,
        if (_dobCtrl.text.trim().isNotEmpty) 'date_of_birth': _dobCtrl.text.trim(),
        'akc_number': _akcCtrl.text.trim(),
        'microchip_number': _microchipCtrl.text.trim(),
        'sire_name': _sireCtrl.text.trim(),
        'dam_name': _damCtrl.text.trim(),
        'breeder_name': _breederCtrl.text.trim(),
        'event_name': _eventNameCtrl.text.trim(),
        'class_name': _classNameCtrl.text.trim(),
        'judge_name': _judgeNameCtrl.text.trim(),
        'points_or_legs': _pointsOrLegsCtrl.text.trim(),
        'health_title': _healthTitleCtrl.text.trim(),
        'health_result': _healthResultCtrl.text.trim(),
        'health_registry_number': _healthRegNumCtrl.text.trim(),
        'progesterone_notes': _progesteroneCtrl.text.trim(),
        'notes': _notesCtrl.text.trim(),
        'source_system': _sourceSystem,
        'source_reference': _sourceReference,
        'imported_at': DateTime.now().toUtc().toIso8601String(),
      };

      if (!_isNewDog && _selectedDogId != null) {
        final matchList = widget.dogs.where((d) => d.id == _selectedDogId).toList();
        if (matchList.isNotEmpty) {
          final existingDog = matchList.first;
          payload = await applyImportWithConflictCheck(
            context: context,
            dogName: existingDog.callName,
            existingDog: existingDog.toJson(),
            incomingFields: payload,
            existingSource: 'Current Profile',
            incomingSource: _sourceReference.isNotEmpty ? _sourceReference : 'Add New Data Entry',
          );
        }
      }

      if (_isNewDog && (payload['call_name'] ?? '').toString().trim().isEmpty) {
        final reg = (payload['registered_name'] ?? '').toString().trim();
        payload['call_name'] = reg.isNotEmpty ? reg.split(RegExp(r'\s+')).last : 'New Dog';
      }

      await widget.onSaveData(JsonObj.from(payload), _isNewDog ? null : _selectedDogId);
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
                'Select New or Current Dog, choose data categories, load a document to auto-populate, and edit any field manually.',
                style: TextStyle(fontSize: 12, color: Colors.blueGrey),
              ),
              const SizedBox(height: 12),

              const Text('1. Target Dog', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
              const SizedBox(height: 6),
              SegmentedButton<bool>(
                segments: [
                  const ButtonSegment(value: true, label: Text('New Dog'), icon: Icon(Icons.pets, size: 16)),
                  ButtonSegment(
                    value: false,
                    enabled: widget.dogs.isNotEmpty,
                    label: const Text('Current Dog'),
                    icon: const Icon(Icons.check_circle_outline, size: 16),
                  ),
                ],
                selected: {_isNewDog},
                onSelectionChanged: (s) {
                  setState(() {
                    _isNewDog = s.first;
                    if (!_isNewDog && _selectedDogId == null && widget.dogs.isNotEmpty) {
                      _selectedDogId = widget.dogs.first.id;
                    }
                  });
                },
              ),
              if (!_isNewDog && widget.dogs.isNotEmpty) ...[
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  key: ValueKey('target_dog_$_selectedDogId'),
                  initialValue: _selectedDogId,
                  decoration: const InputDecoration(
                    labelText: 'Select Current Dog',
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
              ],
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
                        'Auto-populated from $_attachedFileName — review or edit any field below.',
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF059669)),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),

              if (_selectedCategories.contains('identification')) ...[
                const Text('Identification', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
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
                      child: TextField(
                        controller: _breedCtrl,
                        decoration: const InputDecoration(labelText: 'Breed', border: OutlineInputBorder(), isDense: true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _colorCtrl,
                        decoration: const InputDecoration(labelText: 'Coat Color (e.g. Cream, Golden)', border: OutlineInputBorder(), isDense: true),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _dobCtrl,
                        decoration: const InputDecoration(labelText: 'Date of Birth (YYYY-MM-DD)', border: OutlineInputBorder(), isDense: true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 115,
                      child: DropdownButtonFormField<String>(
                        key: ValueKey('add_data_sex_$_sex'),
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
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _akcCtrl,
                        decoration: const InputDecoration(labelText: 'AKC / Registry #', border: OutlineInputBorder(), isDense: true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _microchipCtrl,
                        decoration: const InputDecoration(labelText: 'Microchip #', border: OutlineInputBorder(), isDense: true),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
              ],

              if (_selectedCategories.contains('titles')) ...[
                const Text('Titles & Results', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                const SizedBox(height: 8),
                TextField(
                  controller: _eventNameCtrl,
                  decoration: const InputDecoration(labelText: 'Trial / Show / Event Name', border: OutlineInputBorder(), isDense: true),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _classNameCtrl,
                        decoration: const InputDecoration(labelText: 'Class / Element / Title', border: OutlineInputBorder(), isDense: true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _judgeNameCtrl,
                        decoration: const InputDecoration(labelText: 'Judge / Evaluator', border: OutlineInputBorder(), isDense: true),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _pointsOrLegsCtrl,
                  decoration: const InputDecoration(labelText: 'Points / Legs / Score', border: OutlineInputBorder(), isDense: true),
                ),
                const SizedBox(height: 12),
              ],

              if (_selectedCategories.contains('health')) ...[
                const Text('Health, Clearances & Heat Cycles', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                const SizedBox(height: 8),
                TextField(
                  controller: _healthTitleCtrl,
                  decoration: const InputDecoration(labelText: 'Clearance / Test / Exam Title', border: OutlineInputBorder(), isDense: true),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _healthResultCtrl,
                        decoration: const InputDecoration(labelText: 'Result / Grade', border: OutlineInputBorder(), isDense: true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _healthRegNumCtrl,
                        decoration: const InputDecoration(labelText: 'OFA / DNA / Cert #', border: OutlineInputBorder(), isDense: true),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _progesteroneCtrl,
                  decoration: const InputDecoration(labelText: 'Heat / Progesterone / Whelping Notes', border: OutlineInputBorder(), isDense: true),
                ),
                const SizedBox(height: 12),
              ],

              if (_selectedCategories.contains('pedigree')) ...[
                const Text('Pedigree & Lineage', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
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
                const SizedBox(height: 8),
                TextField(
                  controller: _breederCtrl,
                  decoration: const InputDecoration(labelText: 'Breeder', border: OutlineInputBorder(), isDense: true),
                ),
                const SizedBox(height: 12),
              ],

              if (_selectedCategories.contains('provenance')) ...[
                const Text('Provenance & Notes', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                const SizedBox(height: 8),
              ],
              TextField(
                controller: _notesCtrl,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Notes / Additional Details', border: OutlineInputBorder(), isDense: true),
              ),

              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(_error!, style: TextStyle(color: Colors.red.shade700, fontSize: 12, fontWeight: FontWeight.w600)),
              ],
              const SizedBox(height: 16),

              K9TactileButton(
                label: _saving ? 'Saving Data...' : 'Save Data to Profile',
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