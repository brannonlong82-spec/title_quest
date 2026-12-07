import 'package:flutter/material.dart';
import '../../core/api_client.dart';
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
    return t == 'beta' || t == 'silver' || t == 'gold';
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
    setState(() => _loading = true);
    try {
      final list = await widget.api.fetchHealthRecords(dogId: _selectedDogId);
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
                                      color: const Color(0xFFFFFBEB),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(color: const Color(0xFFFDE68A)),
                                    ),
                                    child: Text(
                                      'Expires / Due: $dueFmt',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: Color(0xFF92400E),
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
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    ),
                    onPressed: () => setState(() => _formExpanded = !_formExpanded),
                    icon: Icon(_formExpanded ? Icons.expand_less : Icons.add, size: 16),
                    label: Text(
                      _formExpanded ? 'Hide Manual Entry' : 'Add Manual Record',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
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
                  subtitle: 'Tap + in the bottom-right corner to scan/upload a certificate or tap "Add Manual Record" above.',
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