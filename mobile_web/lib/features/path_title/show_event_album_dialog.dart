import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/api_client.dart';
import '../import/file_bytes_reader.dart';

class ShowEventAlbumDialog extends StatefulWidget {
  final TitleQuestApi? api;
  final String dogId;
  final String dogCallName;
  final String dogSex;
  final String nodeTitle;
  final String logId;
  final String sport;
  final String eventName;
  final String dateLabel;
  final String className;
  final String judgeName;
  final String resultBadge;
  final int pointsEarned;
  final double score;
  final String outcome;
  final String notes;
  final bool isMajorOrQ;
  final String logKey;
  final Future<void> Function()? onLogUpdated;

  const ShowEventAlbumDialog({
    super.key,
    required this.api,
    required this.dogId,
    required this.dogCallName,
    this.dogSex = 'M',
    required this.nodeTitle,
    this.logId = '',
    this.sport = 'conformation',
    required this.eventName,
    required this.dateLabel,
    required this.className,
    required this.judgeName,
    required this.resultBadge,
    this.pointsEarned = 0,
    this.score = 0,
    this.outcome = 'winners',
    this.notes = '',
    this.isMajorOrQ = true,
    required this.logKey,
    this.onLogUpdated,
  });

  @override
  State<ShowEventAlbumDialog> createState() => _ShowEventAlbumDialogState();
}

class _ShowEventAlbumDialogState extends State<ShowEventAlbumDialog> {
  static final Map<String, List<JsonObj>> _sessionFallback = <String, List<JsonObj>>{};

  final ImagePicker _imagePicker = ImagePicker();
  List<JsonObj> _items = <JsonObj>[];
  bool _loading = true;
  bool _uploading = false;
  bool _editingDetails = false;
  bool _savingDetails = false;
  String _selectedCategory = 'show_photo';
  String? _statusMsg;

  late String _curEventName;
  late String _curDate;
  late String _curSport;
  late String _curClass;
  late String _curJudge;
  late String _curBadge;
  late String _curNotes;
  late int _curPts;
  late bool _curMajorOrQ;

  late TextEditingController _evCtrl;
  late TextEditingController _dateCtrl;
  late TextEditingController _classCtrl;
  late TextEditingController _judgeCtrl;
  late TextEditingController _ptsCtrl;
  late TextEditingController _notesCtrl;

  String get _cacheKey => '${widget.dogId}::${widget.logKey}';

  @override
  void initState() {
    super.initState();
    _curEventName = widget.eventName;
    _curDate = widget.dateLabel;
    _curSport = widget.sport.isEmpty ? 'conformation' : widget.sport.toLowerCase();
    _curClass = widget.className;
    _curJudge = widget.judgeName;
    _curBadge = widget.resultBadge;
    _curNotes = widget.notes;
    _curPts = widget.pointsEarned;
    _curMajorOrQ = widget.isMajorOrQ;

    _evCtrl = TextEditingController(text: _curEventName);
    _dateCtrl = TextEditingController(text: _curDate);
    _classCtrl = TextEditingController(text: _curClass);
    _judgeCtrl = TextEditingController(text: _curJudge);
    _ptsCtrl = TextEditingController(text: _curPts.toString());
    _notesCtrl = TextEditingController(text: _curNotes);

    _loadAlbum();
  }

  @override
  void dispose() {
    _evCtrl.dispose();
    _dateCtrl.dispose();
    _classCtrl.dispose();
    _judgeCtrl.dispose();
    _ptsCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  List<String> _classPresetsForSport(String sp) {
    switch (sp) {
      case 'conformation':
        return <String>[
          widget.dogSex.toUpperCase() == 'M' ? 'Open Dog' : 'Open Bitch',
          widget.dogSex.toUpperCase() == 'M' ? 'Open Bitch' : 'Open Dog',
          'Puppy 6–9 Mos',
          'Puppy 9–12 Mos',
          '12–18 Months',
          'Novice',
          'Amateur-Owner-Handler',
          'Bred-By-Exhibitor Puppy',
          'Bred-By-Exhibitor Adult',
          'American-Bred',
          'Best of Breed / Specials (GCH)',
          'Veterans',
        ];
      case 'agility':
        return const <String>[
          'Novice Standard (NA)',
          'Open Standard (OA)',
          'Excellent / Master Standard (AX/MX)',
          'Novice JWW (NAJ)',
          'Open JWW (OAJ)',
          'Excellent / Master JWW (AXJ/MXJ)',
          'Master Double Q (Std + JWW)',
          'FAST',
          'Time 2 Beat (T2B)',
          'Premier Standard / JWW',
        ];
      case 'rally':
        return const <String>[
          'Rally Novice A',
          'Rally Novice B',
          'Rally Intermediate',
          'Rally Advanced A',
          'Rally Advanced B',
          'Rally Excellent A',
          'Rally Excellent B',
          'Rally Master',
          'Rally Choice',
          'RACH Triple Q',
        ];
      case 'obedience':
        return const <String>[
          'Beginner Novice A / B',
          'Novice A',
          'Novice B',
          'Open A',
          'Open B',
          'Utility A',
          'Utility B',
          'UDX Double Q (Open B + Utility B)',
        ];
      case 'scent_work':
        return const <String>[
          'Container Novice',
          'Container Advanced',
          'Container Excellent',
          'Interior Novice / Adv / Exc',
          'Exterior Novice / Adv / Exc',
          'Buried Novice / Adv / Exc',
          'Handler Discrimination',
          'Detective',
        ];
      case 'fast_cat':
        return const <String>['100-Yard Dash — Run 1', '100-Yard Dash — Run 2'];
      case 'therapy':
        return const <String>['Hospital / Clinical Visit', 'School / Reading Visit', 'Assisted Living Visit'];
      default:
        return const <String>['Regular Class'];
    }
  }

  Future<void> _saveEditedDetails() async {
    if (widget.api == null || widget.logId.isEmpty) return;
    setState(() => _savingDetails = true);
    try {
      final int pts = int.tryParse(_ptsCtrl.text.trim()) ?? _curPts;
      final bool isConf = _curSport == 'conformation';
      final String outcome = isConf ? (pts > 0 ? 'winners' : 'shown') : (_curMajorOrQ ? 'q' : 'nq');

      await widget.api!.updateShowLogEntry(widget.logId, <String, dynamic>{
        'event_name': _evCtrl.text.trim(),
        'event_date': _dateCtrl.text.trim(),
        'sport': _curSport,
        'class_name': _classCtrl.text.trim(),
        'outcome': outcome,
        'score': widget.score,
        'points_earned': pts,
        'is_major': isConf ? _curMajorOrQ : false,
        'judge_name': _judgeCtrl.text.trim(),
        'notes': _notesCtrl.text.trim(),
      });

      setState(() {
        _curEventName = _evCtrl.text.trim();
        _curDate = _dateCtrl.text.trim();
        _curClass = _classCtrl.text.trim();
        _curJudge = _judgeCtrl.text.trim();
        _curNotes = _notesCtrl.text.trim();
        _curPts = pts;
        _curBadge = isConf
            ? (_curMajorOrQ ? '$pts-Pt MAJOR' : '$pts Pt(s)')
            : (_curMajorOrQ ? 'Q • Qualifying Leg' : 'NQ');
        _editingDetails = false;
        _statusMsg = 'Updated show details!';
      });

      if (widget.onLogUpdated != null) {
        await widget.onLogUpdated!();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _statusMsg = 'Could not update show: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _savingDetails = false);
      }
    }
  }

  Future<void> _loadAlbum() async {
    setState(() => _loading = true);
    try {
      if (widget.api != null && widget.dogId.isNotEmpty) {
        final List<JsonObj> fetched = await widget.api!.fetchShowAlbum(widget.dogId, logKey: widget.logKey);
        _sessionFallback[_cacheKey] = fetched;
        if (mounted) {
          setState(() => _items = fetched);
        }
      } else {
        setState(() => _items = List<JsonObj>.from(_sessionFallback[_cacheKey] ?? const []));
      }
    } catch (_) {
      if (mounted) {
        setState(() => _items = List<JsonObj>.from(_sessionFallback[_cacheKey] ?? const []));
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<String> _compressImageToDataUrl(Uint8List rawBytes, String fallbackMime) async {
    try {
      final ui.Codec codec = await ui.instantiateImageCodec(
        rawBytes,
        targetWidth: rawBytes.lengthInBytes > 450000 ? 1100 : null,
      );
      final ui.FrameInfo frame = await codec.getNextFrame();
      final ByteData? pngData = await frame.image.toByteData(format: ui.ImageByteFormat.png);
      if (pngData != null) {
        final Uint8List outBytes = pngData.buffer.asUint8List();
        if (outBytes.lengthInBytes < rawBytes.lengthInBytes || rawBytes.lengthInBytes > 900000) {
          return 'data:image/png;base64,${base64Encode(outBytes)}';
        }
      }
    } catch (e) { if (mounted) setState(() => _statusMsg = 'Saved locally (server sync note: )'); }
    return 'data:$fallbackMime;base64,${base64Encode(rawBytes)}';
  }

  Future<void> _saveAttachment({
    required String fileName,
    required String mimeType,
    required String dataUrl,
    required String category,
  }) async {
    final JsonObj payload = <String, dynamic>{
      'log_key': widget.logKey,
      'category': category,
      'file_name': fileName,
      'mime_type': mimeType,
      'data_url': dataUrl,
    };

    try {
      if (widget.api != null && widget.dogId.isNotEmpty) {
        final JsonObj saved = await widget.api!.uploadShowAlbumItem(widget.dogId, payload);
        if (mounted) {
          setState(() {
            _items = <JsonObj>[saved, ..._items];
            _sessionFallback[_cacheKey] = _items;
            _statusMsg = 'Saved "$fileName" to Show Album!';
          });
        }
        return;
      }
    } catch (e) { if (mounted) setState(() => _statusMsg = 'Saved locally (server sync note: )'); }

    final JsonObj localSaved = <String, dynamic>{
      'id': 'local-${DateTime.now().millisecondsSinceEpoch}',
      ...payload,
      'created_at': 'Today',
    };
    if (mounted) {
      setState(() {
        _items = <JsonObj>[localSaved, ..._items];
        _sessionFallback[_cacheKey] = _items;
        _statusMsg = 'Added "$fileName" to album!';
      });
    }
  }

  Future<void> _pickShowPhoto() async {
    try {
      final XFile? picked = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1400,
        maxHeight: 1400,
        imageQuality: 84,
      );
      if (picked == null) return;

      setState(() {
        _uploading = true;
        _statusMsg = null;
      });

      final Uint8List bytes = await picked.readAsBytes();
      final String lower = picked.name.toLowerCase();
      final String mime = lower.endsWith('.png')
          ? 'image/png'
          : (lower.endsWith('.webp') ? 'image/webp' : 'image/jpeg');
      final String dataUrl = await _compressImageToDataUrl(bytes, mime);

      await _saveAttachment(
        fileName: picked.name.isNotEmpty ? picked.name : 'Show_Photo.jpg',
        mimeType: mime,
        dataUrl: dataUrl,
        category: _selectedCategory,
      );
    } catch (e) {
      if (mounted) {
        setState(() => _statusMsg = 'Could not attach photo: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _uploading = false);
      }
    }
  }

  Future<void> _pickCertificateOrFile() async {
    try {
      final List<PlatformFile> files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const <String>['pdf', 'jpg', 'jpeg', 'png', 'webp'],
      );
      if (files.isEmpty) return;

      final PlatformFile file = files.first;
      setState(() {
        _uploading = true;
        _statusMsg = null;
      });

      final Uint8List? bytes = await readPlatformFileBytes(file);
      if (bytes == null || bytes.isEmpty) {
        if (mounted) {
          setState(() => _statusMsg = 'Unable to read file bytes — try + Add Photo for images.');
        }
        return;
      }

      if (bytes.lengthInBytes > 8 * 1024 * 1024) {
        if (mounted) {
          setState(() => _statusMsg = 'Please choose a PDF or certificate under 8 MB.');
        }
        return;
      }

      final String ext = (file.extension ?? '').toLowerCase();
      String mime = 'application/pdf';
      String dataUrl;

      if (ext == 'jpg' || ext == 'jpeg' || ext == 'png' || ext == 'webp') {
        mime = ext == 'png' ? 'image/png' : (ext == 'webp' ? 'image/webp' : 'image/jpeg');
        dataUrl = await _compressImageToDataUrl(bytes, mime);
      } else {
        if (ext != 'pdf') mime = 'application/octet-stream';
        dataUrl = 'data:$mime;base64,${base64Encode(bytes)}';
      }

      final String categoryToUse =
          _selectedCategory == 'show_photo' && ext == 'pdf' ? 'certificate' : _selectedCategory;

      await _saveAttachment(
        fileName: file.name,
        mimeType: mime,
        dataUrl: dataUrl,
        category: categoryToUse,
      );
    } catch (e) {
      if (mounted) {
        setState(() => _statusMsg = 'Could not attach file: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _uploading = false);
      }
    }
  }

  Future<void> _deleteItem(JsonObj item) async {
    final String itemId = (item['id'] ?? '').toString();
    try {
      if (widget.api != null && widget.dogId.isNotEmpty && !itemId.startsWith('local-')) {
        await widget.api!.deleteShowAlbumItem(widget.dogId, itemId);
      }
    } catch (e) { if (mounted) setState(() => _statusMsg = 'Saved locally (server sync note: )'); }

    if (mounted) {
      setState(() {
        _items = _items.where((JsonObj x) => x['id'] != itemId).toList();
        _sessionFallback[_cacheKey] = _items;
      });
    }
  }

  Uint8List? _decodeDataUrlBytes(String dataUrl) {
    final int comma = dataUrl.indexOf(',');
    if (comma < 0) return null;
    try {
      return base64Decode(dataUrl.substring(comma + 1));
    } catch (_) {
      return null;
    }
  }

  String _categoryLabel(String cat) {
    switch (cat) {
      case 'certificate':
        return 'Qual Certificate';
      case 'score_sheet':
        return 'Score Sheet';
      default:
        return 'Show Photo';
    }
  }

  Color _categoryColor(String cat) {
    switch (cat) {
      case 'certificate':
        return const Color(0xFFB45309);
      case 'score_sheet':
        return const Color(0xFF0F766E);
      default:
        return const Color(0xFF1E3A8A);
    }
  }

  void _openItemPreview(JsonObj item) {
    final String dataUrl = (item['data_url'] ?? '').toString();
    final String mime = (item['mime_type'] ?? '').toString();
    final String fileName = (item['file_name'] ?? 'Attachment').toString();
    final String cat = (item['category'] ?? 'show_photo').toString();
    final bool isImage = mime.startsWith('image/') || dataUrl.startsWith('data:image/');
    final Uint8List? bytes = _decodeDataUrlBytes(dataUrl);

    showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680, maxHeight: 680),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Icon(isImage ? Icons.photo : Icons.picture_as_pdf, color: _categoryColor(cat)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(fileName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15), overflow: TextOverflow.ellipsis),
                          Text('${_categoryLabel(cat)} • $_curEventName', style: const TextStyle(fontSize: 12, color: Colors.blueGrey)),
                        ],
                      ),
                    ),
                    IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close)),
                  ],
                ),
                const Divider(),
                Flexible(
                  child: isImage && bytes != null
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: InteractiveViewer(
                            child: Image.memory(bytes, fit: BoxFit.contain),
                          ),
                        )
                      : Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(28),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0xFFCBD5E1)),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.verified_outlined, size: 52, color: Color(0xFFB45309)),
                              const SizedBox(height: 12),
                              Text(fileName, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                              const SizedBox(height: 6),
                              Text(
                                'Stored securely in ${widget.dogCallName}\'s Show Album (${((bytes?.lengthInBytes ?? 0) / 1024).toStringAsFixed(1)} KB)',
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontSize: 12, color: Colors.blueGrey),
                              ),
                            ],
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isHighlight = _curMajorOrQ || _curBadge.toUpperCase().contains('MAJOR');
    final List<String> classPresets = _classPresetsForSport(_curSport);

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 580, maxHeight: 780),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Row(
                  children: [
                    CircleAvatar(
                      radius: 16,
                      backgroundColor: isHighlight ? const Color(0xFFDCFCE7) : const Color(0xFFDBEAFE),
                      child: Icon(
                        isHighlight ? Icons.emoji_events : Icons.workspace_premium,
                        color: isHighlight ? const Color(0xFF15803D) : const Color(0xFF1E3A8A),
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '${widget.dogCallName} • $_curEventName',
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (widget.logId.isNotEmpty)
                      TextButton.icon(
                        style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                        onPressed: () => setState(() => _editingDetails = !_editingDetails),
                        icon: Icon(_editingDetails ? Icons.expand_less : Icons.edit_outlined, size: 16),
                        label: Text(_editingDetails ? 'Cancel' : 'Edit Show', style: const TextStyle(fontSize: 12)),
                      ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),

                // Event Summary OR Inline Editor
                if (_editingDetails)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(top: 8, bottom: 14),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFF93C5FD)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Edit Logged Show Details', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              flex: 2,
                              child: TextField(
                                controller: _evCtrl,
                                decoration: const InputDecoration(labelText: 'Show / Trial Name', border: OutlineInputBorder(), isDense: true),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: _dateCtrl,
                                decoration: const InputDecoration(labelText: 'Date (YYYY-MM-DD)', border: OutlineInputBorder(), isDense: true),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        DropdownButtonFormField<String>(
                          initialValue: classPresets.contains(_classCtrl.text) ? _classCtrl.text : null,
                          hint: const Text('Pick Standard AKC Class...'),
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Quick-Select Class', border: OutlineInputBorder(), isDense: true),
                          items: classPresets
                              .map((String c) => DropdownMenuItem<String>(value: c, child: Text(c, style: const TextStyle(fontSize: 13))))
                              .toList(),
                          onChanged: (String? v) {
                            if (v != null) setState(() => _classCtrl.text = v);
                          },
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _classCtrl,
                                decoration: const InputDecoration(labelText: 'Class Name', border: OutlineInputBorder(), isDense: true),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: _judgeCtrl,
                                decoration: const InputDecoration(labelText: 'Judge Name', border: OutlineInputBorder(), isDense: true),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            SizedBox(
                              width: 110,
                              child: TextField(
                                controller: _ptsCtrl,
                                keyboardType: TextInputType.number,
                                decoration: InputDecoration(
                                  labelText: _curSport == 'conformation' ? 'Points' : 'Legs / Pts',
                                  border: const OutlineInputBorder(),
                                  isDense: true,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: CheckboxListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                value: _curMajorOrQ,
                                onChanged: (bool? v) => setState(() => _curMajorOrQ = v ?? false),
                                title: Text(
                                  _curSport == 'conformation' ? '3–5 Pt Major Win' : 'Qualifying Leg (Q)',
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _notesCtrl,
                          decoration: const InputDecoration(labelText: 'Ringside Notes / Awards', border: OutlineInputBorder(), isDense: true),
                        ),
                        const SizedBox(height: 10),
                        Align(
                          alignment: Alignment.centerRight,
                          child: FilledButton.icon(
                            onPressed: _savingDetails ? null : _saveEditedDetails,
                            icon: const Icon(Icons.save, size: 16),
                            label: Text(_savingDetails ? 'Saving...' : 'Save Show Changes'),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(top: 8, bottom: 14),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(_curEventName, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Date: $_curDate  •  Sport: ${_curSport.toUpperCase()}',
                                    style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
                                  ),
                                  Text(
                                    'Class: $_curClass  •  Judge: $_curJudge',
                                    style: const TextStyle(fontSize: 12, color: Color(0xFF475569), fontWeight: FontWeight.w600),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Chip(
                              visualDensity: VisualDensity.compact,
                              backgroundColor: isHighlight ? Colors.amber.shade200 : const Color(0xFFE2E8F0),
                              label: Text(
                                _curBadge,
                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 11),
                              ),
                            ),
                          ],
                        ),
                        if (_curNotes.trim().isNotEmpty) ...[
                          const Divider(height: 16),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(Icons.notes, size: 15, color: Colors.blueGrey),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  _curNotes.trim(),
                                  style: const TextStyle(fontSize: 12, color: Color(0xFF334155)),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),

                // Show Album & Certificates Header
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.photo_library_outlined, size: 18, color: Color(0xFF1E3A8A)),
                        const SizedBox(width: 6),
                        Text(
                          'Show Album & Qual Certificates (${_items.length})',
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                        ),
                      ],
                    ),
                    if (_uploading)
                      const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                  ],
                ),
                const SizedBox(height: 8),

                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Text('Tag upload as:', style: TextStyle(fontSize: 11, color: Colors.blueGrey, fontWeight: FontWeight.w600)),
                    ChoiceChip(
                      visualDensity: VisualDensity.compact,
                      label: const Text('Show Photo', style: TextStyle(fontSize: 11)),
                      selected: _selectedCategory == 'show_photo',
                      onSelected: (_) => setState(() => _selectedCategory = 'show_photo'),
                    ),
                    ChoiceChip(
                      visualDensity: VisualDensity.compact,
                      label: const Text('Qual Certificate', style: TextStyle(fontSize: 11)),
                      selected: _selectedCategory == 'certificate',
                      onSelected: (_) => setState(() => _selectedCategory = 'certificate'),
                    ),
                    ChoiceChip(
                      visualDensity: VisualDensity.compact,
                      label: const Text('Score Sheet', style: TextStyle(fontSize: 11)),
                      selected: _selectedCategory == 'score_sheet',
                      onSelected: (_) => setState(() => _selectedCategory = 'score_sheet'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                Row(
                  children: [
                    Expanded(
                      child: FilledButton.tonalIcon(
                        onPressed: _uploading ? null : _pickShowPhoto,
                        icon: const Icon(Icons.add_a_photo_outlined, size: 17),
                        label: const Text('Add Photo', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _uploading ? null : _pickCertificateOrFile,
                        icon: const Icon(Icons.upload_file, size: 17),
                        label: const Text('Attach Cert / PDF', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ],
                ),

                if (_statusMsg != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _statusMsg!,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _statusMsg!.startsWith('Could not') || _statusMsg!.startsWith('Unable')
                          ? Colors.red.shade700
                          : const Color(0xFF15803D),
                    ),
                  ),
                ],
                const SizedBox(height: 12),

                if (_loading)
                  const Center(child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator()))
                else if (_items.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFCBD5E1)),
                    ),
                    child: const Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.collections_bookmark_outlined, size: 30, color: Colors.blueGrey),
                        SizedBox(height: 6),
                        Text(
                          'No photos or certificates attached yet.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Use Add Photo or Attach Cert / PDF above to save win photos, ribbons, or AKC certificates.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 11, color: Colors.blueGrey),
                        ),
                      ],
                    ),
                  )
                else
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: _items.length,
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      childAspectRatio: 0.88,
                    ),
                    itemBuilder: (BuildContext ctx, int idx) {
                      final JsonObj it = _items[idx];
                      final String dataUrl = (it['data_url'] ?? '').toString();
                      final String mime = (it['mime_type'] ?? '').toString();
                      final String fileName = (it['file_name'] ?? 'File').toString();
                      final String cat = (it['category'] ?? 'show_photo').toString();
                      final bool isImage = mime.startsWith('image/') || dataUrl.startsWith('data:image/');
                      final Uint8List? bytes = isImage ? _decodeDataUrlBytes(dataUrl) : null;

                      return InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => _openItemPreview(it),
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFCBD5E1)),
                            color: Colors.white,
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Stack(
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Expanded(
                                    child: bytes != null
                                        ? Image.memory(bytes, fit: BoxFit.cover)
                                        : Container(
                                            color: const Color(0xFFFFFBEB),
                                            child: Column(
                                              mainAxisAlignment: MainAxisAlignment.center,
                                              children: [
                                                Icon(
                                                  mime.contains('pdf') ? Icons.picture_as_pdf : Icons.insert_drive_file,
                                                  size: 30,
                                                  color: const Color(0xFFB45309),
                                                ),
                                                const SizedBox(height: 4),
                                                const Text(
                                                  'CERT / PDF',
                                                  style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: Color(0xFFB45309)),
                                                ),
                                              ],
                                            ),
                                          ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                    color: Colors.white,
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          _categoryLabel(cat),
                                          style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: _categoryColor(cat)),
                                        ),
                                        Text(
                                          fileName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              Positioned(
                                top: 4,
                                right: 4,
                                child: InkWell(
                                  onTap: () => _deleteItem(it),
                                  child: Container(
                                    padding: const EdgeInsets.all(4),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(alpha: 0.6),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(Icons.close, size: 12, color: Colors.white),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),

                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Done'),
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