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
    if (raw.isEmpty) {
      return null;
    }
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
    if (raw.startsWith('http')) {
      return NetworkImage(raw);
    }
    return null;
  }

  Future<void> _openSocialUrl(String platform, String rawVal) async {
    String url = rawVal.trim();
    if (url.isEmpty) {
      return;
    }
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

  Widget _buildStatCell(String value, String label) {
    return Expanded(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w900,
              color: Color(0xFF0F172A),
            ),
          ),
          Text(
            label,
            style: const TextStyle(
              fontSize: 8.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.4,
              color: Color(0xFF64748B),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBaseballDogCard(
    BuildContext context,
    DogProfile d,
    int origIdx,
    bool isFocused,
  ) {
    final bool isConf = d.activeSport.toLowerCase() == 'conformation';
    final ImageProvider? avatarImage = _resolveDogPhoto(d.profilePhotoUrl);
    final double progress = (d.earned / (d.requiredCount > 0 ? d.requiredCount : 1)).clamp(0.0, 1.0);
    final String sportLabel = d.activeSport.replaceAll('_', ' ').toUpperCase();

    return AspectRatio(
      aspectRatio: 2.5 / 3.5,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: LinearGradient(
            colors: isFocused
                ? const [Color(0xFFF59E0B), Color(0xFFD97706), Color(0xFFB45309)]
                : const [Color(0xFFCBD5E1), Color(0xFF94A3B8)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0F172A).withValues(alpha: isFocused ? 0.20 : 0.08),
              blurRadius: isFocused ? 18 : 8,
              offset: Offset(0, isFocused ? 8 : 4),
            ),
          ],
        ),
        padding: const EdgeInsets.all(3.2),
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(15),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => onSelectDogForRoadmap(origIdx),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(9, 8, 9, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 1. Top Trading-Card Sport & Goal Banner
                  SizedBox(
                    height: 24,
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0F172A),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            sportLabel,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 8.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                        const Spacer(),
                        if (d.sex.toUpperCase() == 'F' && onOpenHeatTracker != null)
                          InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => onOpenHeatTracker!(d),
                            child: const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 3),
                              child: Icon(Icons.favorite_border, size: 15, color: Colors.pink),
                            ),
                          ),
                        InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => onEditDog(d),
                          child: const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 3),
                            child: Icon(Icons.edit_outlined, size: 15, color: Color(0xFF475569)),
                          ),
                        ),
                        const SizedBox(width: 2),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF3C7),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: const Color(0xFFF59E0B)),
                          ),
                          child: Text(
                            d.targetCode,
                            style: const TextStyle(
                              color: Color(0xFF92400E),
                              fontSize: 9.5,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 6),

                  // 2. Baseball Card Portrait Photo Frame
                  Expanded(
                    child: GestureDetector(
                      onTap: () => onEditDog(d),
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFE2E8F0), width: 1.5),
                          gradient: const LinearGradient(
                            colors: [Color(0xFF0F172A), Color(0xFF1E3A8A), Color(0xFF2563EB)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (avatarImage != null)
                              Image(
                                image: avatarImage,
                                fit: BoxFit.cover,
                                alignment: Alignment.topCenter,
                              )
                            else
                              Center(
                                child: Container(
                                  width: 58,
                                  height: 58,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Colors.white.withValues(alpha: 0.14),
                                    border: Border.all(
                                      color: const Color(0xFFFBBF24),
                                      width: 2,
                                    ),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    d.callName.isNotEmpty ? d.callName[0].toUpperCase() : '?',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 26,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ),
                              ),
                            if (d.socialHandle.isNotEmpty || d.socials.isNotEmpty)
                              Positioned(
                                left: 6,
                                right: 6,
                                bottom: 5,
                                child: Row(
                                  children: [
                                    if (d.socialHandle.isNotEmpty)
                                      Flexible(
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: Colors.black.withValues(alpha: 0.58),
                                            borderRadius: BorderRadius.circular(8),
                                          ),
                                          child: Text(
                                            d.socialHandle,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ),
                                    if (d.socials.isNotEmpty) ...[
                                      const Spacer(),
                                      InkWell(
                                        onTap: () {
                                          final first = d.socials.entries.first;
                                          _openSocialUrl(first.key, first.value);
                                        },
                                        child: Container(
                                          padding: const EdgeInsets.all(3),
                                          decoration: BoxDecoration(
                                            color: Colors.black.withValues(alpha: 0.58),
                                            shape: BoxShape.circle,
                                          ),
                                          child: const Icon(Icons.open_in_new, size: 11, color: Colors.white),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 6),

                  // 3. Classic Trading-Card Nameplate
                  Text(
                    d.callName.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.3,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  Text(
                    '${d.registeredName} \u2022 ${d.breed}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF475569),
                    ),
                  ),

                  const SizedBox(height: 6),

                  // 4. 3-Column Baseball Stat Box + Progress Bar
                  Container(
                    padding: const EdgeInsets.fromLTRB(6, 5, 6, 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            _buildStatCell(
                              '${d.earned}/${d.requiredCount}',
                              isConf ? 'PTS' : 'LEGS',
                            ),
                            Container(width: 1, height: 20, color: const Color(0xFFE2E8F0)),
                            _buildStatCell(
                              isConf ? '${d.majorsEarned}/2' : '${d.judges.length}',
                              isConf ? 'MAJORS' : 'JUDGES',
                            ),
                            Container(width: 1, height: 20, color: const Color(0xFFE2E8F0)),
                            _buildStatCell(
                              '${d.showsEntered}',
                              isConf ? 'SHOWS' : 'TRIALS',
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        LinearProgressIndicator(
                          value: progress,
                          minHeight: 5,
                          borderRadius: BorderRadius.circular(4),
                          color: progress >= 0.75
                              ? const Color(0xFFD97706)
                              : const Color(0xFF1E3A8A),
                          backgroundColor: const Color(0xFFE2E8F0),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 6),

                  // 5. Card Footer Actions
                  SizedBox(
                    height: 26,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Path \u2192',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF1E3A8A),
                          ),
                        ),
                        FilledButton.tonalIcon(
                          style: FilledButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 0),
                            minimumSize: const Size(0, 26),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () => onQuickLogDog(origIdx),
                          icon: const Icon(Icons.add, size: 14),
                          label: const Text('Log', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final maxLabel = maxDogs >= 9999 ? '\u221E' : '$maxDogs';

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
                        padding: const EdgeInsets.fromLTRB(0, 6, 0, 80),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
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
                              cardBuilder: _buildBaseballDogCard,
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