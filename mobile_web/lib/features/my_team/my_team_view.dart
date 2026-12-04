import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../models/dog_profile.dart';

class MyTeamView extends StatelessWidget {
  final List<DogProfile> dogs;
  final bool loading;
  final String currentTier;
  final int maxDogs;
  final Future<void> Function() onRefresh;
  final VoidCallback onAddDog;
  final VoidCallback onScanOcr;
  final VoidCallback onOpenSubscription;
  final ValueChanged<int> onSelectDogForRoadmap;
  final ValueChanged<DogProfile> onEditDog;
  final ValueChanged<int> onQuickLogDog;
  final ValueChanged<DogProfile>? onOpenHeatTracker;

  const MyTeamView({
    super.key,
    required this.dogs,
    required this.loading,
    required this.currentTier,
    required this.maxDogs,
    required this.onRefresh,
    required this.onAddDog,
    required this.onScanOcr,
    required this.onOpenSubscription,
    required this.onSelectDogForRoadmap,
    required this.onEditDog,
    required this.onQuickLogDog,
    this.onOpenHeatTracker,
  });

  ImageProvider? _resolveDogPhoto(String raw) {
    if (raw.isEmpty) return null;
    if (raw.startsWith('data:image')) {
      final idx = raw.indexOf(',');
      if (idx != -1) {
        try {
          return MemoryImage(base64Decode(raw.substring(idx + 1)));
        } catch (_) {
          return null;
        }
      }
    }
    if (raw.startsWith('http')) return NetworkImage(raw);
    return null;
  }

  Future<void> _openSocialUrl(String platform, String rawVal) async {
    String url = rawVal.trim();
    if (url.isEmpty) return;
    if (!url.startsWith('http')) {
      final clean = url.startsWith('@') ? url.substring(1) : url;
      switch (platform) {
        case 'instagram':
          url = 'https://instagram.com/$clean';
          break;
        case 'tiktok':
          url = 'https://tiktok.com/@$clean';
          break;
        case 'facebook':
          url = 'https://facebook.com/$clean';
          break;
        case 'youtube':
          url = 'https://youtube.com/@$clean';
          break;
        default:
          url = 'https://$clean';
      }
    }
    final uri = Uri.tryParse(url);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final maxLabel = maxDogs >= 9999 ? '∞' : '$maxDogs';

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 880),
        child: RefreshIndicator(
          onRefresh: onRefresh,
          child: loading && dogs.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : dogs.isEmpty
                  ? ListView(
                      padding: const EdgeInsets.all(28),
                      children: [
                        Card(
                          color: const Color(0xFF1E3A8A).withValues(alpha: 0.06),
                          child: ListTile(
                            leading: const Icon(Icons.workspace_premium, color: Color(0xFF1E3A8A)),
                            title: Text(
                              'Active Plan: ${currentTier.toUpperCase()}',
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            subtitle: Text(
                              'Supports up to ${maxDogs >= 9999 ? "Unlimited" : maxDogs} dog(s)',
                            ),
                            trailing: FilledButton.tonal(
                              onPressed: onOpenSubscription,
                              child: const Text('Change Tier'),
                            ),
                          ),
                        ),
                        const SizedBox(height: 28),
                        const Icon(Icons.pets, size: 64, color: Color(0xFF1E3A8A)),
                        const SizedBox(height: 16),
                        const Text(
                          'No Dogs on Your Roster Yet',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Add your first dog manually or scan an AKC registration certificate to start tracking titles in Supabase.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.blueGrey),
                        ),
                        const SizedBox(height: 20),
                        FilledButton.icon(
                          onPressed: onAddDog,
                          icon: const Icon(Icons.add),
                          label: const Text('Add Your First Dog'),
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: onScanOcr,
                          icon: const Icon(Icons.document_scanner),
                          label: const Text('Scan AKC Certificate (OCR)'),
                        ),
                      ],
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
                      itemCount: dogs.length + 1,
                      itemBuilder: (ctx, idx) {
                        if (idx == 0) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'My Roster (${dogs.length} / $maxLabel Dogs)',
                                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                                    ),
                                    InkWell(
                                      onTap: onOpenSubscription,
                                      child: Text(
                                        'Plan: ${currentTier.toUpperCase()} • Tap to change tier',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: Color(0xFF1E3A8A),
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                Row(
                                  children: [
                                    OutlinedButton.icon(
                                      onPressed: onOpenSubscription,
                                      icon: const Icon(Icons.workspace_premium, size: 16),
                                      label: const Text('Plan'),
                                    ),
                                    const SizedBox(width: 8),
                                    FilledButton.tonalIcon(
                                      onPressed: onAddDog,
                                      icon: const Icon(Icons.add, size: 18),
                                      label: const Text('Add Dog'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        }

                        final dogIdx = idx - 1;
                        final d = dogs[dogIdx];
                        final isConf = d.activeSport == 'conformation';
                        final avatarImage = _resolveDogPhoto(d.profilePhotoUrl);

                        return Card(
                          margin: const EdgeInsets.only(bottom: 12),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () => onSelectDogForRoadmap(dogIdx),
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      GestureDetector(
                                        onTap: () => onEditDog(d),
                                        child: CircleAvatar(
                                          radius: 26,
                                          backgroundColor: const Color(0xFF1E3A8A),
                                          backgroundImage: avatarImage,
                                          child: avatarImage == null
                                              ? Text(
                                                  d.callName.isNotEmpty ? d.callName[0].toUpperCase() : '?',
                                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18),
                                                )
                                              : null,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Wrap(
                                              crossAxisAlignment: WrapCrossAlignment.center,
                                              spacing: 8,
                                              children: [
                                                Text(d.callName, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                                                if (d.socialHandle.isNotEmpty)
                                                  Text(d.socialHandle, style: const TextStyle(fontSize: 12, color: Colors.blueGrey)),
                                              ],
                                            ),
                                            Text('${d.registeredName} • ${d.breed}', style: const TextStyle(fontSize: 12)),
                                          ],
                                        ),
                                      ),
                                      if (d.sex.toUpperCase() == 'F' && onOpenHeatTracker != null)
                                        IconButton(
                                          tooltip: 'Season / Heat Tracker',
                                          icon: const Icon(Icons.favorite_border, size: 20, color: Colors.pink),
                                          onPressed: () => onOpenHeatTracker!(d),
                                        ),
                                      IconButton(
                                        tooltip: 'Edit Photo, Socials & Title Goal',
                                        icon: const Icon(Icons.edit_outlined, size: 20),
                                        onPressed: () => onEditDog(d),
                                      ),
                                      FilledButton.tonalIcon(
                                        onPressed: () => onQuickLogDog(dogIdx),
                                        icon: const Icon(Icons.add, size: 18),
                                        label: const Text('Log'),
                                      ),
                                    ],
                                  ),
                                  if (d.socials.isNotEmpty) ...[
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      children: d.socials.entries.map((entry) {
                                        return ActionChip(
                                          visualDensity: VisualDensity.compact,
                                          avatar: const Icon(Icons.open_in_new, size: 13),
                                          label: Text(
                                            entry.key[0].toUpperCase() + entry.key.substring(1),
                                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                                          ),
                                          onPressed: () => _openSocialUrl(entry.key, entry.value),
                                        );
                                      }).toList(),
                                    ),
                                  ],
                                  const SizedBox(height: 12),
                                  LinearProgressIndicator(
                                    value: (d.earned / (d.requiredCount > 0 ? d.requiredCount : 1)).clamp(0.0, 1.0),
                                    minHeight: 8,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    isConf
                                        ? 'Goal: ${d.targetCode} (${d.targetName}) — ${d.earned}/${d.requiredCount} Pts • ${d.majorsEarned}/2 Majors • ${d.showsEntered} Shows'
                                        : 'Goal: ${d.targetCode} (${d.targetName}) — ${d.earned}/${d.requiredCount} Legs • ${d.judges.length} Judges • ${d.showsEntered} Trials',
                                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
        ),
      ),
    );
  }
}