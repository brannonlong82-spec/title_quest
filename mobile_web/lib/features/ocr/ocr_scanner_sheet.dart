import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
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
  String _importMode = 'result'; // 'dog' or 'result'
  String? _importedFileName;
  int? _importedFileSizeKb;
  bool _scanning = false;
  String? _error;

  @override
  void dispose() {
    _textCtrl.dispose();
    super.dispose();
  }

  String _extractPrintableText(Uint8List bytes, String ext) {
    if (ext == 'txt' || ext == 'csv' || ext == 'json') {
      return utf8.decode(bytes, allowMalformed: true).trim();
    }
    // Extract readable ASCII strings from PDF/document bytes if present
    final raw = latin1.decode(bytes, allowInvalid: true);
    final matches = RegExp(r'[A-Za-z0-9][A-Za-z0-9\s\-\.\,\:\#\/\(\)]{6,}')
        .allMatches(raw)
        .map((m) => m.group(0)!.trim())
        .where((s) =>
            !s.startsWith('obj') &&
            !s.startsWith('endobj') &&
            !s.contains('FlateDecode') &&
            !s.contains('Filter'))
        .take(25)
        .toList();
    return matches.join('\n');
  }

  Future<void> _pickFileToImport() async {
    setState(() => _error = null);
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png', 'webp', 'txt'],
      );
      if (files.isEmpty) return;

      final file = files.first;
      final ext = file.name.contains('.') ? file.name.split('.').last.toLowerCase() : '';
      final bytes = await file.readAsBytes();

      String extracted = '';
      if (bytes.isNotEmpty) {
        extracted = _extractPrintableText(bytes, ext);
      }

      setState(() {
        _importedFileName = file.name;
        _importedFileSizeKb = (bytes.length / 1024).ceil();
        if (extracted.isNotEmpty && _textCtrl.text.trim().isEmpty) {
          _textCtrl.text = extracted;
        } else if (_textCtrl.text.trim().isEmpty) {
          _textCtrl.text = 'Imported File: ${file.name}';
        }
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Imported "${file.name}" ($_importedFileSizeKb KB)')),
        );
      }
    } catch (e) {
      setState(() => _error = 'Could not import file: $e');
    }
  }

  Future<void> _runImportAndParse() async {
    final input = _textCtrl.text.trim();
    if (input.isEmpty && _importedFileName == null) {
      setState(() => _error = 'Please import a file or paste/scan document text first.');
      return;
    }

    setState(() {
      _scanning = true;
      _error = null;
    });

    try {
      final res = await widget.api.submitOcrScan(
        userKey: widget.userKey,
        tier: widget.currentTier,
        rawText: input.isNotEmpty ? input : 'Imported Document: $_importedFileName',
      );
      final parsed = (res['parsed'] as Map<String, dynamic>?) ?? <String, dynamic>{};
      if (_importedFileName != null) {
        parsed['imported_file_name'] = _importedFileName;
      }

      if (!mounted) return;
      Navigator.pop(context);
      if (_importMode == 'dog') {
        widget.onApplyScannedDog(parsed);
      } else {
        widget.onApplyScannedResult(parsed);
      }
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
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
              'Import a downloaded PDF/photo certificate or paste scanned text to auto-fill your dog or show log.',
              style: TextStyle(fontSize: 12, color: Colors.blueGrey),
            ),
            const SizedBox(height: 12),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                  value: 'result',
                  label: Text('Log Show / Certificate'),
                  icon: Icon(Icons.emoji_events_outlined, size: 16),
                ),
                ButtonSegment(
                  value: 'dog',
                  label: Text('Build Dog Profile'),
                  icon: Icon(Icons.pets, size: 16),
                ),
              ],
              selected: {_importMode},
              onSelectionChanged: (s) => setState(() => _importMode = s.first),
            ),
            const SizedBox(height: 12),

            // File Import Drop/Picker Card
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
                side: const BorderSide(color: Color(0xFF1E3A8A), width: 1.5),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: _scanning ? null : _pickFileToImport,
              icon: const Icon(Icons.upload_file, color: Color(0xFF1E3A8A)),
              label: Text(
                _importedFileName == null
                    ? 'Import File (PDF, JPG, PNG, TXT)'
                    : 'Selected: $_importedFileName (${_importedFileSizeKb ?? 0} KB) • Tap to Replace',
                style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF1E3A8A)),
              ),
            ),
            if (_importedFileName != null) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  const Icon(Icons.check_circle, size: 16, color: Colors.teal),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Ready to attach & extract: $_importedFileName',
                      style: const TextStyle(fontSize: 12, color: Colors.teal, fontWeight: FontWeight.w600),
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() {
                      _importedFileName = null;
                      _importedFileSizeKb = null;
                    }),
                    child: const Text('Remove', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 10),

            TextField(
              controller: _textCtrl,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Document Details / Extracted Text (Optional if file imported)',
                hintText: 'e.g., AKC Registration #DN76543201 • Starlight\'s Dancing Queen • Australian Shepherd • Winners Bitch 3-Pt Major',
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
                  _scanning
                      ? 'Processing Document...'
                      : (_importMode == 'dog' ? 'Import & Build Dog Profile' : 'Import & Apply to Dog'),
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