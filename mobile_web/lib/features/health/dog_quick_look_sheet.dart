import 'package:flutter/material.dart';
import '../../core/api_client.dart';

class DogQuickLookSheet extends StatefulWidget {
  final TitleQuestApi api;
  final String dogId;
  final String dogName;
  final String sex;
  final JsonObj? initialData;

  const DogQuickLookSheet({
    super.key,
    required this.api,
    required this.dogId,
    required this.dogName,
    required this.sex,
    this.initialData,
  });

  static Future<JsonObj?> show(
    BuildContext context, {
    required TitleQuestApi api,
    required String dogId,
    required String dogName,
    required String sex,
    JsonObj? initialData,
  }) {
    return showModalBottomSheet<JsonObj>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => DogQuickLookSheet(
        api: api,
        dogId: dogId,
        dogName: dogName,
        sex: sex,
        initialData: initialData,
      ),
    );
  }

  @override
  State<DogQuickLookSheet> createState() => _DogQuickLookSheetState();
}

class _DogQuickLookSheetState extends State<DogQuickLookSheet> {
  static const _peopleOptions = ['unknown', 'friendly', 'cautious', 'shy', 'reactive', 'bite_risk'];
  static const _childrenOptions = ['unknown', 'good_with_kids', 'older_kids_only', 'cautious', 'no_children'];
  static const _dogsOptions = ['unknown', 'dog_friendly', 'selective', 'same_sex_aggressive', 'no_other_dogs'];
  static const _animalsOptions = ['unknown', 'cat_safe', 'cautious', 'high_prey_drive', 'keep_separate'];
  static const _handlingFlagOptions = [
    'Muzzle Recommended',
    'Head Shy',
    'Nail Trim Sensitive',
    'Resource Guarder',
    'Escape Artist',
    'Crate Reactive',
    'Vet Sedation Note',
  ];

  bool _isAltered = false;
  late final TextEditingController _weightCtrl;
  late final TextEditingController _vetNameCtrl;
  late final TextEditingController _vetPhoneCtrl;
  late final TextEditingController _emergencyVetCtrl;
  late final TextEditingController _allergiesCtrl;
  late final TextEditingController _insProviderCtrl;
  late final TextEditingController _insPolicyCtrl;
  late final TextEditingController _insPhoneCtrl;
  late final TextEditingController _insRenewalCtrl;
  late final TextEditingController _insNotesCtrl;
  late final TextEditingController _tempNotesCtrl;

  String _tempPeople = 'unknown';
  String _tempChildren = 'unknown';
  String _tempDogs = 'unknown';
  String _tempAnimals = 'unknown';
  Set<String> _handlingFlags = {};
  bool _saving = false;

  String _pickVal(String current, List<String> allowed) {
    final s = current.toLowerCase().trim();
    return allowed.contains(s) ? s : allowed.first;
  }

  @override
  void initState() {
    super.initState();
    final d = widget.initialData ?? const <String, dynamic>{};
    _isAltered = d['is_altered'] == true;
    final wt = d['latest_weight_lbs'];
    _weightCtrl = TextEditingController(text: wt == null ? '' : wt.toString());
    _vetNameCtrl = TextEditingController(text: (d['primary_vet_name'] ?? '').toString());
    _vetPhoneCtrl = TextEditingController(text: (d['primary_vet_phone'] ?? '').toString());
    _emergencyVetCtrl = TextEditingController(text: (d['emergency_vet_info'] ?? '').toString());
    _allergiesCtrl = TextEditingController(text: (d['allergies_meds'] ?? '').toString());
    _insProviderCtrl = TextEditingController(text: (d['pet_insurance_provider'] ?? '').toString());
    _insPolicyCtrl = TextEditingController(text: (d['pet_insurance_policy_number'] ?? '').toString());
    _insPhoneCtrl = TextEditingController(text: (d['pet_insurance_phone'] ?? '').toString());
    _insRenewalCtrl = TextEditingController(text: (d['pet_insurance_renewal_date'] ?? '').toString());
    _insNotesCtrl = TextEditingController(text: (d['pet_insurance_notes'] ?? '').toString());
    _tempNotesCtrl = TextEditingController(text: (d['temperament_notes'] ?? '').toString());

    _tempPeople = _pickVal((d['temperament_people'] ?? 'unknown').toString(), _peopleOptions);
    _tempChildren = _pickVal((d['temperament_children'] ?? 'unknown').toString(), _childrenOptions);
    _tempDogs = _pickVal((d['temperament_dogs'] ?? 'unknown').toString(), _dogsOptions);
    _tempAnimals = _pickVal((d['temperament_other_animals'] ?? 'unknown').toString(), _animalsOptions);

    final rawFlags = d['temperament_handling_flags'];
    if (rawFlags is List) {
      _handlingFlags = rawFlags.map((e) => e.toString()).where((s) => s.trim().isNotEmpty).toSet();
    }
  }

  @override
  void dispose() {
    _weightCtrl.dispose();
    _vetNameCtrl.dispose();
    _vetPhoneCtrl.dispose();
    _emergencyVetCtrl.dispose();
    _allergiesCtrl.dispose();
    _insProviderCtrl.dispose();
    _insPolicyCtrl.dispose();
    _insPhoneCtrl.dispose();
    _insRenewalCtrl.dispose();
    _insNotesCtrl.dispose();
    _tempNotesCtrl.dispose();
    super.dispose();
  }

  String _pretty(String raw) => raw
      .replaceAll('_', ' ')
      .split(' ')
      .map((w) => w.isEmpty ? '' : '${w[0].toUpperCase()}${w.substring(1)}')
      .join(' ');

  Future<void> _pickRenewalDate() async {
    final now = DateTime.now();
    final current = DateTime.tryParse(_insRenewalCtrl.text.trim()) ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 10),
    );
    if (picked != null) {
      _insRenewalCtrl.text =
          '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final parsedWeight = double.tryParse(_weightCtrl.text.trim());
      final payload = <String, dynamic>{
        'is_altered': _isAltered,
        'latest_weight_lbs': (parsedWeight != null && parsedWeight > 0) ? parsedWeight : null,
        'primary_vet_name': _vetNameCtrl.text.trim(),
        'primary_vet_phone': _vetPhoneCtrl.text.trim(),
        'emergency_vet_info': _emergencyVetCtrl.text.trim(),
        'allergies_meds': _allergiesCtrl.text.trim(),
        'pet_insurance_provider': _insProviderCtrl.text.trim(),
        'pet_insurance_policy_number': _insPolicyCtrl.text.trim(),
        'pet_insurance_phone': _insPhoneCtrl.text.trim(),
        'pet_insurance_renewal_date': _insRenewalCtrl.text.trim(),
        'pet_insurance_notes': _insNotesCtrl.text.trim(),
        'temperament_people': _tempPeople,
        'temperament_children': _tempChildren,
        'temperament_dogs': _tempDogs,
        'temperament_other_animals': _tempAnimals,
        'temperament_handling_flags': _handlingFlags.toList(),
        'temperament_notes': _tempNotesCtrl.text.trim(),
      };
      final saved = await widget.api.updateDogQuickLook(widget.dogId, payload);
      if (mounted) Navigator.of(context).pop(saved);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save Quick Look: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _sectionHeader(IconData icon, String title, Color color) {
    return Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 8),
      child: Row(
        children: [
          Icon(icon, size: 17, color: color),
          const SizedBox(width: 6),
          Text(
            title,
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: color),
          ),
        ],
      ),
    );
  }

  Widget _tempDropdown(String label, String value, List<String> options, ValueChanged<String> onChanged) {
    return DropdownButtonFormField<String>(
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        isDense: true,
      ),
      items: options
          .map((o) => DropdownMenuItem(value: o, child: Text(_pretty(o), overflow: TextOverflow.ellipsis)))
          .toList(),
      onChanged: (v) {
        if (v != null) onChanged(v);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isMale = widget.sex.toUpperCase() == 'M';
    final alteredLabel = isMale ? 'Neutered' : 'Spayed';
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Material(
      color: Colors.white,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: Padding(
        padding: EdgeInsets.fromLTRB(18, 16, 18, 20 + bottomInset),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.85),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.dashboard_customize_outlined, color: Color(0xFF1E3A8A)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Edit Quick Look • ${widget.dogName}',
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const Divider(height: 12),

                _sectionHeader(Icons.monitor_weight_outlined, 'Status & Weight', const Color(0xFF1E3A8A)),
                Row(
                  children: [
                    Expanded(
                      child: SwitchListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(alteredLabel, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                        subtitle: Text(_isAltered ? alteredLabel : 'Intact', style: const TextStyle(fontSize: 11)),
                        value: _isAltered,
                        onChanged: (v) => setState(() => _isAltered = v),
                      ),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 130,
                      child: TextField(
                        controller: _weightCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(
                          labelText: 'Weight (lbs)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),

                _sectionHeader(Icons.local_hospital_outlined, 'Vet, Emergency & Allergies', const Color(0xFFB91C1C)),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _vetNameCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Primary Vet / Clinic',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _vetPhoneCtrl,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(
                          labelText: 'Vet Phone',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _emergencyVetCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Emergency Vet (Name / Phone / Address)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _allergiesCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Allergies & Daily Medications',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),

                _sectionHeader(Icons.shield_outlined, 'Pet Insurance', const Color(0xFF0F766E)),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _insProviderCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Provider',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _insPolicyCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Policy #',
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
                        controller: _insPhoneCtrl,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(
                          labelText: 'Claims Phone',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _insRenewalCtrl,
                        readOnly: true,
                        onTap: _pickRenewalDate,
                        decoration: const InputDecoration(
                          labelText: 'Renewal Date',
                          hintText: 'YYYY-MM-DD',
                          suffixIcon: Icon(Icons.calendar_today, size: 16),
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _insNotesCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Coverage / Deductible Notes',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),

                _sectionHeader(Icons.psychology_outlined, 'Temperament & Handling Safety', const Color(0xFFB45309)),
                Row(
                  children: [
                    Expanded(
                      child: _tempDropdown('People', _tempPeople, _peopleOptions, (v) => setState(() => _tempPeople = v)),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _tempDropdown('Children', _tempChildren, _childrenOptions, (v) => setState(() => _tempChildren = v)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _tempDropdown('Dogs', _tempDogs, _dogsOptions, (v) => setState(() => _tempDogs = v)),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _tempDropdown('Other Animals', _tempAnimals, _animalsOptions, (v) => setState(() => _tempAnimals = v)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text('Handling Flags', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF475569))),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: _handlingFlagOptions.map((flag) {
                    final selected = _handlingFlags.contains(flag);
                    return FilterChip(
                      label: Text(flag, style: const TextStyle(fontSize: 11.5)),
                      selected: selected,
                      onSelected: (on) {
                        setState(() {
                          if (on) {
                            _handlingFlags.add(flag);
                          } else {
                            _handlingFlags.remove(flag);
                          }
                        });
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _tempNotesCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Temperament / Handling Notes',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),

                const SizedBox(height: 16),
                SizedBox(
                  height: 48,
                  child: FilledButton.icon(
                    onPressed: _saving ? null : _save,
                    icon: _saving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.save_outlined),
                    label: Text(_saving ? 'Saving...' : 'Save Quick Look'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
