import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../core/api_client.dart';
import '../import/file_bytes_reader.dart';
import 'health_record_pdf_exporter.dart';

class HealthRecordsTab extends StatefulWidget {
  final TitleQuestApi api;
  final String currentTier;
  final List<dynamic> dogs;
  final VoidCallback onRequestUpgrade;

  const HealthRecordsTab({
    super.key,
    required this.api,
    required this.currentTier,
    required this.dogs,
    required this.onRequestUpgrade,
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
  final _dueDateCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  String? _importedFileName;
  int? _importedFileSizeKb;
  DateTime? _importedAt;
  bool _loading = true;
  bool _saving = false;
  bool _formExpanded = true;
  List<JsonObj> _records = [];

  static const Map<String, List<String>> _presetsByCategory = {
    'ofa_clearance': ['OFA Hips', 'OFA Elbows', 'CAER Eye Exam', 'OFA Cardiac', 'OFA Patellas', 'OFA Thyroid', 'CHIC Certification'],
    'vaccine': ['Rabies (3-Year)', 'DHPP / Distemper', 'Bordetella', 'Leptospirosis', 'Canine Influenza', 'Heartworm 4Dx Test'],
    'dna_panel': ['Embark Breed + Health', 'Wisdom Panel', 'MDR1 Drug Sensitivity', 'PRA-PRCD', 'DM (Degenerative Myelopathy)', 'vWD Type 1'],
    'vet_exam': ['Annual Wellness Exam', 'Pre-Breeding Brucellosis', 'Progesterone Baseline', 'OFA PennHIP Eval'],
  };

  bool get _hasAccess {
    final t = widget.currentTier.toLowerCase().trim();
    return t == 'beta' || t == 'silver' || t == 'gold';
  }

  String _dogIdOf(dynamic d) {
    if (d is Map) return (d['id'] ?? '').toString();
    try {
      return (d.id ?? '').toString();
    } catch (_) {
      return '';
    }
  }

  String _dogNameOf(dynamic d) {
    if (d is Map) return (d['call_name'] ?? 'Dog').toString();
    try {
      return (d.callName ?? 'Dog').toString();
    } catch (_) {
      return 'Dog';
    }
  }

  dynamic get _selectedDog {
    if (widget.dogs.isEmpty) return null;
    return widget.dogs.firstWhere(
      (d) => _dogIdOf(d) == _selectedDogId,
      orElse: () => widget.dogs.first,
    );
  }

  @override
  void initState() {
    super.initState();
    if (widget.dogs.isNotEmpty) {
      _selectedDogId = _dogIdOf(widget.dogs.first);
    }
    _loadRecords();
  }

  @override
  void didUpdateWidget(covariant HealthRecordsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_selectedDogId.isEmpty && widget.dogs.isNotEmpty) {
      _selectedDogId = _dogIdOf(widget.dogs.first);
      _loadRecords();
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _resultCtrl.dispose();
    _certCtrl.dispose();
    _dueDateCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadRecords() async {
    if (!_hasAccess || _selectedDogId.isEmpty) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    setState(() => _loading = true);
    try {
      final list = await widget.api.fetchHealthRecords(dogId: _selectedDogId);
      if (mounted) {
        setState(() {
          _records = list;
          if (list.isNotEmpty) _formExpanded = false;
        });
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _extractPrintableText(Uint8List bytes, String ext) {
    if (ext == 'txt' || ext == 'csv') {
      return utf8.decode(bytes, allowMalformed: true).trim();
    }
    final raw = latin1.decode(bytes, allowInvalid: true);
    final matches = RegExp(r'[A-Za-z0-9][A-Za-z0-9\s\-\.\,\:\#\/\(\)]{5,}')
        .allMatches(raw)
        .map((m) => m.group(0)!.trim())
        .where((s) =>
            !s.startsWith('obj') &&
            !s.startsWith('endobj') &&
            !s.contains('FlateDecode') &&
            !s.contains('Filter'))
        .take(15)
        .toList();
    return matches.join(' ');
  }

  Future<void> _pickHealthFile() async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png', 'webp', 'txt'],
      );
      if (files.isEmpty) return;

      final file = files.first;
      final ext = (file.extension ?? '').toLowerCase();
      final bytes = await readPlatformFileBytes(file);
      final extracted = (bytes != null && bytes.isNotEmpty) ? _extractPrintableText(bytes, ext) : '';

      final combined = '${file.name} $extracted';
      final certMatch = RegExp(r'\b([A-Z]{2,4}-\d{4,7}[A-Z0-9\-]*)\b').firstMatch(combined.toUpperCase());

      setState(() {
        _importedFileName = file.name;
        _importedFileSizeKb = ((bytes?.lengthInBytes ?? 0) / 1024).ceil();
        _importedAt = DateTime.now();

        if (_titleCtrl.text.trim().isEmpty) {
          final baseName = file.name.replaceAll(RegExp(r'\.[^.]+$'), '').replaceAll('_', ' ');
          _titleCtrl.text = baseName;
        }
        if (certMatch != null && _certCtrl.text.trim().isEmpty) {
          _certCtrl.text = certMatch.group(1)!;
        }
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Attached "${file.name}"')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not import file: $e')),
        );
      }
    }
  }

  Future<void> _pickDueDate() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now().add(const Duration(days: 365)),
      firstDate: DateTime(2015),
      lastDate: DateTime.now().add(const Duration(days: 3650)),
    );
    if (picked != null && mounted) {
      final m = picked.month.toString().padLeft(2, '0');
      final d = picked.day.toString().padLeft(2, '0');
      setState(() => _dueDateCtrl.text = '${picked.year}-$m-$d');
    }
  }

  String _formatTimestamp(DateTime dt) {
    final local = dt.toLocal();
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final hour12 = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final minute = local.minute.toString().padLeft(2, '0');
    final amPm = local.hour >= 12 ? 'PM' : 'AM';
    return '${months[local.month - 1]} ${local.day}, ${local.year} at $hour12:$minute $amPm';
  }

  Future<void> _addRecord() async {
    if (_titleCtrl.text.trim().isEmpty || _selectedDogId.isEmpty) return;
    setState(() => _saving = true);
    try {
      final userNote = _notesCtrl.text.trim();
      final provenanceNote = _importedFileName != null
          ? 'Imported from $_importedFileName • ${_formatTimestamp(_importedAt ?? DateTime.now())}'
          : 'Entered manually';
      final combinedNotes = userNote.isNotEmpty ? '$userNote\n$provenanceNote' : provenanceNote;

      await widget.api.createHealthRecord({
        'dog_id': _selectedDogId,
        'record_type': _recordType,
        'title': _titleCtrl.text.trim(),
        'result_or_status': _resultCtrl.text.trim(),
        'cert_number': _certCtrl.text.trim(),
        'next_due_date': _dueDateCtrl.text.trim(),
        'notes': combinedNotes,
      });

      _titleCtrl.clear();
      _resultCtrl.clear();
      _certCtrl.clear();
      _dueDateCtrl.clear();
      _notesCtrl.clear();
      setState(() {
        _importedFileName = null;
        _importedFileSizeKb = null;
        _importedAt = null;
      });
      await _loadRecords();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _typeLabel(String t) {
    switch (t) {
      case 'ofa_clearance':
        return 'OFA Clearance';
      case 'vaccine':
        return 'Vaccine / Titer';
      case 'dna_panel':
        return 'DNA Panel';
      default:
        return 'Vet / Exam';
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
              _perkRow(Icons.verified_user, 'OFA & CHIC Clearances: Hips, Elbows, Eyes (CAER), Cardiac & Thyroid with certificate numbers.'),
              _perkRow(Icons.biotech, 'DNA & Genetic Panels: Embark / Paw Print results (MDR1, PRA, DM, vWD) attached directly to each dog.'),
              _perkRow(Icons.vaccines, 'Vaccine & Titer Reminders: Rabies, DHPP, Bordetella & 4Dx expiration dates for show entry verification.'),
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

  Widget _buildVaultContent() {
    final dog = _selectedDog;
    final filteredRecords = _filterCategory == 'all'
        ? _records
        : _records.where((r) => (r['record_type'] ?? '').toString() == _filterCategory).toList();
    final presets = _presetsByCategory[_recordType] ?? const <String>[];

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 640;

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 96),
          children: [
            // 1. Header Bar + PDF Export Actions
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
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: widget.dogs.map((d) {
                          final id = _dogIdOf(d);
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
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
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),

            if (widget.dogs.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Add a dog to your team first to log OFA clearances and vaccine records.'),
                ),
              )
            else ...[
              // 2. Collapsible Log / Import Card
              Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      InkWell(
                        onTap: () => setState(() => _formExpanded = !_formExpanded),
                        child: Row(
                          children: [
                            const Icon(Icons.add_circle_outline, size: 19, color: Color(0xFF1E3A8A)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Add OFA Clearance, DNA Panel or Vaccine for ${_dogNameOf(dog)}',
                                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                              ),
                            ),
                            Icon(_formExpanded ? Icons.expand_less : Icons.expand_more, color: Colors.blueGrey),
                          ],
                        ),
                      ),
                      if (_formExpanded) ...[
                        const SizedBox(height: 12),
                        // Category + Import File Row
                        if (isWide)
                          Row(
                            children: [
                              Expanded(
                                flex: 3,
                                child: DropdownButtonFormField<String>(
                                  initialValue: _recordType,
                                  decoration: const InputDecoration(
                                    labelText: 'Record Category',
                                    border: OutlineInputBorder(),
                                    isDense: true,
                                  ),
                                  items: const [
                                    DropdownMenuItem(value: 'ofa_clearance', child: Text('OFA Health Clearance (Hips, Elbows, Heart, Eyes)')),
                                    DropdownMenuItem(value: 'vaccine', child: Text('Vaccine / Rabies / Bordetella')),
                                    DropdownMenuItem(value: 'dna_panel', child: Text('DNA / Genetic Panel')),
                                    DropdownMenuItem(value: 'vet_exam', child: Text('Annual Vet / Reproductive Exam')),
                                  ],
                                  onChanged: (v) {
                                    if (v != null) setState(() => _recordType = v);
                                  },
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                flex: 2,
                                child: SizedBox(
                                  height: 44,
                                  child: OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      side: const BorderSide(color: Color(0xFF1E3A8A), width: 1.4),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                    ),
                                    onPressed: _saving ? null : _pickHealthFile,
                                    icon: const Icon(Icons.upload_file, size: 18, color: Color(0xFF1E3A8A)),
                                    label: Text(
                                      _importedFileName == null ? 'Import PDF / Photo' : _importedFileName!,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF1E3A8A)),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          )
                        else ...[
                          DropdownButtonFormField<String>(
                            initialValue: _recordType,
                            decoration: const InputDecoration(
                              labelText: 'Record Category',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                            items: const [
                              DropdownMenuItem(value: 'ofa_clearance', child: Text('OFA Health Clearance (Hips, Elbows, Heart, Eyes)')),
                              DropdownMenuItem(value: 'vaccine', child: Text('Vaccine / Rabies / Bordetella')),
                              DropdownMenuItem(value: 'dna_panel', child: Text('DNA / Genetic Panel')),
                              DropdownMenuItem(value: 'vet_exam', child: Text('Annual Vet / Reproductive Exam')),
                            ],
                            onChanged: (v) {
                              if (v != null) setState(() => _recordType = v);
                            },
                          ),
                          const SizedBox(height: 8),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 12),
                              side: const BorderSide(color: Color(0xFF1E3A8A), width: 1.4),
                            ),
                            onPressed: _saving ? null : _pickHealthFile,
                            icon: const Icon(Icons.upload_file, size: 18, color: Color(0xFF1E3A8A)),
                            label: Text(
                              _importedFileName == null
                                  ? 'Import File (PDF / Photo)'
                                  : 'Attached: $_importedFileName (${_importedFileSizeKb ?? 0} KB)',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF1E3A8A)),
                            ),
                          ),
                        ],
                        if (_importedFileName != null && _importedAt != null) ...[
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              const Icon(Icons.verified_outlined, size: 14, color: Color(0xFF065F46)),
                              const SizedBox(width: 5),
                              Expanded(
                                child: Text(
                                  'Source: $_importedFileName • ${_formatTimestamp(_importedAt!)}',
                                  style: const TextStyle(fontSize: 11, color: Color(0xFF065F46), fontWeight: FontWeight.w600),
                                ),
                              ),
                              TextButton(
                                style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                                onPressed: () => setState(() {
                                  _importedFileName = null;
                                  _importedFileSizeKb = null;
                                  _importedAt = null;
                                }),
                                child: const Text('Clear', style: TextStyle(fontSize: 11)),
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 10),

                        // Quick-select preset chips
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

                        // Fields Grid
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
                              const SizedBox(width: 8),
                              Expanded(
                                flex: 2,
                                child: TextField(
                                  controller: _dueDateCtrl,
                                  readOnly: true,
                                  onTap: _pickDueDate,
                                  decoration: const InputDecoration(
                                    labelText: 'Next Due',
                                    hintText: 'YYYY-MM-DD',
                                    suffixIcon: Icon(Icons.event, size: 17),
                                    border: OutlineInputBorder(),
                                    isDense: true,
                                  ),
                                ),
                              ),
                            ],
                          )
                        else ...[
                          Row(
                            children: [
                              Expanded(
                                flex: 2,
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
                                child: TextField(
                                  controller: _resultCtrl,
                                  decoration: const InputDecoration(
                                    labelText: 'Result',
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
                                  controller: _certCtrl,
                                  decoration: const InputDecoration(
                                    labelText: 'OFA / Cert #',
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
                                  onTap: _pickDueDate,
                                  decoration: const InputDecoration(
                                    labelText: 'Next Due',
                                    suffixIcon: Icon(Icons.event, size: 17),
                                    border: OutlineInputBorder(),
                                    isDense: true,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _notesCtrl,
                                decoration: const InputDecoration(
                                  labelText: 'Clinic / Vet Notes (optional)',
                                  border: OutlineInputBorder(),
                                  isDense: true,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            SizedBox(
                              height: 42,
                              child: FilledButton.icon(
                                onPressed: _saving ? null : _addRecord,
                                icon: const Icon(Icons.health_and_safety, size: 18),
                                label: Text(_saving ? 'Saving...' : 'Save Record'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              // 3. Category Filter Strip
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _filterChip('all', 'All (${_records.length})'),
                    _filterChip('ofa_clearance', 'OFA / CHIC'),
                    _filterChip('dna_panel', 'DNA Panels'),
                    _filterChip('vaccine', 'Vaccines'),
                    _filterChip('vet_exam', 'Vet Exams'),
                  ],
                ),
              ),
              const SizedBox(height: 10),

              // 4. Records List
              if (_loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 32),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (filteredRecords.isEmpty)
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: const Column(
                    children: [
                      Icon(Icons.folder_special_outlined, size: 36, color: Colors.blueGrey),
                      SizedBox(height: 8),
                      Text(
                        'No health clearances or vaccine records logged yet.',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Use the form above or import an OFA / Vet PDF to build a shareable health dossier.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: Colors.blueGrey),
                      ),
                    ],
                  ),
                )
              else
                ...filteredRecords.map((rec) {
                  final rType = (rec['record_type'] ?? '').toString();
                  final badgeColor = _typeBadgeColor(rType);
                  final notes = (rec['notes'] ?? '').toString();
                  final isImported = notes.contains('Imported from ');

                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CircleAvatar(
                            radius: 18,
                            backgroundColor: badgeColor.withValues(alpha: 0.12),
                            child: Icon(Icons.verified_user, color: badgeColor, size: 18),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      (rec['title'] ?? '').toString(),
                                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                                    ),
                                    if ((rec['result_or_status'] ?? '').toString().isNotEmpty)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFDCFCE7),
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                        child: Text(
                                          rec['result_or_status'].toString(),
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                            color: Color(0xFF15803D),
                                          ),
                                        ),
                                      ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: badgeColor.withValues(alpha: 0.10),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        _typeLabel(rType),
                                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: badgeColor),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  [
                                    if ((rec['cert_number'] ?? '').toString().isNotEmpty) 'Cert #${rec['cert_number']}',
                                    if ((rec['next_due_date'] ?? '').toString().isNotEmpty) 'Due: ${rec['next_due_date']}',
                                  ].join('  •  '),
                                  style: const TextStyle(fontSize: 12, color: Color(0xFF475569), fontWeight: FontWeight.w600),
                                ),
                                if (notes.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: isImported ? const Color(0xFFECFDF5) : const Color(0xFFF1F5F9),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: isImported ? const Color(0xFFA7F3D0) : const Color(0xFFCBD5E1),
                                      ),
                                    ),
                                    child: Text(
                                      notes,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: isImported ? const Color(0xFF065F46) : const Color(0xFF475569),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Delete record',
                            icon: const Icon(Icons.delete_outline, size: 19, color: Colors.red),
                            onPressed: () async {
                              await widget.api.deleteHealthRecord((rec['id'] ?? '').toString());
                              await _loadRecords();
                            },
                          ),
                        ],
                      ),
                    ),
                  );
                }),
            ],
          ],
        );
      },
    );
  }

  Widget _filterChip(String key, String label) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        visualDensity: VisualDensity.compact,
        label: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
        selected: _filterCategory == key,
        onSelected: (_) => setState(() => _filterCategory = key),
      ),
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