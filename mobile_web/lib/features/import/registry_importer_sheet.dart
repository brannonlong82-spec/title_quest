import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../../core/api_client.dart';
import '../../core/widgets/provenance_badge.dart';
import 'file_bytes_reader.dart';

class RegistryImporterSheet extends StatefulWidget {
  final TitleQuestApi api;
  final List<dynamic> existingDogs;
  final Future<void> Function(JsonObj importedPayload, String? targetDogId) onImportConfirmed;

  const RegistryImporterSheet({
    super.key,
    required this.api,
    required this.existingDogs,
    required this.onImportConfirmed,
  });

  @override
  State<RegistryImporterSheet> createState() => _RegistryImporterSheetState();
}

class _RegistryImporterSheetState extends State<RegistryImporterSheet> {
  String _selectedSource = 'akc_org';
  String? _selectedDogId;
  String _currentUrl = 'https://www.apps.akc.org/apps/myakc/';
  bool _pageLoading = true;
  bool _extracting = false;
  bool _saving = false;

  WebViewController? _webCtrl;
  JsonObj? _previewResult;

  final _urlBarCtrl = TextEditingController();
  final _regNameEditCtrl = TextEditingController();
  final _callNameEditCtrl = TextEditingController();
  final _akcEditCtrl = TextEditingController();
  final _chicEditCtrl = TextEditingController();
  final _sireEditCtrl = TextEditingController();
  final _damEditCtrl = TextEditingController();

  static const Map<String, Map<String, String>> _portals = {
    'akc_org': {
      'label': 'AKC.org',
      'url': 'https://www.apps.akc.org/apps/myakc/',
    },
    'ofa_org': {
      'label': 'OFA.org',
      'url': 'https://ofa.org/advanced-search/',
    },
    'k9_data': {
      'label': 'K9-Data',
      'url': 'https://www.k9data.com/',
    },
    'ukc_org': {
      'label': 'UKC',
      'url': 'https://www.ukcdogs.com/',
    },
    'asca_org': {
      'label': 'ASCA',
      'url': 'https://www.asca.org/',
    },
    'embark_dna': {
      'label': 'Embark DNA',
      'url': 'https://my.embarkvet.com/',
    },
  };

  @override
  void initState() {
    super.initState();
    if (widget.existingDogs.isNotEmpty) {
      _selectedDogId = widget.existingDogs.first.id as String?;
    }
    _urlBarCtrl.text = _currentUrl;
    if (!kIsWeb) {
      _initEmbeddedBrowser(_currentUrl);
    }
  }

  @override
  void dispose() {
    _urlBarCtrl.dispose();
    _regNameEditCtrl.dispose();
    _callNameEditCtrl.dispose();
    _akcEditCtrl.dispose();
    _chicEditCtrl.dispose();
    _sireEditCtrl.dispose();
    _damEditCtrl.dispose();
    super.dispose();
  }

  void _initEmbeddedBrowser(String initialUrl) {
    final ctrl = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (url) {
            if (mounted) {
              setState(() {
                _pageLoading = true;
                _currentUrl = url;
                _urlBarCtrl.text = url;
              });
            }
          },
          onPageFinished: (url) {
            if (mounted) {
              setState(() {
                _pageLoading = false;
                _currentUrl = url;
                _urlBarCtrl.text = url;
              });
            }
          },
          onNavigationRequest: (req) {
            // Automatically intercept PDF certificate downloads inside the in-app browser!
            if (req.url.toLowerCase().endsWith('.pdf')) {
              _downloadAndIngestPdfUrl(req.url);
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
        ),
      )
      ..loadRequest(Uri.parse(initialUrl));

    setState(() => _webCtrl = ctrl);
  }

  void _switchPortal(String key) {
    final targetUrl = _portals[key]!['url']!;
    setState(() {
      _selectedSource = key;
      _previewResult = null;
      _currentUrl = targetUrl;
      _urlBarCtrl.text = targetUrl;
    });
    if (!kIsWeb && _webCtrl != null) {
      _webCtrl!.loadRequest(Uri.parse(targetUrl));
    }
  }

  void _populateEditors(JsonObj parsed) {
    _regNameEditCtrl.text = (parsed['registered_name'] ?? '').toString();
    _callNameEditCtrl.text = (parsed['call_name'] ?? '').toString();
    _akcEditCtrl.text = (parsed['akc_number'] ?? '').toString();
    _chicEditCtrl.text = (parsed['chic_number'] ?? '').toString();
    _sireEditCtrl.text = (parsed['sire_name'] ?? '').toString();
    _damEditCtrl.text = (parsed['dam_name'] ?? '').toString();
  }

  Future<void> _downloadAndIngestPdfUrl(String pdfUrl) async {
    setState(() => _extracting = true);
    try {
      final res = await http.get(Uri.parse(pdfUrl));
      final raw = latin1.decode(res.bodyBytes, allowInvalid: true);
      final matches = RegExp(r'[A-Za-z0-9][A-Za-z0-9\s\-\.\,\:\#\/\(\)]{6,}')
          .allMatches(raw)
          .map((m) => m.group(0)!.trim())
          .take(50)
          .join('\n');

      final parsed = await widget.api.importRegistryData(
        sourceSystem: _selectedSource,
        sourceReference: pdfUrl,
        rawContent: matches,
        dogId: _selectedDogId,
      );
      if (mounted) {
        setState(() {
          _previewResult = parsed;
          _populateEditors(parsed);
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('PDF download capture note: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _extracting = false);
    }
  }

  /// Pulls the visible dog profile / clearance table directly off the logged-in in-app browser screen!
  Future<void> _pullRecordsFromCurrentBrowserPage() async {
    if (_webCtrl == null) return;
    setState(() => _extracting = true);
    try {
      final jsResult = await _webCtrl!.runJavaScriptReturningResult('document.body.innerText');
      String pageText = jsResult.toString();
      if (pageText.startsWith('"') && pageText.endsWith('"')) {
        pageText = jsonDecode(pageText).toString();
      } else {
        pageText = pageText.replaceAll(r'\n', '\n');
      }

      final parsed = await widget.api.importRegistryData(
        sourceSystem: _selectedSource,
        sourceReference: _currentUrl,
        rawContent: pageText,
        dogId: _selectedDogId,
      );

      if (mounted) {
        setState(() {
          _previewResult = parsed;
          _populateEditors(parsed);
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not pull page data: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _extracting = false);
    }
  }

  Future<void> _pickDownloadedFile() async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png', 'txt', 'csv'],
      );
      if (files.isEmpty) return;
      final file = files.first;
      final bytes = await readPlatformFileBytes(file);
      String extracted = file.name;
      if (bytes != null && bytes.isNotEmpty) {
        final raw = latin1.decode(bytes, allowInvalid: true);
        extracted = RegExp(r'[A-Za-z0-9][A-Za-z0-9\s\-\.\,\:\#\/\(\)]{6,}')
            .allMatches(raw)
            .map((m) => m.group(0)!.trim())
            .take(45)
            .join('\n');
      }

      setState(() => _extracting = true);
      final parsed = await widget.api.importRegistryData(
        sourceSystem: 'vet_pdf',
        sourceReference: file.name,
        rawContent: extracted,
        dogId: _selectedDogId,
      );
      if (mounted) {
        setState(() {
          _previewResult = parsed;
          _populateEditors(parsed);
        });
      }
    } finally {
      if (mounted) setState(() => _extracting = false);
    }
  }

  Future<void> _fetchPublicUrlOnWeb() async {
    final url = _urlBarCtrl.text.trim();
    if (url.isEmpty) return;
    setState(() => _extracting = true);
    try {
      final parsed = await widget.api.fetchUrlAndImport(
        url: url,
        sourceSystem: _selectedSource,
        dogId: _selectedDogId,
      );
      if (mounted) {
        setState(() {
          _previewResult = parsed;
          _populateEditors(parsed);
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Note: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _extracting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.94,
      minChildSize: 0.70,
      maxChildSize: 0.97,
      expand: false,
      builder: (ctx, scrollCtrl) => Padding(
        padding: EdgeInsets.only(
          left: 14,
          right: 14,
          top: 12,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 14,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
            Row(
              children: [
                const Icon(Icons.language, color: Color(0xFF1E3A8A)),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'In-App Registry & Record Browser',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                  ),
                ),
                TextButton.icon(
                  onPressed: _pickDownloadedFile,
                  icon: const Icon(Icons.upload_file, size: 16),
                  label: const Text('Import File'),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ],
            ),

            // Site Switcher Chips
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _portals.entries.map((e) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(e.value['label']!, style: const TextStyle(fontSize: 12)),
                      selected: _selectedSource == e.key,
                      onSelected: (_) => _switchPortal(e.key),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 8),

            // If user already pulled records, show the Review & Save confirmation view
            if (_previewResult != null)
              Expanded(child: _buildConfirmationView(ctx, scrollCtrl))
            else if (!kIsWeb && _webCtrl != null) ...[
              // NATIVE ANDROID & iOS IN-APP BROWSER
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFCBD5E1)),
                ),
                child: Row(
                  children: [
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.arrow_back_ios_new, size: 16),
                      onPressed: () => _webCtrl!.goBack(),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.refresh, size: 18),
                      onPressed: () => _webCtrl!.reload(),
                    ),
                    const Icon(Icons.lock, size: 14, color: Color(0xFF065F46)),
                    const SizedBox(width: 4),
                    Expanded(
                      child: TextField(
                        controller: _urlBarCtrl,
                        style: const TextStyle(fontSize: 12),
                        decoration: const InputDecoration(
                          border: InputBorder.none,
                          isDense: true,
                          hintText: 'Enter any website URL...',
                        ),
                        onSubmitted: (val) {
                          final u = val.trim().startsWith('http') ? val.trim() : 'https://${val.trim()}';
                          _webCtrl!.loadRequest(Uri.parse(u));
                        },
                      ),
                    ),
                  ],
                ),
              ),
              if (_pageLoading) const LinearProgressIndicator(minHeight: 2),
              const SizedBox(height: 6),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: WebViewWidget(controller: _webCtrl!),
                ),
              ),
              const SizedBox(height: 10),
              // Floating One-Tap Capture Bar at Bottom of Browser
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F172A),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Sign in & open your dog\'s record above, then tap Pull Data:',
                        style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: const Color(0xFF10B981)),
                      onPressed: _extracting ? null : _pullRecordsFromCurrentBrowserPage,
                      icon: const Icon(Icons.download_done, size: 18),
                      label: Text(_extracting ? 'Pulling...' : 'Pull Data From Page'),
                    ),
                  ],
                ),
              ),
            ] else ...[
              // DESKTOP CHROME EXPLANATION + DIRECT PDF / URL / SIGN-IN LAUNCHER
              Expanded(
                child: ListView(
                  controller: scrollCtrl,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFBFDBFE)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.phone_iphone, color: Color(0xFF1E3A8A), size: 20),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Testing on Chrome Web vs. Mobile App',
                                  style: TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF1E3A8A)),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            '• On the iOS & Android App (testable right now on your Pixel Emulator!), the live browser opens right inside this window so you sign into AKC/OFA and tap "Pull Data From Page".\n'
                            '• Desktop Chrome blocks websites from embedding AKC.org logins inside another website\'s tab for security. On Desktop Web, sign in to download your PDF report and click "Import Downloaded PDF", or paste a public profile URL below:',
                            style: TextStyle(fontSize: 12, height: 1.45, color: Color(0xFF1E293B)),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () => launchUrl(
                                    Uri.parse(_portals[_selectedSource]!['url']!),
                                    mode: LaunchMode.externalApplication,
                                  ),
                                  icon: const Icon(Icons.open_in_new, size: 16),
                                  label: Text('1. Sign In on ${_portals[_selectedSource]!['label']}'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: FilledButton.icon(
                                  onPressed: _pickDownloadedFile,
                                  icon: const Icon(Icons.picture_as_pdf, size: 16),
                                  label: const Text('2. Import Downloaded PDF'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Or Pull Directly From Any Public Dog Profile URL (K9-Data, OFA, Embark):',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _urlBarCtrl,
                            decoration: const InputDecoration(
                              hintText: 'https://k9data.com/pedigree.asp?ID=...',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton.tonalIcon(
                          onPressed: _extracting ? null : _fetchPublicUrlOnWeb,
                          icon: const Icon(Icons.cloud_download_outlined),
                          label: Text(_extracting ? 'Pulling...' : 'Pull URL'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildConfirmationView(BuildContext ctx, ScrollController scrollCtrl) {
    final healthItems = (_previewResult?['health_records'] as List<dynamic>?) ?? [];
    final importedAtStr = _previewResult?['imported_at']?.toString();
    final importedAt = importedAtStr != null ? DateTime.tryParse(importedAtStr) : DateTime.now();

    return ListView(
      controller: scrollCtrl,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Records Pulled! Confirm & Save',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Color(0xFF065F46)),
            ),
            TextButton.icon(
              onPressed: () => setState(() => _previewResult = null),
              icon: const Icon(Icons.arrow_back, size: 16),
              label: const Text('Back to Browser'),
            ),
          ],
        ),
        ProvenanceBadge(
          sourceSystem: (_previewResult?['source_system'] ?? _selectedSource).toString(),
          sourceReference: (_previewResult?['source_reference'] ?? _currentUrl).toString(),
          importedAt: importedAt,
        ),
        const SizedBox(height: 12),
        if (widget.existingDogs.isNotEmpty) ...[
          DropdownButtonFormField<String?>(
            initialValue: _selectedDogId,
            decoration: const InputDecoration(
              labelText: 'Save To Dog Profile',
              border: OutlineInputBorder(),
              isDense: true,
            ),
            items: [
              const DropdownMenuItem<String?>(
                value: null,
                child: Text('+ Create New Dog Profile'),
              ),
              ...widget.existingDogs.map(
                (d) => DropdownMenuItem<String?>(
                  value: d.id as String,
                  child: Text('Update ${d.callName} (${d.breed})'),
                ),
              ),
            ],
            onChanged: (v) => setState(() => _selectedDogId = v),
          ),
          const SizedBox(height: 10),
        ],
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _callNameEditCtrl,
                decoration: const InputDecoration(labelText: 'Call Name', border: OutlineInputBorder(), isDense: true),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _akcEditCtrl,
                decoration: const InputDecoration(labelText: 'AKC / Reg #', border: OutlineInputBorder(), isDense: true),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _regNameEditCtrl,
          decoration: const InputDecoration(labelText: 'Registered Name', border: OutlineInputBorder(), isDense: true),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _sireEditCtrl,
                decoration: const InputDecoration(labelText: 'Sire', border: OutlineInputBorder(), isDense: true),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _damEditCtrl,
                decoration: const InputDecoration(labelText: 'Dam', border: OutlineInputBorder(), isDense: true),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _chicEditCtrl,
          decoration: const InputDecoration(labelText: 'CHIC #', border: OutlineInputBorder(), isDense: true),
        ),
        if (healthItems.isNotEmpty) ...[
          const Divider(height: 20),
          Text(
            'Pulled Health & Clearance Records (${healthItems.length}):',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          ...healthItems.map((h) => Text('• ${h['title']}: ${h['result_value']}')),
        ],
        const SizedBox(height: 16),
        SizedBox(
          height: 48,
          child: FilledButton.icon(
            onPressed: _saving
                ? null
                : () async {
                    setState(() => _saving = true);
                    try {
                      final out = Map<String, dynamic>.from(_previewResult!);
                      out['call_name'] = _callNameEditCtrl.text.trim();
                      out['registered_name'] = _regNameEditCtrl.text.trim();
                      out['akc_number'] = _akcEditCtrl.text.trim();
                      out['chic_number'] = _chicEditCtrl.text.trim();
                      out['sire_name'] = _sireEditCtrl.text.trim();
                      out['dam_name'] = _damEditCtrl.text.trim();
                      await widget.onImportConfirmed(out, _selectedDogId);
                      if (ctx.mounted) Navigator.pop(ctx);
                    } finally {
                      if (mounted) setState(() => _saving = false);
                    }
                  },
            icon: const Icon(Icons.check_circle),
            label: const Text('Save Pulled Records to Title Quest'),
          ),
        ),
      ],
    );
  }
}