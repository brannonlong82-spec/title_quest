import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/api_client.dart';

class OcrScannerSheet extends StatefulWidget {
  final TitleQuestApi api;
  final String userKey;
  final String currentTier;
  final void Function(Map<String, dynamic> parsed) onApplyScannedDog;
  final void Function(Map<String, dynamic> parsed) onApplyScannedResult;

  const OcrScannerSheet({
    super.key,
    required this.api,
    required this.userKey,
    required this.currentTier,
    required this.onApplyScannedDog,
    required this.onApplyScannedResult,
  });

  @override
  State<OcrScannerSheet> createState() => _OcrScannerSheetState();
}

class _OcrScannerSheetState extends State<OcrScannerSheet> {
  final _textCtrl = TextEditingController();
  final ImagePicker _picker = ImagePicker();
  String _importMode = 'dog'; // 'dog' or 'result'
  String? _importedFileName;
  String _importedMimeType = 'image/jpeg';
  int? _importedFileSizeKb;
  Uint8List? _importedBytes;
  bool _scanning = false;
  String? _error;

  @override
  void dispose() {
    _textCtrl.dispose();
    super.dispose();
  }

  Future<void> _captureOrPickImage(ImageSource source) async {
    setState(() => _error = null);
    try {
      final XFile? picked = await _picker.pickImage(
        source: source,
        maxWidth: 2200,
        maxHeight: 2200,
        imageQuality: 90,
      );
      if (picked == null) {
        return;
      }

      final Uint8List bytes = await picked.readAsBytes();
      if (bytes.isEmpty) {
        return;
      }

      final lower = picked.name.toLowerCase();
      final mime = lower.endsWith('.png')
          ? 'image/png'
          : (lower.endsWith('.webp') ? 'image/webp' : 'image/jpeg');

      setState(() {
        _importedFileName = picked.name.isNotEmpty ? picked.name : 'certificate_photo.jpg';
        _importedMimeType = mime;
        _importedBytes = bytes;
        _importedFileSizeKb = (bytes.length / 1024).ceil();
      });

      await _runImportAndParse();
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Could not read photo: $e');
      }
    }
  }

  Future<void> _pickFileToImport() async {
    setState(() => _error = null);
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png', 'webp', 'txt'],
      );
      if (files.isEmpty) {
        return;
      }

      final file = files.first;
      final Uint8List bytes = await file.readAsBytes();
      if (bytes.isEmpty) {
        if (mounted) {
          setState(() => _error = 'Could not read bytes from "${file.name}".');
        }
        return;
      }

      final ext = file.name.contains('.') ? file.name.split('.').last.toLowerCase() : '';
      String mime = 'application/octet-stream';
      String? extractedText;

      if (ext == 'png') {
        mime = 'image/png';
      } else if (ext == 'webp') {
        mime = 'image/webp';
      } else if (ext == 'jpg' || ext == 'jpeg') {
        mime = 'image/jpeg';
      } else if (ext == 'pdf') {
        mime = 'application/pdf';
      } else if (ext == 'txt' || ext == 'csv') {
        mime = 'text/plain';
        extractedText = utf8.decode(bytes, allowMalformed: true).trim();
      }

      setState(() {
        _importedFileName = file.name;
        _importedMimeType = mime;
        _importedBytes = bytes;
        _importedFileSizeKb = (bytes.length / 1024).ceil();
        if (extractedText != null && extractedText.isNotEmpty && _textCtrl.text.trim().isEmpty) {
          _textCtrl.text = extractedText;
        }
      });

      await _runImportAndParse();
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Could not import file: $e');
      }
    }
  }

  Future<bool> _reviewDogInPlace(Map<String, dynamic> target) async {
    final callCtrl = TextEditingController(
      text: (target['call_name_hint'] ?? target['call_name'] ?? '').toString(),
    );
    final regCtrl = TextEditingController(
      text: (target['registered_name'] ?? '').toString(),
    );
    final breedCtrl = TextEditingController(
      text: (target['breed'] ?? '').toString(),
    );
    final akcCtrl = TextEditingController(
      text: (target['akc_number'] ?? '').toString(),
    );
    final dobCtrl = TextEditingController(
      text: (target['date_of_birth'] ?? '').toString(),
    );
    String sex = ((target['sex'] ?? 'F').toString().toUpperCase() == 'M') ? 'M' : 'F';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Review Scanned Dog Details'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: callCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Call Name',
                    hintText: 'e.g., Pippa',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: regCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Registered Name',
                    hintText: 'Exact name from certificate',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: breedCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Breed',
                    hintText: 'e.g., Golden Retriever',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: akcCtrl,
                  decoration: const InputDecoration(
                    labelText: 'AKC Registration #',
                    hintText: 'e.g., SS55180502',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: dobCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Date of Birth (YYYY-MM-DD)',
                    hintText: 'e.g., 2025-05-26',
                  ),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: sex,
                  decoration: const InputDecoration(labelText: 'Sex'),
                  items: const [
                    DropdownMenuItem(value: 'F', child: Text('Female (F)')),
                    DropdownMenuItem(value: 'M', child: Text('Male (M)')),
                  ],
                  onChanged: (v) {
                    if (v != null) {
                      setLocal(() => sex = v);
                    }
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save Dog Profile'),
            ),
          ],
        ),
      ),
    );

    final bool ok = confirmed ?? false;
    if (!ok) {
      return false;
    }

    target['call_name_hint'] = callCtrl.text.trim();
    target['call_name'] = callCtrl.text.trim();
    target['registered_name'] = regCtrl.text.trim();
    target['breed'] = breedCtrl.text.trim();
    target['akc_number'] = akcCtrl.text.trim();
    target['date_of_birth'] = dobCtrl.text.trim();
    target['sex'] = sex;
    return true;
  }

  Future<void> _runImportAndParse() async {
    final input = _textCtrl.text.trim();
    final hasBytes = _importedBytes != null && _importedBytes!.isNotEmpty;
    if (input.isEmpty && !hasBytes) {
      setState(() => _error = 'Take a photo, pick a file, or enter text first.');
      return;
    }

    setState(() {
      _scanning = true;
      _error = null;
    });

    try {
      final String combinedText = [
        if (_importedFileName != null) 'Source File: $_importedFileName',
        if (hasBytes) 'MimeType: $_importedMimeType',
        if (input.isNotEmpty) input,
      ].join('\n');

      final String? b64Payload = (_importedBytes != null && _importedBytes!.isNotEmpty)
          ? base64Encode(_importedBytes!)
          : null;
      final int sendB64Len = b64Payload?.length ?? 0;
      debugPrint('[OCR_CLIENT] sending mode=$_importMode file=$_importedFileName mime=$_importedMimeType rawLen=${combinedText.length} b64Len=$sendB64Len');
      final res = await widget.api.submitOcrScan(
        userKey: widget.userKey,
        tier: widget.currentTier,
        rawText: combinedText,
        imageBase64: b64Payload,
        mimeType: _importedMimeType,
      );

      final Map<String, dynamic> parsed =
          (res['parsed'] as Map<String, dynamic>?) ?? <String, dynamic>{};
      final String respKeys = res.keys.join(',');
      final int respExtLen = (res['extracted_text'] ?? '').toString().length;
      final String respWarn = (res['vision_warning'] ?? '').toString();
      debugPrint('[OCR_CLIENT] response keys=$respKeys extractedLen=$respExtLen warning=$respWarn parsed=$parsed');
      if (respWarn.isNotEmpty && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('OCR Vision Warning: $respWarn')),
        );
      }
      final extractedText = (res['extracted_text'] ?? '').toString().trim();
      if (extractedText.isNotEmpty && _textCtrl.text.trim().isEmpty) {
        _textCtrl.text = extractedText;
      }
      if (_importedFileName != null) {
        parsed['imported_file_name'] = _importedFileName;
        parsed['source_reference'] = _importedFileName;
        parsed['source_system'] = 'ocr_file_import';
      }

      if (!mounted) {
        return;
      }

      if (_importMode == 'dog') {
        final saved = await _reviewDogInPlace(parsed);
        if (!saved || !mounted) {
          return;
        }
      }

      if (!mounted) {
        return;
      }
      Navigator.pop(context);
      if (_importMode == 'dog') {
        widget.onApplyScannedDog(parsed);
      } else {
        widget.onApplyScannedResult(parsed);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) {
        setState(() => _scanning = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isImagePreview = _importedBytes != null && _importedMimeType.startsWith('image/');

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 18,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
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
                  'Scan or Import AKC Document',
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const Text(
              'Snap or pick a certificate/photo to extract details automatically, then review before saving.',
              style: TextStyle(fontSize: 12, color: Colors.blueGrey),
            ),
            const SizedBox(height: 12),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                  value: 'dog',
                  label: Text('Build Dog Profile'),
                  icon: Icon(Icons.pets, size: 16),
                ),
                ButtonSegment(
                  value: 'result',
                  label: Text('Log Show / Result'),
                  icon: Icon(Icons.emoji_events_outlined, size: 16),
                ),
              ],
              selected: {_importMode},
              onSelectionChanged: (s) => setState(() => _importMode = s.first),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: _scanning ? null : () => _captureOrPickImage(ImageSource.camera),
                    icon: const Icon(Icons.camera_alt_outlined, size: 18),
                    label: const Text('Camera', style: TextStyle(fontSize: 12)),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: _scanning ? null : () => _captureOrPickImage(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined, size: 18),
                    label: const Text('Gallery', style: TextStyle(fontSize: 12)),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _scanning ? null : _pickFileToImport,
                    icon: const Icon(Icons.upload_file, size: 18),
                    label: const Text('PDF / File', style: TextStyle(fontSize: 12)),
                  ),
                ),
              ],
            ),
            if (isImagePreview) ...[
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.memory(
                  _importedBytes!,
                  height: 220,
                  fit: BoxFit.contain,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${_importedFileName ?? "Photo"} (${_importedFileSizeKb ?? 0} KB)',
                style: const TextStyle(fontSize: 11, color: Colors.blueGrey),
              ),
            ],
            const SizedBox(height: 10),
            TextField(
              controller: _textCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Document Details / Extracted Text',
                hintText: 'Extracted text appears here automatically or can be pasted/typed',
                border: OutlineInputBorder(),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 12)),
            ],
            const SizedBox(height: 14),
            SizedBox(
              height: 48,
              child: FilledButton.icon(
                onPressed: _scanning ? null : _runImportAndParse,
                icon: const Icon(Icons.auto_awesome),
                label: Text(
                  _scanning ? 'Processing Document...' : 'Read & Review Details',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}