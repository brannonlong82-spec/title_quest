import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api_client.dart';
import '../../models/dog_profile.dart';
import 'social_hub_sheets.dart';

class _PlatformDef {
  final String id;
  final String label;
  final String hint;
  final String connectUrl;
  final String postUrl;
  final IconData icon;
  final Color color;

  const _PlatformDef({
    required this.id,
    required this.label,
    required this.hint,
    required this.connectUrl,
    required this.postUrl,
    required this.icon,
    required this.color,
  });
}

class SocialMediaView extends StatefulWidget {
  final TitleQuestApi? api;
  final List<DogProfile> dogs;
  final String kennelName;

  const SocialMediaView({
    super.key,
    this.api,
    required this.dogs,
    this.kennelName = 'K9 Atlas',
  });

  @override
  State<SocialMediaView> createState() => _SocialMediaViewState();
}

class _SocialMediaViewState extends State<SocialMediaView> {
  String _profileCategory = 'dogs'; // 'dogs' or 'people'

  static const Color _royalBlue = Color(0xFF1E3A8A);
  static const Color _navy = Color(0xFF0F172A);
  static const Color _gold = Color(0xFFD97706);

  static const Set<String> _livePlatforms = <String>{'bluesky', 'facebook', 'instagram', 'tiktok', 'youtube', 'x'};

  static const List<_PlatformDef> _platforms = <_PlatformDef>[
    _PlatformDef(
      id: 'facebook',
      label: 'Facebook',
      hint: 'https://facebook.com/yourpage',
      connectUrl: 'https://www.facebook.com/',
      postUrl: 'https://www.facebook.com/',
      icon: Icons.facebook,
      color: Color(0xFF1877F2),
    ),
    _PlatformDef(
      id: 'tiktok',
      label: 'TikTok',
      hint: '@yourhandle',
      connectUrl: 'https://www.tiktok.com/',
      postUrl: 'https://www.tiktok.com/upload',
      icon: Icons.music_note,
      color: Color(0xFF0F172A),
    ),
    _PlatformDef(
      id: 'reddit',
      label: 'Reddit',
      hint: 'u/yourhandle or r/subreddit',
      connectUrl: 'https://www.reddit.com/',
      postUrl: 'https://www.reddit.com/submit',
      icon: Icons.forum_outlined,
      color: Color(0xFFFF4500),
    ),
    _PlatformDef(
      id: 'bluesky',
      label: 'Bluesky',
      hint: '@yourhandle.bsky.social',
      connectUrl: 'https://bsky.app/',
      postUrl: 'https://bsky.app/intent/compose',
      icon: Icons.cloud_outlined,
      color: Color(0xFF0085FF),
    ),
    _PlatformDef(
      id: 'x',
      label: 'X',
      hint: '@yourhandle',
      connectUrl: 'https://x.com/',
      postUrl: 'https://x.com/intent/tweet',
      icon: Icons.alternate_email,
      color: Color(0xFF111827),
    ),
    _PlatformDef(
      id: 'instagram',
      label: 'Instagram',
      hint: '@yourhandle',
      connectUrl: 'https://www.instagram.com/',
      postUrl: 'https://www.instagram.com/',
      icon: Icons.camera_alt_outlined,
      color: Color(0xFFE1306C),
    ),
    _PlatformDef(
      id: 'youtube',
      label: 'YouTube',
      hint: 'https://youtube.com/@yourchannel',
      connectUrl: 'https://studio.youtube.com/',
      postUrl: 'https://studio.youtube.com/',
      icon: Icons.smart_display_outlined,
      color: Color(0xFFFF0000),
    ),
  ];

  /// Role / Subject key: `dog:<id>`, 'role:owner', 'role:breeder', or 'role:trainer'
  String _selectedProfileKey = 'role:owner';

  /// Connected account handle/URL per profileKey -> platformId -> value
  final Map<String, Map<String, String>> _connectedByProfile = <String, Map<String, String>>{};

  /// Which platforms are checked for the current post
  final Set<String> _selectedPostTargets = <String>{};

  late final TextEditingController _captionCtrl;
  bool _loadingLinks = false;

  @override
  void initState() {
    super.initState();
    if (widget.dogs.isNotEmpty) {
      _selectedProfileKey = 'dog:${widget.dogs.first.id}';
      _seedDogSocials(widget.dogs.first);
    }
    _captionCtrl = TextEditingController(text: _buildDefaultCaption());
    _loadProfileLinks(_selectedProfileKey);
  }

  @override
  void dispose() {
    _captionCtrl.dispose();
    super.dispose();
  }

  void _seedDogSocials(DogProfile d) {
    final existing = _connectedByProfile.putIfAbsent('dog:${d.id}', () => <String, String>{});
    d.socials.forEach((k, v) {
      final clean = v.trim();
      if (clean.isNotEmpty) {
        existing.putIfAbsent(k.toLowerCase(), () => clean);
      }
    });
  }

  DogProfile? get _activeDog {
    if (!_selectedProfileKey.startsWith('dog:')) return null;
    final id = _selectedProfileKey.substring(4);
    for (final d in widget.dogs) {
      if (d.id == id) return d;
    }
    return null;
  }

  String get _activeProfileLabel {
    final dog = _activeDog;
    if (dog != null) return dog.callName;
    switch (_selectedProfileKey) {
      case 'role:breeder':
        return 'Breeder';
      case 'role:owner':
        return 'Owner';
      case 'role:trainer':
        return 'Trainer';
      default:
        return widget.kennelName;
    }
  }

  Map<String, String> get _currentConnections =>
      _connectedByProfile.putIfAbsent(_selectedProfileKey, () => <String, String>{});

  String _buildDefaultCaption() {
    final dog = _activeDog;
    if (dog != null) {
      final isConf = dog.activeSport.toLowerCase() == 'conformation';
      final stats = isConf
          ? '${dog.earned}/${dog.requiredCount} Pts • ${dog.majorsEarned}/2 Majors • ${dog.showsEntered} Shows'
          : '${dog.earned}/${dog.requiredCount} Legs • ${dog.showsEntered} Trials';
      return '🏆 ${dog.callName}'
          '${dog.registeredName.isNotEmpty ? " (${dog.registeredName})" : ""}'
          ' — Chasing ${dog.targetCode} (${dog.targetName})!\n'
          '📊 $stats\n'
          '🐾 ${widget.kennelName}\n\n'
          '#K9Atlas #AKCDogSports #ShowDog';
    }
    return '🐾 Updates from $_activeProfileLabel at ${widget.kennelName}!\n\n#K9Atlas #AKCDogSports';
  }

  Future<void> _loadProfileLinks(String profileKey) async {
    final api = widget.api;
    if (api == null) return;
    setState(() => _loadingLinks = true);
    try {
      final bool isDog = profileKey.startsWith('dog:');
      final String scope = isDog ? 'dog' : 'kennel';
      final String targetId = isDog ? profileKey.substring(4) : profileKey;
      final res = await api.fetchSocialLinks(scope: scope, targetId: targetId);
      try {
        final oauthRes = await api.fetchSocialConnections(profileKey: profileKey);
        final rawConns = oauthRes['connections'];
        if (rawConns is Map && mounted) {
          final target = _connectedByProfile.putIfAbsent(profileKey, () => <String, String>{});
          rawConns.forEach((k, v) {
            if (v is Map && v['connected'] == true) {
              final h = (v['account_handle'] ?? 'connected').toString().trim();
              target[k.toString().toLowerCase()] = h.isNotEmpty ? h : 'connected';
            }
          });
        }
      } catch (_) {}
      final rawLinks = res['links'];
      if (rawLinks is Map && mounted) {
        final target = _connectedByProfile.putIfAbsent(profileKey, () => <String, String>{});
        rawLinks.forEach((k, v) {
          final val = (v ?? '').toString().trim();
          if (val.isNotEmpty) {
            target[k.toString().toLowerCase()] = val;
          }
        });
        setState(() {});
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingLinks = false);
    }
  }

  Future<void> _saveProfileLinks(String profileKey) async {
    final api = widget.api;
    if (api == null) return;
    try {
      final bool isDog = profileKey.startsWith('dog:');
      final String scope = isDog ? 'dog' : 'kennel';
      final String targetId = isDog ? profileKey.substring(4) : profileKey;
      await api.saveSocialLinks(
        scope: scope,
        targetId: targetId,
        fallbackToKennelSocial: true,
        links: _currentConnections,
      );
    } catch (_) {}
  }


  Future<void> _handleBlueskyConnect(_PlatformDef p) async {
    final currentVal = _currentConnections[p.id] ?? '';
    final handleCtrl = TextEditingController(
      text: currentVal == 'connected' ? '' : currentVal,
    );
    final pwCtrl = TextEditingController();

    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(p.icon, color: p.color, size: 22),
            const SizedBox(width: 8),
            Text(currentVal.isNotEmpty ? 'Manage Bluesky' : 'Connect Bluesky'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Enter your Bluesky handle and an App Password (from Bluesky Settings → Privacy and security → App passwords) to enable direct posting.',
              style: TextStyle(fontSize: 12.5, color: Colors.blueGrey),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: handleCtrl,
              decoration: const InputDecoration(
                labelText: 'Bluesky Handle',
                hintText: 'yourdog.bsky.social',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: pwCtrl,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'App Password',
                hintText: 'xxxx-xxxx-xxxx-xxxx',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ],
        ),
        actions: [
          if (currentVal.isNotEmpty)
            TextButton(
              style: TextButton.styleFrom(foregroundColor: Colors.red.shade700),
              onPressed: () => Navigator.pop(ctx, 'disconnect'),
              child: const Text('Disconnect'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'connect'),
            child: const Text('Connect'),
          ),
        ],
      ),
    );

    final handle = handleCtrl.text.trim();
    final appPw = pwCtrl.text.trim();
    handleCtrl.dispose();
    pwCtrl.dispose();

    if (action == null) return;
    final api = widget.api;
    if (action == 'disconnect') {
      if (api != null) {
        try {
          await api.disconnectSocialPlatform(profileKey: _selectedProfileKey, platform: 'bluesky');
        } catch (_) {}
      }
      setState(() {
        _currentConnections.remove('bluesky');
        _selectedPostTargets.remove('bluesky');
      });
      await _saveProfileLinks(_selectedProfileKey);
      return;
    }

    if (handle.isEmpty || appPw.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Both handle and App Password are required.')),
        );
      }
      return;
    }

    if (api == null) return;
    try {
      final res = await api.connectBluesky(
        profileKey: _selectedProfileKey,
        handle: handle,
        appPassword: appPw,
      );
      final savedHandle = (res['account_handle'] ?? handle).toString();
      setState(() {
        _currentConnections['bluesky'] = savedHandle;
        _selectedPostTargets.add('bluesky');
      });
      await _saveProfileLinks(_selectedProfileKey);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Connected Bluesky as $savedHandle for direct posting!')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Bluesky connection failed: $e')),
        );
      }
    }
  }

  Future<void> _handleConnectTap(_PlatformDef p) async {
    if (p.id == 'bluesky') {
      await _handleBlueskyConnect(p);
      return;
    }
    if (!_livePlatforms.contains(p.id)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Direct ${p.label} connection is coming soon and will be enabled automatically as it becomes available.',
            ),
          ),
        );
      }
      return;
    }
    final currentVal = _currentConnections[p.id] ?? '';
    final ctrl = TextEditingController(text: currentVal);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(p.icon, color: p.color, size: 22),
            const SizedBox(width: 8),
            Text(currentVal.isNotEmpty ? 'Manage ${p.label}' : 'Connect ${p.label}'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Link ${p.label} for $_activeProfileLabel.',
              style: const TextStyle(fontSize: 13, color: Colors.blueGrey),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: ctrl,
              decoration: InputDecoration(
                labelText: '${p.label} Handle or Profile URL',
                hintText: p.hint,
                border: const OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ],
        ),
        actions: [
          if (currentVal.isNotEmpty)
            TextButton(
              style: TextButton.styleFrom(foregroundColor: Colors.red.shade700),
              onPressed: () => Navigator.pop(ctx, '__DISCONNECT__'),
              child: const Text('Disconnect'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(
              ctx,
              ctrl.text.trim().isNotEmpty ? ctrl.text.trim() : 'connected',
            ),
            child: Text(currentVal.isNotEmpty ? 'Save' : 'Connect'),
          ),
        ],
      ),
    );
    ctrl.dispose();

    if (result == null) return;
    setState(() {
      if (result == '__DISCONNECT__') {
        _currentConnections.remove(p.id);
        _selectedPostTargets.remove(p.id);
      } else {
        _currentConnections[p.id] = result;
        _selectedPostTargets.add(p.id);
      }
    });
    await _saveProfileLinks(_selectedProfileKey);
  }

  void _openCanvaStudio() {
    final dog = _activeDog;
    final links = SocialLinksModel.fromMap(_currentConnections);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => CanvaPostStudioSheet(
        api: widget.api,
        dogName: dog?.callName ?? _activeProfileLabel,
        registeredName: dog?.registeredName ?? '',
        titleCode: dog?.targetCode ?? 'UPDATE',
        titleName: dog?.targetName ?? 'Social Update',
        statsSummary: dog != null
            ? (dog.activeSport.toLowerCase() == 'conformation'
                ? '${dog.earned}/${dog.requiredCount} Pts • ${dog.showsEntered} Shows'
                : '${dog.earned}/${dog.requiredCount} Legs • ${dog.showsEntered} Trials')
            : widget.kennelName,
        kennelName: widget.kennelName,
        effectiveLinks: links,
      ),
    );
  }

  Future<void> _postToSelected() async {
    final targets = _selectedPostTargets.toList();
    if (targets.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select at least one connected account to post to.')),
      );
      return;
    }

    await Clipboard.setData(ClipboardData(text: _captionCtrl.text));
    final names = targets
        .map((id) => _platforms.firstWhere((p) => p.id == id).label)
        .join(', ');

    final api = widget.api;
    final List<String> fallbackTargets = <String>[];
    final List<String> statusLines = <String>[];

    if (api != null) {
      try {
        final res = await api.publishSocialPost(
          profileKey: _selectedProfileKey,
          targets: targets,
          caption: _captionCtrl.text,
        );
        final rawResults = res['results'];
        if (rawResults is Map) {
          for (final id in targets) {
            final entry = rawResults[id];
            final st = entry is Map ? (entry['status'] ?? '').toString() : '';
            final label = _platforms.firstWhere((p) => p.id == id).label;
            if (st == 'posted') {
              statusLines.add('$label: Posted ✓');
            } else if (st == 'fallback_open_composer') {
              fallbackTargets.add(id);
            } else {
              final err = entry is Map ? (entry['error'] ?? st).toString() : st;
              statusLines.add('$label: $err');
            }
          }
        }
      } catch (_) {
        fallbackTargets.addAll(targets);
      }
    } else {
      fallbackTargets.addAll(targets);
    }

    if (fallbackTargets.isNotEmpty) {
      final first = _platforms.firstWhere((p) => p.id == fallbackTargets.first);
      final encoded = Uri.encodeComponent(_captionCtrl.text);
      final String url = (first.id == 'x' || first.id == 'bluesky')
          ? '${first.postUrl}?text=$encoded'
          : first.postUrl;
      final uri = Uri.tryParse(url);
      if (uri != null) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
      final fbNames = fallbackTargets
          .map((id) => _platforms.firstWhere((p) => p.id == id).label)
          .join(', ');
      statusLines.add('Caption copied for: $fbNames');
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(statusLines.isNotEmpty ? statusLines.join(' • ') : 'Posted to: $names')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final dog = _activeDog;
    final connections = _currentConnections;
    final connectedIds = _platforms
        .where((p) => (connections[p.id] ?? '').isNotEmpty)
        .map((p) => p.id)
        .toList();
    final allConnectedSelected =
        connectedIds.isNotEmpty && connectedIds.every((id) => _selectedPostTargets.contains(id));

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1080),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      children: [
        // 1. Account / Subject Selector (Dogs + Breeder / Owner / Trainer)
        const Text(
          'Select Profile',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: _navy),
        ),
        const SizedBox(height: 8),
                Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SegmentedButton<String>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment<String>(
                  value: 'dogs',
                  icon: Icon(Icons.pets, size: 16),
                  label: Text('Dogs'),
                ),
                ButtonSegment<String>(
                  value: 'people',
                  icon: Icon(Icons.person_outline, size: 16),
                  label: Text('People'),
                ),
              ],
              selected: {_profileCategory},
              onSelectionChanged: (next) {
                final picked = next.first;
                if (picked == _profileCategory) return;
                setState(() {
                  _profileCategory = picked;
                });
              },
            ),
            SizedBox(
              width: 260,
              child: DropdownButtonFormField<String>(
                key: ValueKey('social_profile_dd_$_profileCategory'),
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: _profileCategory == 'dogs' ? 'Select Dog' : 'Select Role',
                  prefixIcon: Icon(
                    _profileCategory == 'dogs' ? Icons.pets : Icons.badge_outlined,
                    size: 18,
                  ),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
                items: (_profileCategory == 'dogs'
                        ? widget.dogs.map((d) => DropdownMenuItem<String>(
                              value: d.id,
                              child: Text(d.callName, overflow: TextOverflow.ellipsis),
                            ))
                        : const [
                            DropdownMenuItem<String>(value: 'owner', child: Text('Owner')),
                            DropdownMenuItem<String>(value: 'breeder', child: Text('Breeder')),
                            DropdownMenuItem<String>(value: 'trainer', child: Text('Trainer')),
                          ])
                    .toList(),
                onChanged: (val) {
                  if (val == null) return;
                  setState(() {
                    // Sync with active profile selection
                  });
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Connected Accounts — $_activeProfileLabel',
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: _navy),
                    ),
                    if (_loadingLinks)
                      const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                ..._platforms.map((p) {
                  final val = connections[p.id] ?? '';
                  final isConnected = val.isNotEmpty;
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: p.color.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(p.icon, color: p.color, size: 19),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                p.label,
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                              ),
                              if (isConnected && val != 'connected')
                                Text(
                                  val,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11, color: Colors.blueGrey),
                                ),
                            ],
                          ),
                        ),
                        if (isConnected)
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFF059669),
                              side: const BorderSide(color: Color(0xFF10B981)),
                              visualDensity: VisualDensity.compact,
                            ),
                            onPressed: () => _handleConnectTap(p),
                            icon: const Icon(Icons.check_circle, size: 15),
                            label: const Text('Connected', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                          )
                        else if (!_livePlatforms.contains(p.id))
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.blueGrey,
                              side: const BorderSide(color: Color(0xFFCBD5E1)),
                              visualDensity: VisualDensity.compact,
                            ),
                            onPressed: () => _handleConnectTap(p),
                            icon: const Icon(Icons.schedule, size: 14),
                            label: const Text('Coming Soon', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 11.5)),
                          )
                        else
                          FilledButton.tonal(
                            style: FilledButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                            ),
                            onPressed: () => _handleConnectTap(p),
                            child: const Text('Connect', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                          ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // 3. Brag Card / Social Post Preview & Multi-Account Posting
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Post / Brag Card Preview',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: _navy),
                    ),
                    TextButton.icon(
                      onPressed: _openCanvaStudio,
                      icon: const Icon(Icons.brush, size: 15, color: Color(0xFF00A8B0)),
                      label: const Text(
                        'Edit in Canva',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF008F96)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [_navy, _royalBlue],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(14),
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
                              dog != null ? 'GOAL: ${dog.targetCode}' : _activeProfileLabel.toUpperCase(),
                              style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800),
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
                        dog != null ? dog.callName : _activeProfileLabel,
                        style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w900),
                      ),
                      if (dog != null && dog.registeredName.isNotEmpty)
                        Text(
                          dog.registeredName,
                          style: const TextStyle(color: Color(0xFFFDE68A), fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                      const SizedBox(height: 6),
                      Text(
                        dog != null
                            ? (dog.activeSport.toLowerCase() == 'conformation'
                                ? '${dog.earned}/${dog.requiredCount} Pts • ${dog.showsEntered} Shows'
                                : '${dog.earned}/${dog.requiredCount} Legs • ${dog.showsEntered} Trials')
                            : 'Ready to share updates with your followers.',
                        style: const TextStyle(color: Colors.white, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _captionCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Post Caption',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Post To:',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: _navy),
                    ),
                    if (connectedIds.isNotEmpty)
                      TextButton(
                        onPressed: () {
                          setState(() {
                            if (allConnectedSelected) {
                              _selectedPostTargets.clear();
                            } else {
                              _selectedPostTargets
                                ..clear()
                                ..addAll(connectedIds);
                            }
                          });
                        },
                        child: Text(
                          allConnectedSelected ? 'Clear All' : 'Post to All Connected',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                      ),
                  ],
                ),
                if (connectedIds.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      'Connect one or more accounts above to choose where to post.',
                      style: TextStyle(fontSize: 12, color: Colors.blueGrey),
                    ),
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: connectedIds.map((id) {
                      final p = _platforms.firstWhere((e) => e.id == id);
                      final selected = _selectedPostTargets.contains(id);
                      return FilterChip(
                        avatar: Icon(p.icon, size: 15, color: selected ? _royalBlue : p.color),
                        label: Text(p.label, style: const TextStyle(fontSize: 12)),
                        selected: selected,
                        onSelected: (v) {
                          setState(() {
                            if (v) {
                              _selectedPostTargets.add(id);
                            } else {
                              _selectedPostTargets.remove(id);
                            }
                          });
                        },
                      );
                    }).toList(),
                  ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: _royalBlue),
                    onPressed: _selectedPostTargets.isEmpty ? null : _postToSelected,
                    icon: const Icon(Icons.share, size: 18),
                    label: Text(
                      _selectedPostTargets.isEmpty
                          ? 'Select Accounts to Post'
                          : 'Post to ${_selectedPostTargets.length} Selected Account${_selectedPostTargets.length == 1 ? '' : 's'}',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
        ),
      ),
    );
  }
}