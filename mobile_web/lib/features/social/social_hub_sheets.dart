import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/api_client.dart';
import '../../core/theme.dart';

class SocialLinksModel {
  String facebook;
  String x;
  String bluesky;
  String tiktok;
  String youtube;

  SocialLinksModel({
    this.facebook = '',
    this.x = '',
    this.bluesky = '',
    this.tiktok = '',
    this.youtube = '',
  });

  factory SocialLinksModel.fromMap(Map<String, dynamic>? map) {
    if (map == null) return SocialLinksModel();
    return SocialLinksModel(
      facebook: (map['facebook'] ?? '').toString(),
      x: (map['x'] ?? '').toString(),
      bluesky: (map['bluesky'] ?? '').toString(),
      tiktok: (map['tiktok'] ?? '').toString(),
      youtube: (map['youtube'] ?? '').toString(),
    );
  }

  Map<String, String> toMap() => {
        'facebook': facebook.trim(),
        'x': x.trim(),
        'bluesky': bluesky.trim(),
        'tiktok': tiktok.trim(),
        'youtube': youtube.trim(),
      };

  bool get hasAny =>
      facebook.trim().isNotEmpty ||
      x.trim().isNotEmpty ||
      bluesky.trim().isNotEmpty ||
      tiktok.trim().isNotEmpty ||
      youtube.trim().isNotEmpty;

  SocialLinksModel mergeFallback(SocialLinksModel fallback) {
    return SocialLinksModel(
      facebook: facebook.trim().isNotEmpty ? facebook : fallback.facebook,
      x: x.trim().isNotEmpty ? x : fallback.x,
      bluesky: bluesky.trim().isNotEmpty ? bluesky : fallback.bluesky,
      tiktok: tiktok.trim().isNotEmpty ? tiktok : fallback.tiktok,
      youtube: youtube.trim().isNotEmpty ? youtube : fallback.youtube,
    );
  }
}

String normalizeSocialUrl(String platform, String raw) {
  final v = raw.trim();
  if (v.isEmpty) return '';
  if (v.startsWith('http://') || v.startsWith('https://')) return v;
  final handle = v.startsWith('@') ? v.substring(1) : v;
  switch (platform) {
    case 'facebook':
      return 'https://facebook.com/$handle';
    case 'x':
      return 'https://x.com/$handle';
    case 'bluesky':
      return handle.contains('.')
          ? 'https://bsky.app/profile/$handle'
          : 'https://bsky.app/profile/$handle.bsky.social';
    case 'tiktok':
      return 'https://tiktok.com/@$handle';
    case 'youtube':
      return 'https://youtube.com/@$handle';
    default:
      return v;
  }
}

Future<void> launchExternalLink(BuildContext context, String rawUrl) async {
  if (rawUrl.isEmpty) return;
  final uri = Uri.tryParse(rawUrl);
  if (uri == null) return;
  final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Could not open $rawUrl')),
    );
  }
}

/// Compact row of clickable social feed badges (Facebook, X, Bluesky, TikTok, YouTube)
class SocialFeedRow extends StatelessWidget {
  final SocialLinksModel links;
  final VoidCallback? onEditTap;
  final VoidCallback? onCreatePostTap;

  const SocialFeedRow({
    super.key,
    required this.links,
    this.onEditTap,
    this.onCreatePostTap,
  });

  @override
  Widget build(BuildContext context) {
    final entries = <Map<String, dynamic>>[
      if (links.facebook.isNotEmpty)
        {'key': 'facebook', 'label': 'Facebook', 'color': const Color(0xFF1877F2), 'url': normalizeSocialUrl('facebook', links.facebook)},
      if (links.x.isNotEmpty)
        {'key': 'x', 'label': 'X', 'color': const Color(0xFF0F172A), 'url': normalizeSocialUrl('x', links.x)},
      if (links.bluesky.isNotEmpty)
        {'key': 'bluesky', 'label': 'Bluesky', 'color': const Color(0xFF0285FF), 'url': normalizeSocialUrl('bluesky', links.bluesky)},
      if (links.tiktok.isNotEmpty)
        {'key': 'tiktok', 'label': 'TikTok', 'color': const Color(0xFF111827), 'url': normalizeSocialUrl('tiktok', links.tiktok)},
      if (links.youtube.isNotEmpty)
        {'key': 'youtube', 'label': 'YouTube', 'color': const Color(0xFFDC2626), 'url': normalizeSocialUrl('youtube', links.youtube)},
    ];

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        ...entries.map((e) {
          final color = e['color'] as Color;
          return InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => launchExternalLink(context, e['url'] as String),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: color.withValues(alpha: 0.3)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.open_in_new, size: 12, color: color),
                  const SizedBox(width: 4),
                  Text(
                    e['label'] as String,
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color),
                  ),
                ],
              ),
            ),
          );
        }),
        if (onEditTap != null)
          ActionChip(
            avatar: const Icon(Icons.link, size: 14),
            label: Text(entries.isEmpty ? 'Add Social Feeds' : 'Edit Links', style: const TextStyle(fontSize: 11)),
            onPressed: onEditTap,
          ),
        if (onCreatePostTap != null)
          ActionChip(
            backgroundColor: TitleQuestTheme.goldLight,
            avatar: const Icon(Icons.auto_awesome, size: 14, color: TitleQuestTheme.goldAccent),
            label: const Text('Canva Post', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
            onPressed: onCreatePostTap,
          ),
      ],
    );
  }
}

/// Modal Sheet to edit Facebook, X, Bluesky, TikTok & YouTube links for a Dog or Kennel
class SocialLinksEditorSheet extends StatefulWidget {
  final TitleQuestApi api;
  final String scope; // "dog" or "kennel"
  final String targetId;
  final String title;
  final SocialLinksModel initialLinks;
  final bool initialFallback;
  final void Function(SocialLinksModel updated, bool fallback) onSaved;

  const SocialLinksEditorSheet({
    super.key,
    required this.api,
    required this.scope,
    required this.targetId,
    required this.title,
    required this.initialLinks,
    this.initialFallback = true,
    required this.onSaved,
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
  late bool _fallback;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _fbCtrl = TextEditingController(text: widget.initialLinks.facebook);
    _xCtrl = TextEditingController(text: widget.initialLinks.x);
    _bskyCtrl = TextEditingController(text: widget.initialLinks.bluesky);
    _ttCtrl = TextEditingController(text: widget.initialLinks.tiktok);
    _ytCtrl = TextEditingController(text: widget.initialLinks.youtube);
    _fallback = widget.initialFallback;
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
            Text(widget.title, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            const Text(
              'Enter handles (@name) or full URLs to link directly to your feeds and auto-tag social posts.',
              style: TextStyle(fontSize: 12, color: Colors.blueGrey),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _fbCtrl,
              decoration: const InputDecoration(labelText: 'Facebook Page / Profile URL or Handle', prefixIcon: Icon(Icons.facebook)),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _xCtrl,
              decoration: const InputDecoration(labelText: 'X (Twitter) Handle or URL', prefixIcon: Icon(Icons.alternate_email)),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _bskyCtrl,
              decoration: const InputDecoration(labelText: 'Bluesky Handle (e.g., @pippa.bsky.social)', prefixIcon: Icon(Icons.cloud_outlined)),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _ttCtrl,
              decoration: const InputDecoration(labelText: 'TikTok Handle (@username)', prefixIcon: Icon(Icons.music_note)),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _ytCtrl,
              decoration: const InputDecoration(labelText: 'YouTube Channel / Run Playlist URL', prefixIcon: Icon(Icons.play_circle_outline)),
            ),
            if (widget.scope == 'kennel') ...[
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Use Owner/Trainer socials as fallback for dogs', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                subtitle: const Text('Automatically applies when a dog has no dedicated social account', style: TextStyle(fontSize: 11)),
                value: _fallback,
                onChanged: (v) => setState(() => _fallback = v),
              ),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton.icon(
                icon: const Icon(Icons.save),
                label: Text(_saving ? 'Saving...' : 'Save Social Links'),
                onPressed: _saving
                    ? null
                    : () async {
                        setState(() => _saving = true);
                        final updated = SocialLinksModel(
                          facebook: _fbCtrl.text,
                          x: _xCtrl.text,
                          bluesky: _bskyCtrl.text,
                          tiktok: _ttCtrl.text,
                          youtube: _ytCtrl.text,
                        );
                        try {
                          await widget.api.saveSocialLinks(
                            scope: widget.scope,
                            targetId: widget.targetId,
                            fallbackToKennelSocial: _fallback,
                            links: updated.toMap(),
                          );
                        } catch (_) {}
                        widget.onSaved(updated, _fallback);
                        if (context.mounted) Navigator.pop(context);
                      },
              ),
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
  String _selectedPlatform = 'facebook';
  final _canvaTokenCtrl = TextEditingController();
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
      text: '🏆 ${widget.dogName} (${widget.registeredName}) — Chasing ${widget.titleCode} (${widget.titleName})!\n'
          '📊 ${widget.statsSummary}\n'
          '🐾 ${widget.kennelName}\n\n'
          '#TitleQuest #AKCDogSports #ShowDog',
    );
    _refreshCanvaStatus();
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
    String url;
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
        SnackBar(content: Text('Post caption copied to clipboard! Opening ${_selectedPlatform.toUpperCase()}...')),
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
                const Icon(Icons.auto_awesome, color: TitleQuestTheme.goldAccent),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text('Title Brag & Canva Studio', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                ),
                IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
              ],
            ),
            const SizedBox(height: 8),
            // One-Tap Canva Connect OAuth Status Banner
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
                      child: Text(_checkingStatus ? '...' : 'Connect Canva'),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            // Live Brag Card Graphic Preview
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [TitleQuestTheme.navyPrimary, TitleQuestTheme.royalBlue],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: TitleQuestTheme.goldAccent, width: 1.5),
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
                          color: TitleQuestTheme.goldAccent,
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
                  Text(
                    widget.registeredName,
                    style: const TextStyle(color: Color(0xFFFDE68A), fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    widget.statsSummary,
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            const Text('Target Social Platform', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: [
                for (final p in [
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
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: TitleQuestTheme.royalBlue),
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
                    icon: const Icon(Icons.brush, size: 18),
                    label: Text(_loadingCanva ? 'Opening...' : 'Edit in Canva'),
                    onPressed: _loadingCanva ? null : _launchCanvaEditor,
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