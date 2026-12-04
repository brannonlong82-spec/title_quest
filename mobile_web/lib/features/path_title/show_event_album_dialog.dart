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
  final String nodeTitle;
  final String eventName;
  final String dateLabel;
  final String className;
  final String judgeName;
  final String resultBadge;
  final String notes;
  final bool isMajorOrQ;
  final String logKey;

  const ShowEventAlbumDialog({
    super.key,
    required this.api,
    required this.dogId,
    required this.dogCallName,
    required this.nodeTitle,
    required this.eventName,
    required this.dateLabel,
    required this.className,
    required this.judgeName,
    required this.resultBadge,
    this.notes = '',
    this.isMajorOrQ = true,
    required this.logKey,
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
  String _selectedCategory = 'show_photo';
  String? _statusMsg;

  String get _cacheKey => '${widget.dogId}::${widget.logKey}';

  @override
  void initState() {
    super.initState();
    _loadAlbum();
  }

  Future<void> _loadAlbum() async {
    setState(() => _loading = true);
    try {
      if (widget.api != null && widget.dogId.isNotEmpty) {
        final fetched = await widget.api!.fetchShowAlbum(widget.dogId, logKey: widget.logKey);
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
    } catch (_) {}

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
    } catch (_) {}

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
                          Text('${_categoryLabel(cat)} • ${widget.eventName}', style: const TextStyle(fontSize: 12, color: Colors.blueGrey)),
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
    final bool isHighlight = widget.isMajorOrQ || widget.resultBadge.toUpperCase().contains('MAJOR');

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 740),
        child: Padding(
          padding: const EdgeInsets.all(20),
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
                      '${widget.dogCallName} • ${widget.nodeTitle}',
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),

              // Event Summary Card (Majors, Minors & Placements)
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
                              Text(widget.eventName, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                              const SizedBox(height: 4),
                              Text(
                                'Date: ${widget.dateLabel}  •  Class: ${widget.className}',
                                style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
                              ),
                              Text(
                                'Judge: ${widget.judgeName}',
                                style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Chip(
                          visualDensity: VisualDensity.compact,
                          backgroundColor: isHighlight ? Colors.amber.shade200 : const Color(0xFFE2E8F0),
                          label: Text(
                            widget.resultBadge,
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 11),
                          ),
                        ),
                      ],
                    ),
                    if (widget.notes.trim().isNotEmpty) ...[
                      const Divider(height: 16),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.notes, size: 15, color: Colors.blueGrey),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              widget.notes.trim(),
                              style: const TextStyle(fontSize: 12, color: Color(0xFF334155), fontStyle: FontStyle.italic),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),

              // Show Album & Certificates Section Header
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
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                ],
              ),
              const SizedBox(height: 8),

              // Tag selector for next upload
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

              // Action Buttons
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

              // Album Grid
              Flexible(
                child: _loading
                    ? const Center(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: CircularProgressIndicator(),
                        ),
                      )
                    : _items.isEmpty
                        ? Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 16),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: const Color(0xFFCBD5E1)),
                            ),
                            child: const Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.collections_bookmark_outlined, size: 32, color: Colors.blueGrey),
                                SizedBox(height: 8),
                                Text(
                                  'No photos or certificates in this show album yet.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                                ),
                                SizedBox(height: 4),
                                Text(
                                  'Add ringside photos, ribbon snapshots, qualifying certificates, or score sheets above.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontSize: 11, color: Colors.blueGrey),
                                ),
                              ],
                            ),
                          )
                        : GridView.builder(
                            shrinkWrap: true,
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
                                                          size: 32,
                                                          color: const Color(0xFFB45309),
                                                        ),
                                                        const SizedBox(height: 4),
                                                        const Text(
                                                          'CERTIFICATE / PDF',
                                                          style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: Color(0xFFB45309)),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                                            color: Colors.white,
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  _categoryLabel(cat),
                                                  style: TextStyle(
                                                    fontSize: 9,
                                                    fontWeight: FontWeight.w900,
                                                    color: _categoryColor(cat),
                                                  ),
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
                                            child: const Icon(Icons.close, size: 13, color: Colors.white),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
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
    );
  }
}