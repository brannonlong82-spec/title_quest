import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../core/api_client.dart';
import 'health_record_pdf_exporter.dart';
import '../import/file_bytes_reader.dart';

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
  List<JsonObj> _records = [];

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
      if (mounted) setState(() => _records = list);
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
      final extracted = (bytes != null && bytes.isNotEmpty)
          ? _extractPrintableText(bytes, ext)
          : '';

      final combined = '${file.name} $extracted';
      final certMatch = RegExp(r'\b([A-Z]{2,4}-\d{4,7}[A-Z0-9\-]*)\b').firstMatch(combined.toUpperCase());

      setState(() {
        _importedFileName = file.name;
        _importedFileSizeKb = ((bytes?.length ?? 0) / 1024).ceil();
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
          SnackBar(content: Text('Attached "${file.name}" ($_importedFileSizeKb KB)')),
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
        return 'OFA Health Clearance';
      case 'vaccine':
        return 'Vaccine / Titer';
      case 'dna_panel':
        return 'DNA / Genetic Test';
      default:
        return 'Vet / Cardiac / Eye Exam';
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_hasAccess) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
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
                _perkRow(Icons.upload_file, '1-Tap PDF & Photo Import: Upload official OFA letters and vet receipts with automatic source timestamps.'),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  height: 50,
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

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 96),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Health & OFA Record Keeper',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFFECFDF5),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFA7F3D0)),
              ),
              child: const Text(
                'UNLOCKED',
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Color(0xFF065F46)),
              ),
            ),
          ],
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
          DropdownButtonFormField<String>(
            initialValue: _selectedDogId,
            decoration: const InputDecoration(
              labelText: 'Select Dog',
              border: OutlineInputBorder(),
              isDense: true,
            ),
            items: widget.dogs
                .map((d) => DropdownMenuItem(
                      value: _dogIdOf(d),
                      child: Text(_dogNameOf(d)),
                    ))
                .toList(),
            onChanged: (v) {
              if (v != null) {
                setState(() => _selectedDogId = v);
                _loadRecords();
              }
            },
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: _loading
                      ? null
                      : () {
                          final selectedDog = widget.dogs.firstWhere(
                            (d) => _dogIdOf(d) == _selectedDogId,
                            orElse: () => widget.dogs.first,
                          );
                          exportAndShareHealthRecordPdf(
                            context: context,
                            dog: selectedDog,
                            records: _records,
                            shareDirectly: false,
                          );
                        },
                  icon: const Icon(Icons.picture_as_pdf, size: 18),
                  label: const Text('Print / Save PDF', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _loading
                      ? null
                      : () {
                          final selectedDog = widget.dogs.firstWhere(
                            (d) => _dogIdOf(d) == _selectedDogId,
                            orElse: () => widget.dogs.first,
                          );
                          exportAndShareHealthRecordPdf(
                            context: context,
                            dog: selectedDog,
                            records: _records,
                            shareDirectly: true,
                          );
                        },
                  icon: const Icon(Icons.share, size: 18),
                  label: const Text('Share PDF', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
              side: const BorderSide(color: Color(0xFF1E3A8A), width: 1.5),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: _saving ? null : _pickHealthFile,
            icon: const Icon(Icons.upload_file, color: Color(0xFF1E3A8A)),
            label: Text(
              _importedFileName == null
                  ? 'Import File (PDF / Photo)'
                  : 'Attached: $_importedFileName (${_importedFileSizeKb ?? 0} KB) • Replace',
              style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF1E3A8A)),
            ),
          ),
          if (_importedFileName != null && _importedAt != null) ...[
            const SizedBox(height: 4),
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
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                flex: 2,
                child: TextField(
                  controller: _titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Test / Vaccine Name * (e.g. OFA Hips)',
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
                    labelText: 'Result (e.g. Good)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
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
                  decoration: const InputDecoration(
                    labelText: 'Next Due (YYYY-MM-DD)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: _saving ? null : _addRecord,
            icon: const Icon(Icons.health_and_safety, size: 18),
            label: Text(_saving ? 'Saving...' : 'Save Health Record'),
          ),
          const Divider(height: 24),
          if (_loading)
            const Center(child: CircularProgressIndicator())
          else if (_records.isEmpty)
            const Text(
              'No health clearances or vaccine records logged for this dog yet.',
              style: TextStyle(fontSize: 13, color: Colors.blueGrey),
            )
          else
            ..._records.map((rec) {
              final notes = (rec['notes'] ?? '').toString();
              final isImported = notes.contains('Imported from ');
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: const Icon(Icons.verified_user, color: Color(0xFF1E3A8A)),
                  title: Text(
                    '${rec['title']} ${(rec['result_or_status'] ?? '').toString().isNotEmpty ? "• ${rec['result_or_status']}" : ""}',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${_typeLabel((rec['record_type'] ?? '').toString())}'
                        '${(rec['cert_number'] ?? '').toString().isNotEmpty ? " • #${rec['cert_number']}" : ""}'
                        '${(rec['next_due_date'] ?? '').toString().isNotEmpty ? " • Due: ${rec['next_due_date']}" : ""}',
                        style: const TextStyle(fontSize: 12),
                      ),
                      if (notes.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                          decoration: BoxDecoration(
                            color: isImported ? const Color(0xFFECFDF5) : const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(5),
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
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                    onPressed: () async {
                      await widget.api.deleteHealthRecord((rec['id'] ?? '').toString());
                      await _loadRecords();
                    },
                  ),
                ),
              );
            }),
        ],
      ],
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