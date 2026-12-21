import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api_client.dart';

class SocialLinksModel {
  final String facebook;
  final String x;
  final String bluesky;
  final String tiktok;
  final String youtube;

  const SocialLinksModel({
    this.facebook = '',
    this.x = '',
    this.bluesky = '',
    this.tiktok = '',
    this.youtube = '',
  });

  factory SocialLinksModel.fromMap(Map<dynamic, dynamic>? map) {
    if (map == null) return const SocialLinksModel();
    return SocialLinksModel(
      facebook: (map['facebook'] ?? '').toString(),
      x: (map['x'] ?? '').toString(),
      bluesky: (map['bluesky'] ?? '').toString(),
      tiktok: (map['tiktok'] ?? '').toString(),
      youtube: (map['youtube'] ?? '').toString(),
    );
  }

  Map<String, String> toMap() => <String, String>{
        'facebook': facebook,
        'x': x,
        'bluesky': bluesky,
        'tiktok': tiktok,
        'youtube': youtube,
      };
}

Future<void> launchExternalLink(BuildContext context, String rawUrl) async {
  final trimmed = rawUrl.trim();
  if (trimmed.isEmpty) return;
  final uri = Uri.tryParse(trimmed.startsWith('http') ? trimmed : 'https://$trimmed');
  if (uri == null) return;
  final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Could not open $trimmed')),
    );
  }
}

/// Reusable clickable chips for Facebook, X, Bluesky, TikTok, and YouTube
class SocialFeedRow extends StatelessWidget {
  final SocialLinksModel links;
  final VoidCallback? onEdit;
  final VoidCallback? onEditTap;

  const SocialFeedRow({
    super.key,
    required this.links,
    this.onEdit,
    this.onEditTap,
  });

  @override
  Widget build(BuildContext context) {
    final entries = <Map<String, String>>[
      {'label': 'Facebook', 'url': links.facebook},
      {'label': 'X', 'url': links.x},
      {'label': 'Bluesky', 'url': links.bluesky},
      {'label': 'TikTok', 'url': links.tiktok},
      {'label': 'YouTube', 'url': links.youtube},
    ].where((e) => e['url']!.trim().isNotEmpty).toList();

    return Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (entries.isEmpty)
          const Text(
            'No social links configured yet.',
            style: TextStyle(fontSize: 12, color: Colors.blueGrey),
          )
        else
          ...entries.map(
            (e) => ActionChip(
              visualDensity: VisualDensity.compact,
              avatar: const Icon(Icons.open_in_new, size: 14),
              label: Text(e['label']!, style: const TextStyle(fontSize: 12)),
              onPressed: () => launchExternalLink(context, e['url']!),
            ),
          ),
        if (onEdit != null || onEditTap != null)
          TextButton.icon(
            onPressed: onEdit ?? onEditTap,
            icon: const Icon(Icons.edit, size: 14),
            label: const Text('Edit Links', style: TextStyle(fontSize: 12)),
          ),
      ],
    );
  }
}

/// Configures Facebook, X, Bluesky, TikTok, and YouTube links for Kennel or Dog
class SocialLinksEditorSheet extends StatefulWidget {
  final TitleQuestApi? api;
  final String scope; // 'kennel' or 'dog'
  final String targetId;
  final String title;
  final SocialLinksModel initialLinks;
  final bool initialFallback;
  final void Function(SocialLinksModel links, bool fallbackToKennel)? onSaved;

  const SocialLinksEditorSheet({
    super.key,
    this.api,
    this.scope = 'kennel',
    this.targetId = 'default',
    this.title = 'Social Feed Links',
    this.initialLinks = const SocialLinksModel(),
    this.initialFallback = true,
    this.onSaved,
  });

  @override
  State<SocialLinksEditorSheet> createState() => _SocialLinksEditorSheetState();
}

class _SocialLinksEditorSheetState extends State<SocialLinksEditorSheet> {
  late final TextEditingController _fbCtrl;
  late final TextEditingController _xCtrl;
  late final TextEditingController _bskyCtrl;
  late final TextEditingController _ttCtrl;
  late final TextEditingController _ytCtrl;
  late bool _fallbackToKennel;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _fbCtrl = TextEditingController(text: widget.initialLinks.facebook);
    _xCtrl = TextEditingController(text: widget.initialLinks.x);
    _bskyCtrl = TextEditingController(text: widget.initialLinks.bluesky);
    _ttCtrl = TextEditingController(text: widget.initialLinks.tiktok);
    _ytCtrl = TextEditingController(text: widget.initialLinks.youtube);
    _fallbackToKennel = widget.initialFallback;
  }

  @override
  void dispose() {
    _fbCtrl.dispose();
    _xCtrl.dispose();
    _bskyCtrl.dispose();
    _ttCtrl.dispose();
    _ytCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final updated = SocialLinksModel(
      facebook: _fbCtrl.text.trim(),
      x: _xCtrl.text.trim(),
      bluesky: _bskyCtrl.text.trim(),
      tiktok: _ttCtrl.text.trim(),
      youtube: _ytCtrl.text.trim(),
    );
    try {
      final api = widget.api ?? TitleQuestApi();
      await api.saveSocialLinks(
        scope: widget.scope,
        targetId: widget.targetId,
        fallbackToKennelSocial: _fallbackToKennel,
        links: updated.toMap(),
      );
      widget.onSaved?.call(updated, _fallbackToKennel);
      if (mounted) Navigator.pop(context, updated);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save social links: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.title,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(controller: _fbCtrl, decoration: const InputDecoration(labelText: 'Facebook URL / Page', border: OutlineInputBorder(), isDense: true)),
            const SizedBox(height: 8),
            TextField(controller: _xCtrl, decoration: const InputDecoration(labelText: 'X (Twitter) URL / @handle', border: OutlineInputBorder(), isDense: true)),
            const SizedBox(height: 8),
            TextField(controller: _bskyCtrl, decoration: const InputDecoration(labelText: 'Bluesky URL / @handle', border: OutlineInputBorder(), isDense: true)),
            const SizedBox(height: 8),
            TextField(controller: _ttCtrl, decoration: const InputDecoration(labelText: 'TikTok URL / @handle', border: OutlineInputBorder(), isDense: true)),
            const SizedBox(height: 8),
            TextField(controller: _ytCtrl, decoration: const InputDecoration(labelText: 'YouTube Channel URL', border: OutlineInputBorder(), isDense: true)),
            if (widget.scope == 'dog') ...[
              const SizedBox(height: 6),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text('Use Kennel socials as fallback when a dog has no dedicated page', style: TextStyle(fontSize: 12.5)),
                value: _fallbackToKennel,
                onChanged: (v) => setState(() => _fallbackToKennel = v),
              ),
            ],
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.save),
              label: Text(_saving ? 'Saving...' : 'Save Social Links'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Social Post & Canva Connect Studio Modal
class CanvaPostStudioSheet extends StatefulWidget {
  final TitleQuestApi? api;
  final String userKey;
  final String dogName;
  final String registeredName;
  final String titleCode;
  final String titleName;
  final String statsSummary;
  final String kennelName;
  final SocialLinksModel effectiveLinks;

  const CanvaPostStudioSheet({
    super.key,
    this.api,
    this.userKey = 'default',
    required this.dogName,
    required this.registeredName,
    required this.titleCode,
    required this.titleName,
    required this.statsSummary,
    required this.kennelName,
    required this.effectiveLinks,
  });

  @override
  State<CanvaPostStudioSheet> createState() => _CanvaPostStudioSheetState();
}

class _CanvaPostStudioSheetState extends State<CanvaPostStudioSheet> {
  static const Color _navy = Color(0xFF0F172A);
  static const Color _royal = Color(0xFF1E3A8A);
  static const Color _gold = Color(0xFFD97706);

  String _selectedPlatform = 'facebook';
  final TextEditingController _canvaTokenCtrl = TextEditingController();
  late final TextEditingController _captionCtrl;

  bool _loadingCanva = false;
  bool _checkingStatus = false;
  bool _canvaConfigured = false;
  bool _canvaConnected = false;
  bool _showAdvancedOAuth = false;

  @override
  void initState() {
    super.initState();
    _captionCtrl = TextEditingController(
      text: '🏆 ${widget.dogName}'
          '${widget.registeredName.isNotEmpty ? " (${widget.registeredName})" : ""}'
          ' — Chasing ${widget.titleCode} (${widget.titleName})!\n'
          '📊 ${widget.statsSummary}\n'
          '🐾 ${widget.kennelName}\n\n'
          '#K9Atlas #AKCDogSports #ShowDog',
    );
    _refreshCanvaStatus();
  }

  @override
  void dispose() {
    _canvaTokenCtrl.dispose();
    _captionCtrl.dispose();
    super.dispose();
  }

  Future<void> _refreshCanvaStatus() async {
    final api = widget.api ?? TitleQuestApi();
    setState(() => _checkingStatus = true);
    try {
      final st = await api.fetchCanvaStatus(userKey: widget.userKey);
      if (mounted) {
        setState(() {
          _canvaConfigured = st['canva_connect_configured'] == true;
          _canvaConnected = st['connected'] == true;
        });
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _checkingStatus = false);
    }
  }

  Future<void> _connectCanvaAccount() async {
    final api = widget.api ?? TitleQuestApi();
    setState(() => _checkingStatus = true);
    try {
      final authData = await api.fetchCanvaAuthUrl(userKey: widget.userKey);
      final authUrl = (authData['auth_url'] ?? '').toString();
      if (authUrl.isNotEmpty && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Complete Canva sign-in in your browser, then tap Refresh Status.'),
          ),
        );
        await launchExternalLink(context, authUrl);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Canva Connect: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _checkingStatus = false);
    }
  }

  Future<void> _launchCanvaEditor() async {
    final api = widget.api ?? TitleQuestApi();
    setState(() => _loadingCanva = true);
    await Clipboard.setData(ClipboardData(text: _captionCtrl.text));

    String editUrl = 'https://www.canva.com/create/social-media-graphics/';
    String modeLabel = 'Canva Editor';
    try {
      final res = await api.createCanvaSocialPost(
        userKey: widget.userKey,
        dogName: widget.dogName,
        registeredName: widget.registeredName,
        titleCode: widget.titleCode,
        titleName: widget.titleName,
        statsSummary: widget.statsSummary,
        kennelName: widget.kennelName,
        platform: _selectedPlatform,
        links: widget.effectiveLinks.toMap(),
        canvaToken: _canvaTokenCtrl.text.trim(),
      );
      editUrl = (res['canva_edit_url'] ?? editUrl).toString();
      final mode = (res['mode'] ?? '').toString();
      if (mode == 'canva_connect_autofill') {
        modeLabel = 'Canva Brand Template Autofill';
      } else if (mode == 'canva_connect_design' || mode == 'canva_connect_api') {
        modeLabel = 'Canva Connect Design';
      }
    } catch (_) {}

    if (mounted) {
      setState(() => _loadingCanva = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Caption copied! Opening $modeLabel...')),
      );
      await launchExternalLink(context, editUrl);
    }
  }

  Future<void> _postToPlatform() async {
    await Clipboard.setData(ClipboardData(text: _captionCtrl.text));
    final encoded = Uri.encodeComponent(_captionCtrl.text);
    final String url;
    switch (_selectedPlatform) {
      case 'x':
        url = 'https://x.com/intent/tweet?text=$encoded';
        break;
      case 'bluesky':
        url = 'https://bsky.app/intent/compose?text=$encoded';
        break;
      case 'tiktok':
        url = 'https://www.tiktok.com/upload';
        break;
      case 'youtube':
        url = 'https://studio.youtube.com/';
        break;
      default:
        url = 'https://www.facebook.com/';
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Caption copied! Opening ${_selectedPlatform.toUpperCase()}...')),
      );
      await launchExternalLink(context, url);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.auto_awesome, color: _gold),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Title Brag & Canva Studio',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: _canvaConnected ? const Color(0xFFECFDF5) : const Color(0xFFF0FDFA),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: _canvaConnected ? const Color(0xFF6EE7B7) : const Color(0xFF99F6E4),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    _canvaConnected ? Icons.verified_user : Icons.brush,
                    color: _canvaConnected ? const Color(0xFF059669) : const Color(0xFF0D9488),
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _canvaConnected
                              ? 'Canva Account Connected'
                              : (_canvaConfigured ? 'Connect Your Canva Account' : 'Canva Quick-Launch Ready'),
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                        ),
                        Text(
                          _canvaConnected
                              ? 'Autofills dog & title stats straight into a new Canva design.'
                              : 'Link Canva once to auto-create sized brag graphics in your account.',
                          style: const TextStyle(fontSize: 11, color: Colors.blueGrey),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (_canvaConnected)
                    IconButton(
                      tooltip: 'Refresh Canva connection status',
                      onPressed: _checkingStatus ? null : _refreshCanvaStatus,
                      icon: const Icon(Icons.refresh, size: 18),
                    )
                  else
                    FilledButton.tonal(
                      onPressed: _checkingStatus ? null : _connectCanvaAccount,
                      child: const SizedBox.shrink(),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [_navy, _royal],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: _gold, width: 1.5),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: _gold,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'GOAL: ${widget.titleCode}',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 11),
                        ),
                      ),
                      Text(
                        widget.kennelName,
                        style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    widget.dogName,
                    style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800),
                  ),
                  if (widget.registeredName.isNotEmpty)
                    Text(
                      widget.registeredName,
                      style: const TextStyle(color: Color(0xFFFDE68A), fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  const SizedBox(height: 8),
                  Text(widget.statsSummary, style: const TextStyle(color: Colors.white, fontSize: 13)),
                ],
              ),
            ),
            const SizedBox(height: 14),
            const Text('Target Social Platform', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final p in const [
                  {'id': 'facebook', 'label': 'Facebook'},
                  {'id': 'x', 'label': 'X'},
                  {'id': 'bluesky', 'label': 'Bluesky'},
                  {'id': 'tiktok', 'label': 'TikTok'},
                  {'id': 'youtube', 'label': 'YouTube'},
                ])
                  ChoiceChip(
                    label: Text(p['label']!),
                    selected: _selectedPlatform == p['id'],
                    onSelected: (_) => setState(() => _selectedPlatform = p['id']!),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _captionCtrl,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Post Caption (Auto-copied when launching Canva or Social)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                InkWell(
                  onTap: () => setState(() => _showAdvancedOAuth = !_showAdvancedOAuth),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      _showAdvancedOAuth ? '▾ Hide Manual Token' : '▸ Manual Bearer Token (Optional)',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _royal),
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: _checkingStatus ? null : _refreshCanvaStatus,
                  icon: const Icon(Icons.sync, size: 15),
                  label: const Text('Refresh Status', style: TextStyle(fontSize: 12)),
                ),
              ],
            ),
            if (_showAdvancedOAuth) ...[
              const SizedBox(height: 6),
              TextField(
                controller: _canvaTokenCtrl,
                decoration: const InputDecoration(
                  labelText: 'Canva Connect Bearer Token',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: const Color(0xFF00C4CC)),
                    icon: const Padding(padding: EdgeInsets.all(8), child: Image(image: AssetImage('assets/icons/canva_icon.png'), width: 20, height: 20, fit: BoxFit.contain)),
                    label: Text(_loadingCanva ? 'Opening...' : (_canvaConnected ? 'Edit in Canva' : 'Connect Canva')),
                    onPressed: _loadingCanva ? null : (_canvaConnected ? _launchCanvaEditor : _connectCanvaAccount),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    icon: const Icon(Icons.send, size: 18),
                    label: Text('Post to ${_selectedPlatform.toUpperCase()}'),
                    onPressed: _postToPlatform,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}