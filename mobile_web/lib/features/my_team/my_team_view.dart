import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/widgets/k9_empty_state.dart';
import '../../models/dog_profile.dart';
import 'dog_carousel_wheel.dart';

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
    // \u221E = infinity, \u2022 = bullet, \u2014 = em-dash (ASCII-safe escapes so PowerShell never mangles them)
    final maxLabel = maxDogs >= 9999 ? '\u221E' : '$maxDogs';

    return SafeArea(
      bottom: false,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 880),
          child: RefreshIndicator(
            onRefresh: onRefresh,
            child: loading && dogs.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : dogs.isEmpty
                    ? ListView(
                        padding: const EdgeInsets.fromLTRB(24, 24, 24, 96),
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
                          const SizedBox(height: 18),
                          K9EmptyState(
                            type: K9EmptyIllustrationType.roster,
                            title: 'Build Your Show & Sport Team',
                            subtitle: 'Add your first dog manually or snap an AKC registration certificate to auto-populate titles, breed division, and roadmaps.',
                            primaryLabel: 'Add Your First Dog',
                            primaryIcon: LucideIcons.plus,
                            onPrimaryPressed: onAddDog,
                            secondaryLabel: 'Scan AKC Certificate (OCR)',
                            secondaryIcon: LucideIcons.scanLine,
                            onSecondaryPressed: onScanOcr,
                          ),
                        ],
                      )
                    : SingleChildScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(0, 16, 0, 96),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                              child: Wrap(
                                alignment: WrapAlignment.spaceBetween,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                runSpacing: 8,
                                children: [
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'My Roster (${dogs.length} / $maxLabel Dogs)',
                                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                                      ),
                                      InkWell(
                                        onTap: onOpenSubscription,
                                        child: Text(
                                          'Plan: ${currentTier.toUpperCase()} \u2022 Tap to change tier',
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
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      OutlinedButton.icon(
                                        onPressed: onOpenSubscription,
                                        icon: const Icon(Icons.workspace_premium, size: 16),
                                        label: const Text('Plan'),
                                      ),
                                      const SizedBox(width: 8),
                                      FilledButton.icon(
                                        onPressed: onAddDog,
                                        icon: const Icon(Icons.add, size: 18),
                                        label: const Text('Add Dog'),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            DogCarouselWheel(
                              dogs: dogs,
                              cardHeight: 256,
                              cardBuilder: (ctx, d, origIdx, isFocused) {
                                final bool isConf = d.activeSport.toLowerCase() == 'conformation';
                                final ImageProvider? avatarImage = _resolveDogPhoto(d.profilePhotoUrl);
                                final double progress = (d.earned / (d.requiredCount > 0 ? d.requiredCount : 1)).clamp(0.0, 1.0);

                                return Card(
                                  elevation: isFocused ? 4 : 1,
                                  margin: EdgeInsets.zero,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(20),
                                    side: BorderSide(
                                      color: isFocused
                                          ? const Color(0xFFD97706)
                                          : const Color(0xFFE2E8F0),
                                      width: isFocused ? 2.0 : 1.0,
                                    ),
                                  ),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(20),
                                    onTap: isFocused ? () => onSelectDogForRoadmap(origIdx) : null,
                                    child: Padding(
                                      padding: const EdgeInsets.all(18),
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              GestureDetector(
                                                onTap: () => onEditDog(d),
                                                child: CircleAvatar(
                                                  radius: 28,
                                                  backgroundColor: const Color(0xFF1E3A8A),
                                                  backgroundImage: avatarImage,
                                                  child: avatarImage == null
                                                      ? Text(
                                                          d.callName.isNotEmpty ? d.callName[0].toUpperCase() : '?',
                                                          style: const TextStyle(
                                                            color: Colors.white,
                                                            fontWeight: FontWeight.bold,
                                                            fontSize: 20,
                                                          ),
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
                                                        Text(
                                                          d.callName,
                                                          style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
                                                        ),
                                                        if (d.socialHandle.isNotEmpty)
                                                          Text(
                                                            d.socialHandle,
                                                            style: const TextStyle(fontSize: 12, color: Colors.blueGrey),
                                                          ),
                                                      ],
                                                    ),
                                                    const SizedBox(height: 2),
                                                    Text(
                                                      '${d.registeredName} \u2022 ${d.breed}',
                                                      maxLines: 1,
                                                      overflow: TextOverflow.ellipsis,
                                                      style: const TextStyle(fontSize: 12.5, color: Color(0xFF475569)),
                                                    ),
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
                                                onPressed: () => onQuickLogDog(origIdx),
                                                icon: const Icon(Icons.add, size: 18),
                                                label: const Text('Log'),
                                              ),
                                            ],
                                          ),
                                          if (d.socials.isNotEmpty) ...[
                                            const SizedBox(height: 10),
                                            SingleChildScrollView(
                                              scrollDirection: Axis.horizontal,
                                              child: Row(
                                                children: d.socials.entries.map((entry) {
                                                  return Padding(
                                                    padding: const EdgeInsets.only(right: 6),
                                                    child: ActionChip(
                                                      visualDensity: VisualDensity.compact,
                                                      avatar: const Icon(Icons.open_in_new, size: 13),
                                                      label: Text(
                                                        entry.key[0].toUpperCase() + entry.key.substring(1),
                                                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                                                      ),
                                                      onPressed: () => _openSocialUrl(entry.key, entry.value),
                                                    ),
                                                  );
                                                }).toList(),
                                              ),
                                            ),
                                          ],
                                          const SizedBox(height: 14),
                                          LinearProgressIndicator(
                                            value: progress,
                                            minHeight: 9,
                                            borderRadius: BorderRadius.circular(6),
                                          ),
                                          const SizedBox(height: 8),
                                          Row(
                                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  isConf
                                                      ? 'Goal: ${d.targetCode} (${d.targetName}) \u2014 ${d.earned}/${d.requiredCount} Pts \u2022 ${d.majorsEarned}/2 Majors \u2022 ${d.showsEntered} Shows'
                                                      : 'Goal: ${d.targetCode} (${d.targetName}) \u2014 ${d.earned}/${d.requiredCount} Legs \u2022 ${d.judges.length} Judges \u2022 ${d.showsEntered} Trials',
                                                  maxLines: 2,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              const Text(
                                                'View Path \u2192',
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w800,
                                                  color: Color(0xFF1E3A8A),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
          ),
        ),
      ),
    );
  }
}