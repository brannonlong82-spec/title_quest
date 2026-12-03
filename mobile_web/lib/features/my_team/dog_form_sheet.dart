import 'package:flutter/material.dart';
import '../../core/api_client.dart';

class DogFormSheet extends StatefulWidget {
  final JsonObj? existingDog;
  final Future<void> Function(JsonObj payload) onSave;
  final Future<void> Function()? onDelete;

  const DogFormSheet({
    super.key,
    this.existingDog,
    required this.onSave,
    this.onDelete,
  });

  @override
  State<DogFormSheet> createState() => _DogFormSheetState();
}

class _DogFormSheetState extends State<DogFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _callNameCtrl;
  late final TextEditingController _regNameCtrl;
  late final TextEditingController _breedCtrl;
  late final TextEditingController _akcNumCtrl;
  late final TextEditingController _microchipCtrl;
  late final TextEditingController _ofaCtrl;
  late final TextEditingController _socialCtrl;
  late final TextEditingController _targetCodeCtrl;
  late final TextEditingController _targetNameCtrl;
  late final TextEditingController _reqCountCtrl;

  String _sex = 'F';
  String _sport = 'conformation';
  bool _saving = false;
  String? _error;

  static const _sports = [
    ('conformation', 'Conformation'),
    ('agility', 'Agility'),
    ('rally', 'Rally'),
    ('obedience', 'Obedience'),
    ('scent_work', 'Scent Work'),
    ('fast_cat', 'Fast CAT'),
    ('therapy', 'Therapy'),
  ];

  static const _goalPresets = {
    'conformation': ('CH', 'Champion', 15),
    'agility': ('OA', 'Open Agility', 3),
    'rally': ('RE', 'Rally Excellent', 3),
    'obedience': ('CD', 'Companion Dog', 3),
    'scent_work': ('SWN', 'Scent Work Novice', 3),
    'fast_cat': ('BCAT', 'BCAT (150 pts)', 150),
    'therapy': ('THD', 'Therapy Dog (50 visits)', 50),
  };

  @override
  void initState() {
    super.initState();
    final d = widget.existingDog;
    _callNameCtrl = TextEditingController(text: (d?['call_name'] ?? '').toString());
    _regNameCtrl = TextEditingController(text: (d?['registered_name'] ?? '').toString());
    _breedCtrl = TextEditingController(text: (d?['breed'] ?? '').toString());
    _akcNumCtrl = TextEditingController(text: (d?['akc_number'] ?? '').toString());
    _microchipCtrl = TextEditingController(text: (d?['microchip_number'] ?? '').toString());
    _ofaCtrl = TextEditingController(text: (d?['ofa_url'] ?? '').toString());
    _socialCtrl = TextEditingController(text: (d?['social_handle'] ?? '').toString());
    _sex = (d?['sex'] ?? 'F').toString();
    _sport = (d?['active_sport'] ?? 'conformation').toString();
    _targetCodeCtrl = TextEditingController(text: (d?['target_code'] ?? 'CH').toString());
    _targetNameCtrl = TextEditingController(text: (d?['target_name'] ?? 'Champion').toString());
    _reqCountCtrl = TextEditingController(text: (d?['required_count'] ?? 15).toString());
  }

  @override
  void dispose() {
    _callNameCtrl.dispose();
    _regNameCtrl.dispose();
    _breedCtrl.dispose();
    _akcNumCtrl.dispose();
    _microchipCtrl.dispose();
    _ofaCtrl.dispose();
    _socialCtrl.dispose();
    _targetCodeCtrl.dispose();
    _targetNameCtrl.dispose();
    _reqCountCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSave({
        'call_name': _callNameCtrl.text.trim(),
        'registered_name': _regNameCtrl.text.trim(),
        'breed': _breedCtrl.text.trim(),
        'sex': _sex,
        'akc_number': _akcNumCtrl.text.trim(),
        'microchip_number': _microchipCtrl.text.trim(),
        'ofa_url': _ofaCtrl.text.trim(),
        'social_handle': _socialCtrl.text.trim(),
        'active_sport': _sport,
        'target_code': _targetCodeCtrl.text.trim().toUpperCase(),
        'target_name': _targetNameCtrl.text.trim(),
        'required_count': int.tryParse(_reqCountCtrl.text.trim()) ?? 3,
      });
      if (mounted) Navigator.pop(context);
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _confirmDelete() async {
    if (widget.onDelete == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete ${_callNameCtrl.text.trim()}?'),
        content: const Text(
          'This will permanently remove this dog and all of their logged shows from your account.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete Dog'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onDelete!();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existingDog != null;
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    isEdit ? 'Edit Dog Profile' : 'Add New Dog',
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _callNameCtrl,
                decoration: const InputDecoration(labelText: 'Call Name *', border: OutlineInputBorder(), isDense: true),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Call name is required' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _regNameCtrl,
                decoration: const InputDecoration(labelText: 'AKC Registered Name', border: OutlineInputBorder(), isDense: true),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextFormField(
                      controller: _breedCtrl,
                      decoration: const InputDecoration(labelText: 'Breed', border: OutlineInputBorder(), isDense: true),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<String>(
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
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _akcNumCtrl,
                      decoration: const InputDecoration(labelText: 'AKC Reg #', border: OutlineInputBorder(), isDense: true),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _microchipCtrl,
                      decoration: const InputDecoration(labelText: 'Microchip #', border: OutlineInputBorder(), isDense: true),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _socialCtrl,
                      decoration: const InputDecoration(labelText: 'Social Handle (@...)', border: OutlineInputBorder(), isDense: true),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _ofaCtrl,
                      decoration: const InputDecoration(labelText: 'OFA URL', border: OutlineInputBorder(), isDense: true),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              const Text('Active Title Goal', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _sport,
                decoration: const InputDecoration(labelText: 'Primary Sport', border: OutlineInputBorder(), isDense: true),
                items: _sports.map((s) => DropdownMenuItem(value: s.$1, child: Text(s.$2))).toList(),
                onChanged: (v) {
                  if (v == null) return;
                  setState(() {
                    _sport = v;
                    final preset = _goalPresets[v];
                    if (preset != null) {
                      _targetCodeCtrl.text = preset.$1;
                      _targetNameCtrl.text = preset.$2;
                      _reqCountCtrl.text = preset.$3.toString();
                    }
                  });
                },
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _targetCodeCtrl,
                      decoration: const InputDecoration(labelText: 'Title Code (e.g. CH)', border: OutlineInputBorder(), isDense: true),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: TextFormField(
                      controller: _targetNameCtrl,
                      decoration: const InputDecoration(labelText: 'Title Name', border: OutlineInputBorder(), isDense: true),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextFormField(
                      controller: _reqCountCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Pts / Legs', border: OutlineInputBorder(), isDense: true),
                    ),
                  ),
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(_error!, style: TextStyle(color: Colors.red.shade700, fontSize: 12)),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _saving ? null : _submit,
                child: _saving
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : Text(isEdit ? 'Save Changes' : 'Add Dog to My Team'),
              ),
              if (isEdit && widget.onDelete != null) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.red.shade700),
                  onPressed: _saving ? null : _confirmDelete,
                  icon: const Icon(Icons.delete_outline, size: 18),
                  label: const Text('Delete Dog'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}