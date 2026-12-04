import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/api_client.dart';
import '../import/file_bytes_reader.dart';
import 'show_album_gallery.dart';
import 'show_event_details_card.dart';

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
    } catch (_) {}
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
    } catch (e) {
      if (mounted) {
        setState(() => _statusMsg = 'Saved locally (server sync note: $e)');
      }
    }

    final JsonObj localSaved = <String, dynamic>{
      'id': 'local-${DateTime.now().millisecondsSinceEpoch}',
      ...payload,
      'created_at': 'Today',
    };
    if (mounted) {
      setState(() {
        _items = <JsonObj>[localSaved, ..._items];
        _sessionFallback[_cacheKey] = _items;
        _statusMsg ??= 'Added "$fileName" to album!';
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
    } catch (_) {}

    if (mounted) {
      setState(() {
        _items = _items.where((JsonObj x) => x['id'] != itemId).toList();
        _sessionFallback[_cacheKey] = _items;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isHighlight = _curMajorOrQ || _curBadge.toUpperCase().contains('MAJOR');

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
                ShowEventDetailsCard(
                  editingDetails: _editingDetails,
                  savingDetails: _savingDetails,
                  isHighlight: isHighlight,
                  sport: _curSport,
                  dogSex: widget.dogSex,
                  eventName: _curEventName,
                  dateLabel: _curDate,
                  className: _curClass,
                  judgeName: _curJudge,
                  resultBadge: _curBadge,
                  notes: _curNotes,
                  majorOrQ: _curMajorOrQ,
                  eventCtrl: _evCtrl,
                  dateCtrl: _dateCtrl,
                  classCtrl: _classCtrl,
                  judgeCtrl: _judgeCtrl,
                  ptsCtrl: _ptsCtrl,
                  notesCtrl: _notesCtrl,
                  onSelectPresetClass: (String v) => setState(() => _classCtrl.text = v),
                  onToggleMajorOrQ: (bool v) => setState(() => _curMajorOrQ = v),
                  onSaveDetails: _saveEditedDetails,
                ),

                // Show Album & Certificates Gallery
                ShowAlbumGallerySection(
                  items: _items,
                  loading: _loading,
                  uploading: _uploading,
                  selectedCategory: _selectedCategory,
                  statusMsg: _statusMsg,
                  onSelectCategory: (String cat) => setState(() => _selectedCategory = cat),
                  onPickPhoto: _pickShowPhoto,
                  onPickFile: _pickCertificateOrFile,
                  onPreviewItem: (JsonObj it) => showAlbumItemPreviewDialog(
                    context: context,
                    item: it,
                    eventName: _curEventName,
                    dogCallName: widget.dogCallName,
                  ),
                  onDeleteItem: _deleteItem,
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