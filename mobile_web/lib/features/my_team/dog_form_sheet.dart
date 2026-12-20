import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/api_client.dart';

class SportTitleOption {
  final String code;
  final String name;
  final int requiredCount;
  const SportTitleOption(this.code, this.name, this.requiredCount);
}

class DogFormSheet extends StatefulWidget {
  final JsonObj? existingDog;
  final Future<void> Function(JsonObj payload) onSave;
  final Future<void> Function()? onDelete;
  final VoidCallback? onOpenHistory;

  const DogFormSheet({
    super.key,
    this.existingDog,
    required this.onSave,
    this.onDelete,
    this.onOpenHistory,
  });

  @override
  State<DogFormSheet> createState() => _DogFormSheetState();
}

class _DogFormSheetState extends State<DogFormSheet> {
  final _formKey = GlobalKey<FormState>();
  final _imagePicker = ImagePicker();

  late final TextEditingController _callNameCtrl;
  late final TextEditingController _regNameCtrl;
  late final TextEditingController _breedCtrl;
  late final TextEditingController _dobCtrl;
  late final TextEditingController _akcNumCtrl;
  late final TextEditingController _microchipCtrl;
  late final TextEditingController _ofaCtrl;
  late final TextEditingController _photoUrlCtrl;
  late final TextEditingController _socialHandleCtrl;
  late final TextEditingController _instagramCtrl;
  late final TextEditingController _facebookCtrl;
  late final TextEditingController _tiktokCtrl;
  late final TextEditingController _youtubeCtrl;
  late final TextEditingController _websiteCtrl;
  late final TextEditingController _reqCountCtrl;

  bool _dobEstimated = false;
  String _sex = 'F';
  String _sport = 'conformation';
  String _selectedTitleCode = 'CH';
  String _photoDataOrUrl = '';
  Uint8List? _previewBytes;
  String? _photoStatusMsg;
  bool _pickingPhoto = false;
  bool _showSocialLinks = false;
  bool _saving = false;
  String? _error;

  static const List<(String, String)> _sports = [
    ('conformation', 'Conformation'),
    ('agility', 'Agility'),
    ('rally', 'Rally'),
    ('obedience', 'Obedience'),
    ('scent_work', 'Scent Work'),
    ('fast_cat', 'Fast CAT'),
    ('therapy', 'Therapy'),
  ];

  static const Map<String, List<SportTitleOption>> _titlesBySport = {
    'conformation': [
      SportTitleOption('CH', 'Champion', 15),
      SportTitleOption('GCH', 'Grand Champion', 25),
      SportTitleOption('GCHB', 'Grand Champion Bronze', 100),
      SportTitleOption('GCHS', 'Grand Champion Silver', 200),
      SportTitleOption('GCHG', 'Grand Champion Gold', 400),
      SportTitleOption('GCHP', 'Grand Champion Platinum', 800),
    ],
    'agility': [
      SportTitleOption('NA', 'Novice Agility', 3),
      SportTitleOption('OA', 'Open Agility', 3),
      SportTitleOption('AX', 'Agility Excellent', 3),
      SportTitleOption('MX', 'Master Agility Excellent', 10),
      SportTitleOption('MACH', 'Master Agility Champion', 20),
      SportTitleOption('PACH', 'Preferred Agility Champion', 20),
    ],
    'rally': [
      SportTitleOption('RN', 'Rally Novice', 3),
      SportTitleOption('RI', 'Rally Intermediate', 3),
      SportTitleOption('RA', 'Rally Advanced', 3),
      SportTitleOption('RE', 'Rally Excellent', 3),
      SportTitleOption('RM', 'Rally Master', 10),
      SportTitleOption('RACH', 'Rally Champion', 20),
    ],
    'obedience': [
      SportTitleOption('BN', 'Beginner Novice', 3),
      SportTitleOption('CD', 'Companion Dog', 3),
      SportTitleOption('CDX', 'Companion Dog Excellent', 3),
      SportTitleOption('UD', 'Utility Dog', 3),
      SportTitleOption('UDX', 'Utility Dog Excellent', 10),
      SportTitleOption('OTCH', 'Obedience Trial Champion', 100),
    ],
    'scent_work': [
      SportTitleOption('SCN', 'Scent Work Container Novice', 3),
      SportTitleOption('SCA', 'Scent Work Container Advanced', 3),
      SportTitleOption('SCE', 'Scent Work Container Excellent', 3),
      SportTitleOption('SCM', 'Scent Work Container Master', 3),
      SportTitleOption('SIN', 'Scent Work Interior Novice', 3),
      SportTitleOption('SIA', 'Scent Work Interior Advanced', 3),
      SportTitleOption('SIE', 'Scent Work Interior Excellent', 3),
      SportTitleOption('SIM', 'Scent Work Interior Master', 3),
      SportTitleOption('SEN', 'Scent Work Exterior Novice', 3),
      SportTitleOption('SEA', 'Scent Work Exterior Advanced', 3),
      SportTitleOption('SEE', 'Scent Work Exterior Excellent', 3),
      SportTitleOption('SEM', 'Scent Work Exterior Master', 3),
      SportTitleOption('SBN', 'Scent Work Buried Novice', 3),
      SportTitleOption('SBA', 'Scent Work Buried Advanced', 3),
      SportTitleOption('SBE', 'Scent Work Buried Excellent', 3),
      SportTitleOption('SBM', 'Scent Work Buried Master', 3),
      SportTitleOption('SHDN', 'Handler Discrimination Novice', 3),
      SportTitleOption('SHDA', 'Handler Discrimination Advanced', 3),
      SportTitleOption('SHDE', 'Handler Discrimination Excellent', 3),
      SportTitleOption('SHDM', 'Handler Discrimination Master', 3),
      SportTitleOption('SWN', 'Scent Work Novice (Overall)', 12),
      SportTitleOption('SWA', 'Scent Work Advanced (Overall)', 12),
      SportTitleOption('SWE', 'Scent Work Excellent (Overall)', 12),
      SportTitleOption('SWM', 'Scent Work Master (Overall)', 12),
      SportTitleOption('SWD', 'Scent Work Detective', 10),
    ],
    'fast_cat': [
      SportTitleOption('BCAT', 'BCAT (150 Pts)', 150),
      SportTitleOption('DCAT', 'DCAT (500 Pts)', 500),
      SportTitleOption('FCAT', 'FCAT (1,000 Pts)', 1000),
    ],
    'therapy': [
      SportTitleOption('THDN', 'Therapy Dog Novice (10 Visits)', 10),
      SportTitleOption('THD', 'Therapy Dog (50 Visits)', 50),
      SportTitleOption('THDA', 'Therapy Dog Advanced (100 Visits)', 100),
      SportTitleOption('THDX', 'Therapy Dog Excellent (200 Visits)', 200),
      SportTitleOption('THDD', 'Therapy Dog Distinguished (400 Visits)', 400),
    ],
  };

  List<SportTitleOption> get _currentSportOptions =>
      _titlesBySport[_sport] ?? _titlesBySport['conformation']!;

  SportTitleOption get _activeTitleOption {
    final opts = _currentSportOptions;
    for (final o in opts) {
      if (o.code.toUpperCase() == _selectedTitleCode.toUpperCase()) return o;
    }
    return opts.first;
  }

  @override
  void initState() {
    super.initState();
    final d = widget.existingDog;
    _callNameCtrl = TextEditingController(text: (d?['call_name'] ?? '').toString());
    _regNameCtrl = TextEditingController(text: (d?['registered_name'] ?? '').toString());
    _breedCtrl = TextEditingController(text: (d?['breed'] ?? '').toString());
    final rawDob = (d?['date_of_birth'] ?? d?['dateOfBirth'] ?? '').toString();
    _dobCtrl = TextEditingController(text: rawDob.length >= 10 ? rawDob.substring(0, 10) : rawDob);
    _dobEstimated = d?['dob_estimated'] == true || d?['dobEstimated'] == true;
    _akcNumCtrl = TextEditingController(text: (d?['akc_number'] ?? '').toString());
    _microchipCtrl = TextEditingController(text: (d?['microchip_number'] ?? '').toString());
    _ofaCtrl = TextEditingController(text: (d?['ofa_url'] ?? '').toString());

    _photoDataOrUrl = (d?['profile_photo_url'] ?? '').toString();
    if (_photoDataOrUrl.startsWith('data:image')) {
      final commaIdx = _photoDataOrUrl.indexOf(',');
      if (commaIdx != -1) {
        try {
          _previewBytes = base64Decode(_photoDataOrUrl.substring(commaIdx + 1));
        } catch (_) {}
      }
    }
    _photoUrlCtrl = TextEditingController(
      text: _photoDataOrUrl.startsWith('data:image') ? '' : _photoDataOrUrl,
    );

    _socialHandleCtrl = TextEditingController(text: (d?['social_handle'] ?? '').toString());
    final rawSocials = d?['socials'];
    final socialsMap = rawSocials is Map ? rawSocials : {};
    _instagramCtrl = TextEditingController(text: (socialsMap['instagram'] ?? '').toString());
    _facebookCtrl = TextEditingController(text: (socialsMap['facebook'] ?? '').toString());
    _tiktokCtrl = TextEditingController(text: (socialsMap['tiktok'] ?? '').toString());
    _youtubeCtrl = TextEditingController(text: (socialsMap['youtube'] ?? '').toString());
    _websiteCtrl = TextEditingController(text: (socialsMap['website'] ?? '').toString());

    if (_instagramCtrl.text.isNotEmpty ||
        _facebookCtrl.text.isNotEmpty ||
        _tiktokCtrl.text.isNotEmpty ||
        _youtubeCtrl.text.isNotEmpty ||
        _websiteCtrl.text.isNotEmpty) {
      _showSocialLinks = true;
    }

    _sex = (d?['sex'] ?? 'F').toString();
    final initSport = (d?['active_sport'] ?? 'conformation').toString().toLowerCase();
    _sport = _titlesBySport.containsKey(initSport) ? initSport : 'conformation';

    final existingCode = (d?['target_code'] ?? '').toString().toUpperCase();
    final opts = _currentSportOptions;
    final matched = opts.where((o) => o.code == existingCode).toList();
    final chosen = matched.isNotEmpty ? matched.first : opts.first;
    _selectedTitleCode = chosen.code;

    final initReq = (d?['required_count'] as num?)?.toInt() ?? chosen.requiredCount;
    _reqCountCtrl = TextEditingController(text: initReq.toString());
  }

  @override
  void dispose() {
    _callNameCtrl.dispose();
    _regNameCtrl.dispose();
    _breedCtrl.dispose();
    _dobCtrl.dispose();
    _akcNumCtrl.dispose();
    _microchipCtrl.dispose();
    _ofaCtrl.dispose();
    _photoUrlCtrl.dispose();
    _socialHandleCtrl.dispose();
    _instagramCtrl.dispose();
    _facebookCtrl.dispose();
    _tiktokCtrl.dispose();
    _youtubeCtrl.dispose();
    _websiteCtrl.dispose();
    _reqCountCtrl.dispose();
    super.dispose();
  }

  String? _lifeStageFromDobText(String raw) {
    final parsed = DateTime.tryParse(raw.trim());
    if (parsed == null) return null;
    final now = DateTime.now();
    int months = (now.year - parsed.year) * 12 + (now.month - parsed.month);
    if (now.day < parsed.day) months -= 1;
    if (months < 0) months = 0;
    final years = months / 12.0;
    if (months <= 12) return 'Puppy (0-12 mo)';
    if (years < 8.0) return 'Adult (1-8 yrs)';
    return 'Senior (8+ yrs)';
  }

  Future<void> _pickDob() async {
    final now = DateTime.now();
    final parsed = DateTime.tryParse(_dobCtrl.text.trim());
    final initial = (parsed != null && !parsed.isAfter(now))
        ? parsed
        : DateTime(now.year - 2, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000, 1, 1),
      lastDate: now,
    );
    if (picked != null && mounted) {
      final mm = picked.month.toString().padLeft(2, '0');
      final dd = picked.day.toString().padLeft(2, '0');
      setState(() {
        _dobCtrl.text = '${picked.year}-$mm-$dd';
      });
    }
  }

  Future<(Uint8List, String)> _optimizeAvatarBytes(Uint8List rawBytes, String fileName) async {
    if (rawBytes.lengthInBytes <= 600 * 1024) {
      final lower = fileName.toLowerCase();
      final mime = lower.endsWith('.png')
          ? 'image/png'
          : (lower.endsWith('.webp') ? 'image/webp' : 'image/jpeg');
      return (rawBytes, mime);
    }
    try {
      final codec = await ui.instantiateImageCodec(rawBytes, targetWidth: 420);
      final frame = await codec.getNextFrame();
      final byteData = await frame.image.toByteData(format: ui.ImageByteFormat.png);
      frame.image.dispose();
      if (byteData != null) {
        return (byteData.buffer.asUint8List(), 'image/png');
      }
    } catch (_) {}
    return (rawBytes, 'image/jpeg');
  }

  Future<void> _pickDogPhoto() async {
    setState(() {
      _pickingPhoto = true;
      _error = null;
      _photoStatusMsg = null;
    });
    try {
      final XFile? picked = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 720,
        maxHeight: 720,
        imageQuality: 82,
      );
      if (picked == null) return;

      final rawBytes = await picked.readAsBytes();
      if (rawBytes.isEmpty) {
        setState(() => _error = 'Selected image file was empty.');
        return;
      }

      final (optimizedBytes, mime) = await _optimizeAvatarBytes(rawBytes, picked.name);
      final dataUri = 'data:$mime;base64,${base64Encode(optimizedBytes)}';

      if (mounted) {
        setState(() {
          _previewBytes = optimizedBytes;
          _photoDataOrUrl = dataUri;
          _photoUrlCtrl.clear();
          _photoStatusMsg = 'Photo loaded (${(optimizedBytes.lengthInBytes / 1024).ceil()} KB) - click Save Changes below!';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Could not load image: $e');
      }
    } finally {
      if (mounted) setState(() => _pickingPhoto = false);
    }
  }

  Widget _buildPhotoAvatarPreview() {
    ImageProvider? provider;
    if (_previewBytes != null) {
      provider = MemoryImage(_previewBytes!);
    } else if (_photoDataOrUrl.startsWith('http')) {
      provider = NetworkImage(_photoDataOrUrl);
    }

    return Row(
      children: [
        CircleAvatar(
          radius: 34,
          backgroundColor: const Color(0xFF1E3A8A),
          backgroundImage: provider,
          child: provider == null
              ? Text(
                  _callNameCtrl.text.trim().isNotEmpty
                      ? _callNameCtrl.text.trim()[0].toUpperCase()
                      : 'D',
                  style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold),
                )
              : null,
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: _pickingPhoto ? null : _pickDogPhoto,
                    icon: _pickingPhoto
                        ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.add_a_photo_outlined, size: 16),
                    label: Text(
                      _pickingPhoto
                          ? 'Loading Photo...'
                          : (_photoDataOrUrl.isEmpty ? 'Upload Dog Photo' : 'Change Photo'),
                    ),
                  ),
                  if (_photoDataOrUrl.isNotEmpty)
                    TextButton(
                      onPressed: () => setState(() {
                        _previewBytes = null;
                        _photoDataOrUrl = '';
                        _photoStatusMsg = null;
                        _photoUrlCtrl.clear();
                      }),
                      child: const Text('Remove'),
                    ),
                ],
              ),
              if (_photoStatusMsg != null) ...[
                const SizedBox(height: 4),
                Text(
                  _photoStatusMsg!,
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF059669)),
                ),
              ],
              const SizedBox(height: 6),
              TextField(
                controller: _photoUrlCtrl,
                onChanged: (v) => setState(() {
                  _previewBytes = null;
                  _photoStatusMsg = null;
                  _photoDataOrUrl = v.trim();
                }),
                decoration: const InputDecoration(
                  labelText: 'Or paste direct image URL (https://...)',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });

    final chosenTitle = _activeTitleOption;
    final socials = <String, String>{
      if (_instagramCtrl.text.trim().isNotEmpty) 'instagram': _instagramCtrl.text.trim(),
      if (_facebookCtrl.text.trim().isNotEmpty) 'facebook': _facebookCtrl.text.trim(),
      if (_tiktokCtrl.text.trim().isNotEmpty) 'tiktok': _tiktokCtrl.text.trim(),
      if (_youtubeCtrl.text.trim().isNotEmpty) 'youtube': _youtubeCtrl.text.trim(),
      if (_websiteCtrl.text.trim().isNotEmpty) 'website': _websiteCtrl.text.trim(),
    };

    try {
      await widget.onSave({
        'call_name': _callNameCtrl.text.trim(),
        'registered_name': _regNameCtrl.text.trim(),
        'breed': _breedCtrl.text.trim(),
        'date_of_birth': _dobCtrl.text.trim(),
        'dob_estimated': _dobEstimated,
        'sex': _sex,
        'akc_number': _akcNumCtrl.text.trim(),
        'microchip_number': _microchipCtrl.text.trim(),
        'ofa_url': _ofaCtrl.text.trim(),
        'social_handle': _socialHandleCtrl.text.trim(),
        'profile_photo_url': _photoDataOrUrl,
        'socials': socials,
        'active_sport': _sport,
        'target_code': chosenTitle.code,
        'target_name': chosenTitle.name,
        'required_count': int.tryParse(_reqCountCtrl.text.trim()) ?? chosenTitle.requiredCount,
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
    final sportOptions = _currentSportOptions;
    final activeOpt = _activeTitleOption;
    final stageLabel = _lifeStageFromDobText(_dobCtrl.text);
    final helper = stageLabel != null
        ? 'Life Stage: $stageLabel${_dobEstimated ? " \u2022 Estimated DOB" : ""}'
        : (_dobEstimated ? 'Approximate birth date (rescue / Canine Partners)' : 'Required - tap to select birth date');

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
              const SizedBox(height: 8),

              _buildPhotoAvatarPreview(),
              const SizedBox(height: 14),

              TextFormField(
                controller: _callNameCtrl,
                onChanged: (_) => setState(() {}),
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
                      key: ValueKey('sex_$_sex'),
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
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _dobCtrl,
                      readOnly: true,
                      onTap: _pickDob,
                      decoration: InputDecoration(
                        labelText: _dobEstimated ? 'Approx. Date of Birth *' : 'Date of Birth * (YYYY-MM-DD)',
                        helperText: helper,
                        border: const OutlineInputBorder(),
                        isDense: true,
                        suffixIcon: IconButton(
                          tooltip: 'Pick Date of Birth',
                          icon: const Icon(Icons.calendar_today, size: 18),
                          onPressed: _pickDob,
                        ),
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty || DateTime.tryParse(v.trim()) == null)
                          ? 'Date of birth is required'
                          : null,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => setState(() => _dobEstimated = !_dobEstimated),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: _dobEstimated ? const Color(0xFFEFF6FF) : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: _dobEstimated ? const Color(0xFF1E3A8A) : const Color(0xFFCBD5E1),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 20,
                              height: 20,
                              child: Checkbox(
                                value: _dobEstimated,
                                visualDensity: VisualDensity.compact,
                                onChanged: (val) => setState(() => _dobEstimated = val ?? false),
                              ),
                            ),
                            const SizedBox(width: 6),
                            const Text(
                              'Estimated',
                              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                      ),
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
                      controller: _socialHandleCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Display @Handle',
                        hintText: '@PrinceCharmingGolden',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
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

              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  children: [
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.share_outlined, size: 18, color: Color(0xFF1E3A8A)),
                      title: const Text(
                        'Link Dog Social Media Accounts',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                      ),
                      subtitle: const Text(
                        'Instagram, Facebook, TikTok, YouTube & Website',
                        style: TextStyle(fontSize: 11),
                      ),
                      trailing: Icon(_showSocialLinks ? Icons.expand_less : Icons.expand_more),
                      onTap: () => setState(() => _showSocialLinks = !_showSocialLinks),
                    ),
                    if (_showSocialLinks)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                        child: Column(
                          children: [
                            TextFormField(
                              controller: _instagramCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Instagram URL or @username',
                                prefixIcon: Icon(Icons.camera_alt_outlined, size: 18),
                                border: OutlineInputBorder(),
                                isDense: true,
                              ),
                            ),
                            const SizedBox(height: 8),
                            TextFormField(
                              controller: _facebookCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Facebook Page URL',
                                prefixIcon: Icon(Icons.facebook, size: 18),
                                border: OutlineInputBorder(),
                                isDense: true,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: TextFormField(
                                    controller: _tiktokCtrl,
                                    decoration: const InputDecoration(
                                      labelText: 'TikTok URL / @handle',
                                      prefixIcon: Icon(Icons.music_note_outlined, size: 18),
                                      border: OutlineInputBorder(),
                                      isDense: true,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: TextFormField(
                                    controller: _youtubeCtrl,
                                    decoration: const InputDecoration(
                                      labelText: 'YouTube Channel URL',
                                      prefixIcon: Icon(Icons.smart_display_outlined, size: 18),
                                      border: OutlineInputBorder(),
                                      isDense: true,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            TextFormField(
                              controller: _websiteCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Dog / Pedigree Website (e.g. K9-Data URL)',
                                prefixIcon: Icon(Icons.language, size: 18),
                                border: OutlineInputBorder(),
                                isDense: true,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),

              const SizedBox(height: 14),
              const Text('Primary Sport & Active Title Goal', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                key: ValueKey('sport_$_sport'),
                initialValue: _sport,
                decoration: const InputDecoration(labelText: 'Primary Sport', border: OutlineInputBorder(), isDense: true),
                items: _sports.map((s) => DropdownMenuItem(value: s.$1, child: Text(s.$2))).toList(),
                onChanged: (v) {
                  if (v == null) return;
                  setState(() {
                    _sport = v;
                    final firstOpt = _currentSportOptions.first;
                    _selectedTitleCode = firstOpt.code;
                    _reqCountCtrl.text = firstOpt.requiredCount.toString();
                  });
                },
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: DropdownButtonFormField<String>(
                      key: ValueKey('code_${_sport}_${activeOpt.code}'),
                      initialValue: activeOpt.code,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Title Code', border: OutlineInputBorder(), isDense: true),
                      items: sportOptions
                          .map((o) => DropdownMenuItem(value: o.code, child: Text(o.code)))
                          .toList(),
                      onChanged: (code) {
                        if (code == null) return;
                        final match = sportOptions.firstWhere((o) => o.code == code);
                        setState(() {
                          _selectedTitleCode = match.code;
                          _reqCountCtrl.text = match.requiredCount.toString();
                        });
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 4,
                    child: DropdownButtonFormField<String>(
                      key: ValueKey('name_${_sport}_${activeOpt.code}'),
                      initialValue: activeOpt.code,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Title Name', border: OutlineInputBorder(), isDense: true),
                      items: sportOptions
                          .map((o) => DropdownMenuItem(
                                value: o.code,
                                child: Text(o.name, overflow: TextOverflow.ellipsis),
                              ))
                          .toList(),
                      onChanged: (code) {
                        if (code == null) return;
                        final match = sportOptions.firstWhere((o) => o.code == code);
                        setState(() {
                          _selectedTitleCode = match.code;
                          _reqCountCtrl.text = match.requiredCount.toString();
                        });
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 82,
                    child: TextFormField(
                      controller: _reqCountCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Pts/Legs', border: OutlineInputBorder(), isDense: true),
                    ),
                  ),
                ],
              ),

              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(_error!, style: TextStyle(color: Colors.red.shade700, fontSize: 12, fontWeight: FontWeight.w600)),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _saving ? null : _submit,
                child: _saving
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : Text(isEdit ? 'Save Changes' : 'Add Dog to My Team'),
              ),
              if (isEdit && widget.onOpenHistory != null) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: widget.onOpenHistory,
                  icon: const Icon(Icons.history, size: 18),
                  label: const Text('View Change History'),
                ),
              ],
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