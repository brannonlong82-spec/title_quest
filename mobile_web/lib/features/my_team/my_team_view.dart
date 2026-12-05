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
    final maxLabel = maxDogs >= 9999 ? '\u221E' : '$maxDogs';
    final hasAnySocials = dogs.any((d) => d.socials.isNotEmpty);

    return SafeArea(
      bottom: false,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1060),
          child: RefreshIndicator(
            onRefresh: onRefresh,
            child: loading && dogs.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : dogs.isEmpty
                    ? ListView(
                        padding: const EdgeInsets.fromLTRB(24, 20, 24, 96),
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
                          const SizedBox(height: 16),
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
                        padding: const EdgeInsets.fromLTRB(0, 8, 0, 84),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
                              child: Wrap(
                                alignment: WrapAlignment.spaceBetween,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                runSpacing: 6,
                                children: [
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'My Roster (${dogs.length} / $maxLabel Dogs)',
                                        style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
                                      ),
                                      InkWell(
                                        onTap: onOpenSubscription,
                                        child: Text(
                                          'Plan: ${currentTier.toUpperCase()} \u2022 Tap to change tier',
                                          style: const TextStyle(
                                            fontSize: 11.5,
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
                                        style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
                                        onPressed: onOpenSubscription,
                                        icon: const Icon(Icons.workspace_premium, size: 15),
                                        label: const Text('Plan', style: TextStyle(fontSize: 12.5)),
                                      ),
                                      const SizedBox(width: 8),
                                      FilledButton.icon(
                                        style: FilledButton.styleFrom(visualDensity: VisualDensity.compact),
                                        onPressed: onAddDog,
                                        icon: const Icon(Icons.add, size: 16),
                                        label: const Text('Add Dog', style: TextStyle(fontSize: 12.5)),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            DogCarouselWheel(
                              dogs: dogs,
                              cardHeight: hasAnySocials ? 176 : 144,
                              cardBuilder: (ctx, d, origIdx, isFocused) {
                                final bool isConf = d.activeSport.toLowerCase() == 'conformation';
                                final ImageProvider? avatarImage = _resolveDogPhoto(d.profilePhotoUrl);
                                final double progress = (d.earned / (d.requiredCount > 0 ? d.requiredCount : 1)).clamp(0.0, 1.0);

                                return Card(
                                  elevation: isFocused ? 3 : 1,
                                  margin: EdgeInsets.zero,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                    side: BorderSide(
                                      color: isFocused
                                          ? const Color(0xFFD97706)
                                          : const Color(0xFFE2E8F0),
                                      width: isFocused ? 2.0 : 1.0,
                                    ),
                                  ),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(16),
                                    onTap: isFocused ? () => onSelectDogForRoadmap(origIdx) : null,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              GestureDetector(
                                                onTap: () => onEditDog(d),
                                                child: CircleAvatar(
                                                  radius: 20,
                                                  backgroundColor: const Color(0xFF1E3A8A),
                                                  backgroundImage: avatarImage,
                                                  child: avatarImage == null
                                                      ? Text(
                                                          d.callName.isNotEmpty ? d.callName[0].toUpperCase() : '?',
                                                          style: const TextStyle(
                                                            color: Colors.white,
                                                            fontWeight: FontWeight.bold,
                                                            fontSize: 15,
                                                          ),
                                                        )
                                                      : null,
                                                ),
                                              ),
                                              const SizedBox(width: 10),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    Row(
                                                      children: [
                                                        Flexible(
                                                          child: Text(
                                                            d.callName,
                                                            maxLines: 1,
                                                            overflow: TextOverflow.ellipsis,
                                                            style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
                                                          ),
                                                        ),
                                                        if (d.socialHandle.isNotEmpty) ...[
                                                          const SizedBox(width: 6),
                                                          Flexible(
                                                            child: Text(
                                                              d.socialHandle,
                                                              maxLines: 1,
                                                              overflow: TextOverflow.ellipsis,
                                                              style: const TextStyle(fontSize: 11, color: Colors.blueGrey),
                                                            ),
                                                          ),
                                                        ],
                                                      ],
                                                    ),
                                                    Text(
                                                      '${d.registeredName} \u2022 ${d.breed}',
                                                      maxLines: 1,
                                                      overflow: TextOverflow.ellipsis,
                                                      style: const TextStyle(fontSize: 11.5, color: Color(0xFF475569)),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              if (d.sex.toUpperCase() == 'F' && onOpenHeatTracker != null)
                                                IconButton(
                                                  visualDensity: VisualDensity.compact,
                                                  padding: EdgeInsets.zero,
                                                  constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                                                  tooltip: 'Season / Heat Tracker',
                                                  icon: const Icon(Icons.favorite_border, size: 17, color: Colors.pink),
                                                  onPressed: () => onOpenHeatTracker!(d),
                                                ),
                                              IconButton(
                                                visualDensity: VisualDensity.compact,
                                                padding: EdgeInsets.zero,
                                                constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                                                tooltip: 'Edit Photo, Socials & Title Goal',
                                                icon: const Icon(Icons.edit_outlined, size: 17),
                                                onPressed: () => onEditDog(d),
                                              ),
                                              const SizedBox(width: 4),
                                              FilledButton.tonalIcon(
                                                style: FilledButton.styleFrom(
                                                  visualDensity: VisualDensity.compact,
                                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                                ),
                                                onPressed: () => onQuickLogDog(origIdx),
                                                icon: const Icon(Icons.add, size: 15),
                                                label: const Text('Log', style: TextStyle(fontSize: 12)),
                                              ),
                                            ],
                                          ),
                                          if (d.socials.isNotEmpty) ...[
                                            const SizedBox(height: 6),
                                            SizedBox(
                                              height: 26,
                                              child: ListView(
                                                scrollDirection: Axis.horizontal,
                                                children: d.socials.entries.map((entry) {
                                                  return Padding(
                                                    padding: const EdgeInsets.only(right: 5),
                                                    child: ActionChip(
                                                      visualDensity: VisualDensity.compact,
                                                      padding: EdgeInsets.zero,
                                                      avatar: const Icon(Icons.open_in_new, size: 11),
                                                      label: Text(
                                                        entry.key[0].toUpperCase() + entry.key.substring(1),
                                                        style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600),
                                                      ),
                                                      onPressed: () => _openSocialUrl(entry.key, entry.value),
                                                    ),
                                                  );
                                                }).toList(),
                                              ),
                                            ),
                                          ],
                                          const SizedBox(height: 10),
                                          LinearProgressIndicator(
                                            value: progress,
                                            minHeight: 6,
                                            borderRadius: BorderRadius.circular(4),
                                          ),
                                          const SizedBox(height: 6),
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  isConf
                                                      ? '${d.targetCode}: ${d.earned}/${d.requiredCount} Pts \u2022 ${d.majorsEarned}/2 Maj \u2022 ${d.showsEntered} Shows'
                                                      : '${d.targetCode}: ${d.earned}/${d.requiredCount} Legs \u2022 ${d.judges.length} Judges \u2022 ${d.showsEntered} Trials',
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 11.5),
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              const Text(
                                                'Path \u2192',
                                                style: TextStyle(
                                                  fontSize: 11.5,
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