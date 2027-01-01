import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../core/api_client.dart';

class PetInsuranceScannerSheet extends StatefulWidget {
  final TitleQuestApi api;
  final String dogName;
  final String userKey;
  final String tier;
  final void Function(Map<String, String> extractedFields) onApply;

  const PetInsuranceScannerSheet({
    super.key,
    required this.api,
    required this.dogName,
    required this.userKey,
    required this.tier,
    required this.onApply,
  });

  @override
  State<PetInsuranceScannerSheet> createState() =>
      _PetInsuranceScannerSheetState();
}

class _PetInsuranceScannerSheetState extends State<PetInsuranceScannerSheet> {
  final _providerCtrl = TextEditingController();
  final _policyCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  String? _fileName;
  String? _imageBase64;
  String _mimeType = '';
  bool _scanning = false;
  String? _error;

  @override
  void dispose() {
    _providerCtrl.dispose();
    _policyCtrl.dispose();
    _phoneCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  String _inferMime(String ext) {
    switch (ext.toLowerCase()) {
      case 'pdf':
        return 'application/pdf';
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      default:
        return 'image/jpeg';
    }
  }

  Future<void> _pickAndScan() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp', 'pdf'],
    );
    if (files.isEmpty) {
      return;
    }

    final file = files.first;
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) {
      return;
    }

    setState(() {
      _fileName = file.name;
      _imageBase64 = base64Encode(bytes);
      _mimeType = _inferMime(file.extension ?? 'jpg');
      _scanning = true;
      _error = null;
    });

    try {
      final response = await widget.api.submitOcrScan(
        userKey: widget.userKey,
        tier: widget.tier,
        rawText:
            'Extract pet insurance card details: insurance_provider, policy_number, claims_phone, deductible_or_coverage_notes.',
        imageBase64: _imageBase64,
        mimeType: _mimeType,
      );

      final parsed =
          (response['parsed'] as Map?)?.cast<String, dynamic>() ?? const {};
      final rawOut = (response['extracted_text'] ?? '').toString();

      // Populate structured keys when present, or fall back to raw OCR text lines
      _providerCtrl.text =
          (parsed['insurance_provider'] ?? parsed['provider'] ?? '').toString();
      _policyCtrl.text =
          (parsed['policy_number'] ?? parsed['akc_number'] ?? '').toString();
      _phoneCtrl.text =
          (parsed['claims_phone'] ?? parsed['phone'] ?? '').toString();
      _notesCtrl.text =
          (parsed['notes'] ?? (rawOut.isNotEmpty ? rawOut : '')).toString();

      if (mounted) setState(() => _scanning = false);
    } catch (e) {
      if (mounted) {
        setState(() {
          _scanning = false;
          _error = 'Could not scan card automatically: $e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        18,
        20,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.document_scanner_outlined,
                    color: Color(0xFF1E3A8A)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Scan Pet Insurance Card • ${widget.dogName}',
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _scanning ? null : _pickAndScan,
              icon: _scanning
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(_fileName != null
                      ? Icons.check_circle
                      : Icons.upload_file),
              label: Text(
                _scanning
                    ? 'Scanning card...'
                    : (_fileName != null
                        ? 'Rescan: $_fileName'
                        : 'Upload Card Photo / Screenshot / PDF'),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: const TextStyle(color: Colors.red, fontSize: 12),
              ),
            ],
            const SizedBox(height: 14),
            TextField(
              controller: _providerCtrl,
              decoration: const InputDecoration(
                labelText: 'Insurance Provider',
                hintText: 'e.g. Trupanion, Lemonade, Nationwide',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _policyCtrl,
              decoration: const InputDecoration(
                labelText: 'Policy / Member #',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Claims / 24-7 Vet Phone',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _notesCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Deductible / Coverage Notes',
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _scanning
                  ? null
                  : () {
                      widget.onApply({
                        'insurance_provider': _providerCtrl.text.trim(),
                        'policy_number': _policyCtrl.text.trim(),
                        'claims_phone': _phoneCtrl.text.trim(),
                        'notes': _notesCtrl.text.trim(),
                      });
                      Navigator.pop(context);
                    },
              icon: const Icon(Icons.save_outlined),
              label: const Text('Fill Quick Reference'),
            ),
          ],
        ),
      ),
    );
  }
}