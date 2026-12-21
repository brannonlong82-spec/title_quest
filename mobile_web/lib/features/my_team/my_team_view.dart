import 'dart:convert';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/widgets/k9_empty_state.dart';
import '../../core/widgets/k9_tactile_button.dart';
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
  final VoidCallback? onOpenAccountMenu;
  final ValueChanged<int> onSelectDogForRoadmap;
  final ValueChanged<DogProfile> onEditDog;
  final ValueChanged<DogProfile>? onOpenDogHistory;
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
    this.onOpenAccountMenu,
    required this.onSelectDogForRoadmap,
    required this.onEditDog,
    this.onOpenDogHistory,
    required this.onQuickLogDog,
    this.onOpenHeatTracker,
  });

  String _formatDobAndLifeStage(String rawDob, {bool estimated = false}) {
    final clean = rawDob.trim();
    final parsed = clean.isNotEmpty ? DateTime.tryParse(clean) : null;
    if (parsed == null) {
      return clean.isNotEmpty ? 'DOB: $clean' : 'DOB: Not set';
    }
    final now = DateTime.now();
    int months = (now.year - parsed.year) * 12 + (now.month - parsed.month);
    if (now.day < parsed.day) {
      months -= 1;
    }
    if (months < 0) {
      months = 0;
    }
    final double years = months / 12.0;

    String stage;
    if (months <= 12) {
      stage = 'Puppy';
    } else if (years < 8.0) {
      stage = 'Adult';
    } else {
      stage = 'Senior';
    }

    final mm = parsed.month.toString().padLeft(2, '0');
    final dd = parsed.day.toString().padLeft(2, '0');
    final prefix = estimated ? '~' : '';
    final estTag = estimated ? ' (Est.)' : '';
    return 'DOB: $prefix${parsed.year}-$mm-$dd$estTag \u2022 $stage';
  }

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

  String _deriveTitlesReceived(DogProfile d) {
    final code = d.targetCode.toUpperCase().trim();
    if (d.earned >= d.requiredCount && d.requiredCount > 0) {
      return code;
    }
    switch (code) {
      case 'GCH':
        return 'CH';
      case 'GCHB':
        return 'CH \u2022 GCH';
      case 'GCHS':
        return 'CH \u2022 GCHB';
      case 'GCHG':
        return 'CH \u2022 GCHS';
      case 'GCHP':
        return 'CH \u2022 GCHG';
      case 'MACH':
        return 'MX \u2022 MXJ';
      case 'RACH':
        return 'RM \u2022 RAE';
      case 'OTCH':
        return 'UDX';
      default:
        return 'None Yet';
    }
  }

  void _copyField(BuildContext context, String label, String value) {
    if (value.trim().isEmpty || value == 'Not set') {
      return;
    }
    Clipboard.setData(ClipboardData(text: value.trim()));
    HapticFeedback.selectionClick();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Copied $label: $value'),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _showExpandedDogCardDialog(BuildContext context, int initialIdx) {
    if (dogs.isEmpty) {
      return;
    }
    HapticFeedback.mediumImpact();
    int activeIdx = initialIdx.clamp(0, dogs.length - 1);

    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close Dog Card',
      barrierColor: Colors.black.withValues(alpha: 0.62),
      transitionDuration: const Duration(milliseconds: 240),
      pageBuilder: (dialogCtx, anim, secAnim) {
        return StatefulBuilder(
          builder: (modalCtx, setModalState) {
            final DogProfile d = dogs[activeIdx];
            final bool isConf = d.activeSport.toLowerCase() == 'conformation';
            final ImageProvider? avatarImage = _resolveDogPhoto(d.profilePhotoUrl);
            final String titlesReceived = _deriveTitlesReceived(d);
            final String akcNum = d.akcNumber.trim().isNotEmpty ? d.akcNumber.trim() : 'Not set';
            final String chipNum = d.microchipNumber.trim().isNotEmpty ? d.microchipNumber.trim() : 'Not set';

            final int reqPts = d.requiredCount > 0 ? d.requiredCount : 1;
            final double primaryRatio = (d.earned / reqPts).clamp(0.0, 1.0);
            final int reqMajors = d.targetCode.toUpperCase().startsWith('GCH') ? 3 : 2;
            final double secondRatio = isConf
                ? (d.majorsEarned / reqMajors).clamp(0.0, 1.0)
                : (d.judges.length / 2).clamp(0.0, 1.0);
            final int reqJudges = isConf ? 3 : 2;
            final double thirdRatio = isConf
                ? (d.judges.length / reqJudges).clamp(0.0, 1.0)
                : (d.showsEntered > 0 ? 1.0 : 0.15);

            return BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
              child: SafeArea(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 440, maxHeight: 680),
                      child: Material(
                        color: Colors.transparent,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Top Modal Flipper Bar (< Prev Dog  |  1/5  |  Next Dog >  |  Close)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Row(
                                children: [
                                  if (dogs.length > 1) ...[
                                    FilledButton.tonalIcon(
                                      style: FilledButton.styleFrom(
                                        backgroundColor: Colors.white.withValues(alpha: 0.92),
                                        foregroundColor: const Color(0xFF0F172A),
                                        visualDensity: VisualDensity.compact,
                                      ),
                                      onPressed: () {
                                        HapticFeedback.selectionClick();
                                        setModalState(() {
                                          activeIdx = (activeIdx - 1 + dogs.length) % dogs.length;
                                        });
                                      },
                                      icon: const Icon(Icons.chevron_left, size: 18),
                                      label: const Text('Prev', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF0F172A).withValues(alpha: 0.80),
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(color: const Color(0xFFD97706)),
                                      ),
                                      child: Text(
                                        '${d.callName} (${activeIdx + 1}/${dogs.length})',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    FilledButton.tonalIcon(
                                      style: FilledButton.styleFrom(
                                        backgroundColor: Colors.white.withValues(alpha: 0.92),
                                        foregroundColor: const Color(0xFF0F172A),
                                        visualDensity: VisualDensity.compact,
                                      ),
                                      onPressed: () {
                                        HapticFeedback.selectionClick();
                                        setModalState(() {
                                          activeIdx = (activeIdx + 1) % dogs.length;
                                        });
                                      },
                                      icon: const Icon(Icons.chevron_right, size: 18),
                                      label: const Text('Next', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                                    ),
                                  ],
                                  const Spacer(),
                                  IconButton.filled(
                                    style: IconButton.styleFrom(
                                      backgroundColor: Colors.white,
                                      foregroundColor: const Color(0xFF0F172A),
                                    ),
                                    tooltip: 'Close Expanded Card',
                                    onPressed: () => Navigator.of(dialogCtx).pop(),
                                    icon: const Icon(Icons.close, size: 20),
                                  ),
                                ],
                              ),
                            ),

                            // Expanded 2.5 x 3.5 Baseball Card Body
                            Flexible(
                              child: AspectRatio(
                                aspectRatio: 2.5 / 3.5,
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(22),
                                    border: Border.all(
                                      color: const Color(0xFF0F172A),
                                      width: 3.5,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: const Color(0xFFD97706).withValues(alpha: 0.35),
                                        blurRadius: 28,
                                        spreadRadius: 2,
                                        offset: const Offset(0, 10),
                                      ),
                                    ],
                                  ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(18.5),
                                    child: Padding(
                                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 14),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.stretch,
                                        children: [
                                          // === LARGE TOP ZONE: Call Name + Reg Details | Titles Received + Portrait ===
                                          Expanded(
                                            flex: 42,
                                            child: Row(
                                              crossAxisAlignment: CrossAxisAlignment.stretch,
                                              children: [
                                                Expanded(
                                                  flex: 55,
                                                  child: Column(
                                                    crossAxisAlignment: CrossAxisAlignment.start,
                                                    children: [
                                                      Row(
                                                        children: [
                                                          Expanded(
                                                            child: Text(
                                                              d.callName,
                                                              maxLines: 1,
                                                              overflow: TextOverflow.ellipsis,
                                                              style: const TextStyle(
                                                                fontSize: 28,
                                                                fontWeight: FontWeight.w900,
                                                                height: 1.05,
                                                                color: Color(0xFF0F172A),
                                                              ),
                                                            ),
                                                          ),
                                                          if (d.sex.toUpperCase() == 'F' && onOpenHeatTracker != null)
                                                            IconButton(
                                                              visualDensity: VisualDensity.compact,
                                                              tooltip: 'Open Season / Heat Tracker',
                                                              onPressed: () {
                                                                Navigator.of(dialogCtx).pop();
                                                                onOpenHeatTracker!(d);
                                                              },
                                                              icon: const Icon(Icons.favorite, color: Colors.pink, size: 20),
                                                            ),
                                                        ],
                                                      ),
                                                      const SizedBox(height: 6),
                                                      Text(
                                                        d.registeredName.isNotEmpty
                                                            ? d.registeredName
                                                            : 'AKC Registered Name Not Set',
                                                        maxLines: 2,
                                                        overflow: TextOverflow.ellipsis,
                                                        style: const TextStyle(
                                                          fontSize: 14,
                                                          fontWeight: FontWeight.w800,
                                                          height: 1.2,
                                                          color: Color(0xFF1E293B),
                                                        ),
                                                      ),
                                                      const SizedBox(height: 4),
                                                      Text(
                                                        '${d.breed} \u2022 ${d.activeSport.replaceAll('_', ' ').toUpperCase()}',
                                                        maxLines: 1,
                                                        overflow: TextOverflow.ellipsis,
                                                        style: const TextStyle(
                                                          fontSize: 12.5,
                                                          fontWeight: FontWeight.w700,
                                                          color: Color(0xFF475569),
                                                        ),
                                                      ),
                                                      const Spacer(),
                                                      InkWell(
                                                        borderRadius: BorderRadius.circular(6),
                                                        onTap: () => _copyField(context, 'AKC Reg #', akcNum),
                                                        child: Padding(
                                                          padding: const EdgeInsets.symmetric(vertical: 2),
                                                          child: Row(
                                                            children: [
                                                              Expanded(
                                                                child: Text(
                                                                  'AKC Reg #: $akcNum',
                                                                  maxLines: 1,
                                                                  overflow: TextOverflow.ellipsis,
                                                                  style: const TextStyle(
                                                                    fontSize: 12.5,
                                                                    fontWeight: FontWeight.w800,
                                                                    color: Color(0xFF0F172A),
                                                                  ),
                                                                ),
                                                              ),
                                                              if (akcNum != 'Not set')
                                                                const Icon(Icons.copy, size: 13, color: Color(0xFF64748B)),
                                                            ],
                                                          ),
                                                        ),
                                                      ),
                                                      const SizedBox(height: 3),
                                                      InkWell(
                                                        borderRadius: BorderRadius.circular(6),
                                                        onTap: () => _copyField(context, 'Microchip #', chipNum),
                                                        child: Padding(
                                                          padding: const EdgeInsets.symmetric(vertical: 2),
                                                          child: Row(
                                                            children: [
                                                              Expanded(
                                                                child: Text(
                                                                  'Chip #: $chipNum',
                                                                  maxLines: 1,
                                                                  overflow: TextOverflow.ellipsis,
                                                                  style: const TextStyle(
                                                                    fontSize: 12.5,
                                                                    fontWeight: FontWeight.w800,
                                                                    color: Color(0xFF0F172A),
                                                                  ),
                                                                ),
                                                              ),
                                                              if (chipNum != 'Not set')
                                                                const Icon(Icons.copy, size: 13, color: Color(0xFF64748B)),
                                                            ],
                                                          ),
                                                        ),
                                                      ),
                                                      if (d.socials.isNotEmpty) ...[
                                                        const SizedBox(height: 6),
                                                        SingleChildScrollView(
                                                          scrollDirection: Axis.horizontal,
                                                          child: Row(
                                                            children: d.socials.entries.map((entry) {
                                                              return Padding(
                                                                padding: const EdgeInsets.only(right: 5),
                                                                child: InkWell(
                                                                  borderRadius: BorderRadius.circular(12),
                                                                  onTap: () => _openSocialUrl(entry.key, entry.value),
                                                                  child: Container(
                                                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                                                    decoration: BoxDecoration(
                                                                      color: const Color(0xFFF1F5F9),
                                                                      borderRadius: BorderRadius.circular(10),
                                                                      border: Border.all(color: const Color(0xFFCBD5E1)),
                                                                    ),
                                                                    child: Row(
                                                                      mainAxisSize: MainAxisSize.min,
                                                                      children: [
                                                                        const Icon(Icons.open_in_new, size: 11, color: Color(0xFF1E3A8A)),
                                                                        const SizedBox(width: 3),
                                                                        Text(
                                                                          entry.key[0].toUpperCase() + entry.key.substring(1),
                                                                          style: const TextStyle(
                                                                            fontSize: 10.5,
                                                                            fontWeight: FontWeight.w700,
                                                                            color: Color(0xFF1E3A8A),
                                                                          ),
                                                                        ),
                                                                      ],
                                                                    ),
                                                                  ),
                                                                ),
                                                              );
                                                            }).toList(),
                                                          ),
                                                        ),
                                                      ],
                                                    ],
                                                  ),
                                                ),
                                                const SizedBox(width: 14),
                                                Expanded(
                                                  flex: 45,
                                                  child: Column(
                                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                                    children: [
                                                      Container(
                                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                                                        decoration: BoxDecoration(
                                                          color: const Color(0xFFFEF3C7),
                                                          borderRadius: BorderRadius.circular(6),
                                                          border: Border.all(color: const Color(0xFFF59E0B)),
                                                        ),
                                                        child: Text(
                                                          'Titles: $titlesReceived',
                                                          textAlign: TextAlign.center,
                                                          maxLines: 1,
                                                          overflow: TextOverflow.ellipsis,
                                                          style: const TextStyle(
                                                            fontSize: 11.5,
                                                            fontWeight: FontWeight.w900,
                                                            color: Color(0xFF92400E),
                                                          ),
                                                        ),
                                                      ),
                                                      const SizedBox(height: 6),
                                                      Expanded(
                                                        child: GestureDetector(
                                                          onTap: () {
                                                            Navigator.of(dialogCtx).pop();
                                                            onEditDog(d);
                                                          },
                                                          child: Container(
                                                            decoration: BoxDecoration(
                                                              color: const Color(0xFFF1F5F9),
                                                              borderRadius: BorderRadius.circular(10),
                                                              border: Border.all(
                                                                color: const Color(0xFF0F172A),
                                                                width: 2.5,
                                                              ),
                                                            ),
                                                            clipBehavior: Clip.antiAlias,
                                                            child: avatarImage != null
                                                                ? Image(
                                                                    image: avatarImage,
                                                                    fit: BoxFit.cover,
                                                                    alignment: Alignment.topCenter,
                                                                  )
                                                                : Container(
                                                                    decoration: const BoxDecoration(
                                                                      gradient: LinearGradient(
                                                                        colors: [Color(0xFF1E3A8A), Color(0xFF2563EB)],
                                                                        begin: Alignment.topLeft,
                                                                        end: Alignment.bottomRight,
                                                                      ),
                                                                    ),
                                                                    alignment: Alignment.center,
                                                                    child: Column(
                                                                      mainAxisAlignment: MainAxisAlignment.center,
                                                                      children: [
                                                                        Text(
                                                                          d.callName.isNotEmpty
                                                                              ? d.callName[0].toUpperCase()
                                                                              : '?',
                                                                          style: const TextStyle(
                                                                            color: Colors.white,
                                                                            fontSize: 42,
                                                                            fontWeight: FontWeight.w900,
                                                                          ),
                                                                        ),
                                                                        const SizedBox(height: 4),
                                                                        const Text(
                                                                          'Tap to Add Photo',
                                                                          style: TextStyle(
                                                                            color: Colors.white70,
                                                                            fontSize: 11,
                                                                            fontWeight: FontWeight.w700,
                                                                          ),
                                                                        ),
                                                                      ],
                                                                    ),
                                                                  ),
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),

                                          const SizedBox(height: 12),

                                          // === LARGE MIDDLE ZONE: 3 Stacked Goals & Progress Tracks ===
                                          Expanded(
                                            flex: 45,
                                            child: Column(
                                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                                              crossAxisAlignment: CrossAxisAlignment.stretch,
                                              children: [
                                                _buildGoalProgressRow(
                                                  label: 'Goal: ${d.targetCode} (${d.targetName})',
                                                  trailingValue: isConf
                                                      ? '${d.earned}/${d.requiredCount} Pts'
                                                      : '${d.earned}/${d.requiredCount} Legs',
                                                  progress: primaryRatio,
                                                  barColor: const Color(0xFF1E3A8A),
                                                  large: true,
                                                ),
                                                _buildGoalProgressRow(
                                                  label: isConf ? 'Major Wins Required' : 'Qualifying Judges',
                                                  trailingValue: isConf
                                                      ? '${d.majorsEarned}/$reqMajors Majors'
                                                      : '${d.judges.length}/$reqJudges Judges',
                                                  progress: secondRatio,
                                                  barColor: const Color(0xFFD97706),
                                                  large: true,
                                                ),
                                                _buildGoalProgressRow(
                                                  label: isConf
                                                      ? 'Unique Judges \u2022 ${d.showsEntered} Shows'
                                                      : '${d.activeSport.toUpperCase()} \u2022 Trials Logged',
                                                  trailingValue: isConf
                                                      ? '${d.judges.length}/$reqJudges Judges'
                                                      : '${d.showsEntered} Trials',
                                                  progress: thirdRatio,
                                                  barColor: const Color(0xFF0D9488),
                                                  large: true,
                                                ),
                                              ],
                                            ),
                                          ),

                                          const Divider(height: 14, thickness: 1.2, color: Color(0xFFE2E8F0)),

                                          // === LARGE BOTTOM NAVIGATION BAR: Profile (Path) | + Log Show | Edit ===
                                          SizedBox(
                                            height: 40,
                                            child: Row(
                                              children: [
                                                Expanded(
                                                  child: FilledButton.icon(
                                                    style: FilledButton.styleFrom(
                                                      backgroundColor: const Color(0xFF1E3A8A),
                                                      padding: const EdgeInsets.symmetric(horizontal: 10),
                                                    ),
                                                    onPressed: () {
                                                      Navigator.of(dialogCtx).pop();
                                                      onSelectDogForRoadmap(activeIdx);
                                                    },
                                                    icon: const Icon(Icons.emoji_events_outlined, size: 16),
                                                    label: const Text(
                                                      'Profile & Path',
                                                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                FilledButton.tonalIcon(
                                                  style: FilledButton.styleFrom(
                                                    padding: const EdgeInsets.symmetric(horizontal: 12),
                                                  ),
                                                  onPressed: () {
                                                    Navigator.of(dialogCtx).pop();
                                                    onQuickLogDog(activeIdx);
                                                  },
                                                  icon: const Icon(Icons.add, size: 17),
                                                  label: const Text(
                                                    'Log',
                                                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                if (onOpenAccountMenu != null) ...[
                                        OutlinedButton.icon(
                                          style: OutlinedButton.styleFrom(
                                            visualDensity: VisualDensity.compact,
                                            foregroundColor: const Color(0xFF1E3A8A),
                                            side: const BorderSide(color: Color(0xFF93C5FD), width: 1.2),
                                          ),
                                          onPressed: onOpenAccountMenu,
                                          icon: const Icon(Icons.manage_accounts_outlined, size: 15),
                                          label: const Text(
                                            'Switch / Log Out',
                                            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                      ],
                                      OutlinedButton.icon(
                                                  style: OutlinedButton.styleFrom(
                                                    padding: const EdgeInsets.symmetric(horizontal: 12),
                                                    side: const BorderSide(color: Color(0xFF0F172A), width: 1.4),
                                                  ),
                                                  onPressed: () {
                                                    Navigator.of(dialogCtx).pop();
                                                    onEditDog(d);
                                                  },
                                                  icon: const Icon(Icons.edit_outlined, size: 16, color: Color(0xFF0F172A)),
                                                  label: const Text(
                                                    'Edit',
                                                    style: TextStyle(
                                                      fontSize: 12.5,
                                                      fontWeight: FontWeight.w800,
                                                      color: Color(0xFF0F172A),
                                                    ),
                                                  ),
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
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
      transitionBuilder: (ctx, anim, secAnim, child) {
        final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutBack);
        return FadeTransition(
          opacity: anim,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.84, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  Widget _buildGoalProgressRow({
    required String label,
    required String trailingValue,
    required double progress,
    required Color barColor,
    bool large = false,
  }) {
    return Padding(
      padding: EdgeInsets.only(bottom: large ? 0 : 7),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: large ? 12 : 8,
          vertical: large ? 9 : 5,
        ),
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(large ? 10 : 7),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: large ? 13.5 : 10.5,
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFF0F172A),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  trailingValue,
                  style: TextStyle(
                    fontSize: large ? 13 : 10,
                    fontWeight: FontWeight.w900,
                    color: const Color(0xFF1E3A8A),
                  ),
                ),
              ],
            ),
            SizedBox(height: large ? 7 : 4),
            LinearProgressIndicator(
              value: progress.clamp(0.0, 1.0),
              minHeight: large ? 8 : 5,
              borderRadius: BorderRadius.circular(large ? 6 : 4),
              color: barColor,
              backgroundColor: const Color(0xFFE2E8F0),
            ),
          ],
        ),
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
    final String titlesReceived = _deriveTitlesReceived(d);
    final String akcNum = d.akcNumber.trim().isNotEmpty ? d.akcNumber.trim() : 'Not set';
    final String chipNum = d.microchipNumber.trim().isNotEmpty ? d.microchipNumber.trim() : 'Not set';

    final int reqPts = d.requiredCount > 0 ? d.requiredCount : 1;
    final double primaryRatio = (d.earned / reqPts).clamp(0.0, 1.0);
    final int reqMajors = (d.targetCode.toUpperCase().startsWith('GCH')) ? 3 : 2;
    final double secondRatio = isConf
        ? (d.majorsEarned / reqMajors).clamp(0.0, 1.0)
        : (d.judges.length / 2).clamp(0.0, 1.0);
    final int reqJudges = isConf ? 3 : 2;
    final double thirdRatio = isConf
        ? (d.judges.length / reqJudges).clamp(0.0, 1.0)
        : (d.showsEntered > 0 ? 1.0 : 0.15);

    return AspectRatio(
      aspectRatio: 2.5 / 3.5,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isFocused ? const Color(0xFF0F172A) : const Color(0xFF94A3B8),
            width: isFocused ? 2.6 : 1.5,
          ),
          boxShadow: [
            if (isFocused)
              BoxShadow(
                color: const Color(0xFFD97706).withValues(alpha: 0.25),
                blurRadius: 16,
                spreadRadius: 1,
                offset: const Offset(0, 6),
              )
            else
              BoxShadow(
                color: const Color(0xFF0F172A).withValues(alpha: 0.08),
                blurRadius: 8,
                offset: const Offset(0, 4),
              ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(11.5),
          child: Material(
            color: Colors.white,
            child: InkWell(
              onTap: () => _showExpandedDogCardDialog(context, origIdx),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 9),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // === TOP ZONE: Left Identity Details + Right Titles Received & Framed Avatar ===
                    SizedBox(
                      height: 126,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 56,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const SizedBox(height: 2),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        d.callName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 19,
                                          fontWeight: FontWeight.w900,
                                          height: 1.05,
                                          color: Color(0xFF0F172A),
                                        ),
                                      ),
                                    ),
                                    const Icon(
                                      Icons.open_in_full,
                                      size: 11,
                                      color: Color(0xFF64748B),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  d.registeredName.isNotEmpty ? d.registeredName : 'AKC Registered Name',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    height: 1.15,
                                    color: Color(0xFF1E293B),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  d.breed,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF475569),
                                  ),
                                ),
                                Text(
                                  _formatDobAndLifeStage(d.dateOfBirth, estimated: d.dobEstimated),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Color(0xFF1E3A8A)),
                                ),
                                const Spacer(),
                                Text(
                                  'AKC Reg #: $akcNum',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF334155),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Chip #: $chipNum',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF334155),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 44,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  'Titles: $titlesReceived',
                                  textAlign: TextAlign.center,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w900,
                                    color: Color(0xFF0F172A),
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Expanded(
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF1F5F9),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: const Color(0xFF0F172A),
                                        width: 2.0,
                                      ),
                                    ),
                                    clipBehavior: Clip.antiAlias,
                                    child: avatarImage != null
                                        ? Image(
                                            image: avatarImage,
                                            fit: BoxFit.cover,
                                            alignment: Alignment.topCenter,
                                          )
                                        : Container(
                                            decoration: const BoxDecoration(
                                              gradient: LinearGradient(
                                                colors: [Color(0xFF1E3A8A), Color(0xFF2563EB)],
                                                begin: Alignment.topLeft,
                                                end: Alignment.bottomRight,
                                              ),
                                            ),
                                            alignment: Alignment.center,
                                            child: Text(
                                              d.callName.isNotEmpty
                                                  ? d.callName[0].toUpperCase()
                                                  : '?',
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 28,
                                                fontWeight: FontWeight.w900,
                                              ),
                                            ),
                                          ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 9),

                    // === MIDDLE ZONE: 3 Stacked Goals & Progress Tracks ===
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildGoalProgressRow(
                            label: 'Goal: ${d.targetCode} (${d.targetName})',
                            trailingValue: isConf
                                ? '${d.earned}/${d.requiredCount} Pts'
                                : '${d.earned}/${d.requiredCount} Legs',
                            progress: primaryRatio,
                            barColor: const Color(0xFF1E3A8A),
                          ),
                          _buildGoalProgressRow(
                            label: isConf ? 'Major Wins Required' : 'Qualifying Judges',
                            trailingValue: isConf
                                ? '${d.majorsEarned}/$reqMajors Majors'
                                : '${d.judges.length}/$reqJudges Judges',
                            progress: secondRatio,
                            barColor: const Color(0xFFD97706),
                          ),
                          _buildGoalProgressRow(
                            label: isConf
                                ? 'Unique Judges \u2022 ${d.showsEntered} Shows'
                                : '${d.activeSport.toUpperCase()} \u2022 Trials Logged',
                            trailingValue: isConf
                                ? '${d.judges.length}/$reqJudges Judges'
                                : '${d.showsEntered} Trials',
                            progress: thirdRatio,
                            barColor: const Color(0xFF0D9488),
                          ),
                        ],
                      ),
                    ),

                    const Divider(height: 8, thickness: 1, color: Color(0xFFE2E8F0)),

                    // === BOTTOM FOOTER: Profile Link (Left) | Log Button (Center) | Edit Link (Right) ===
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          InkWell(
                            borderRadius: BorderRadius.circular(6),
                            onTap: () => onSelectDogForRoadmap(origIdx),
                            child: const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 3, vertical: 4),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.account_box_outlined, size: 12, color: Color(0xFF1E3A8A)),
                                  SizedBox(width: 2),
                                  Text(
                                    'Profile',
                                    maxLines: 1,
                                    softWrap: false,
                                    overflow: TextOverflow.clip,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w900,
                                      color: Color(0xFF1E3A8A),
                                      decoration: TextDecoration.underline,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          K9TactileButton(
                            label: 'Log',
                            variant: K9TactileVariant.gold,
                            compact: true,
                            onPressed: () => onQuickLogDog(origIdx),
                          ),
                          InkWell(
                            borderRadius: BorderRadius.circular(6),
                            onTap: () => onEditDog(d),
                              onLongPress: onOpenDogHistory == null ? null : () => onOpenDogHistory!(d),
                            child: const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 3, vertical: 4),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.edit_outlined, size: 12, color: Color(0xFF0F172A)),
                                  SizedBox(width: 2),
                                  Text(
                                    'Edit',
                                    maxLines: 1,
                                    softWrap: false,
                                    overflow: TextOverflow.clip,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w900,
                                      color: Color(0xFF0F172A),
                                      decoration: TextDecoration.underline,
                                    ),
                                  ),
                                ],
                              ),
                            ),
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
                              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                              child: Wrap(
                                alignment: WrapAlignment.spaceBetween,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 12,
                                runSpacing: 8,
                                children: [
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'My Roster (${dogs.length} / $maxLabel Dogs)',
                                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
                                      ),
                                      const Text(
                                        'Tap any card to pop out full view',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: Color(0xFF475569),
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                  Wrap(
                                    spacing: 10,
                                    runSpacing: 6,
                                    children: [
                                      K9TactileButton(
                                        label: 'Current Plan: ${currentTier.toUpperCase()}',
                                        icon: Icons.workspace_premium,
                                        variant: K9TactileVariant.tonal,
                                        compact: true,
                                        borderColor: const Color(0xFF1E3A8A),
                                        borderWidth: 1.5,
                                        onPressed: onOpenSubscription,
                                      ),
                                      K9TactileButton(
                                        label: 'Add New Data',
                                        icon: Icons.add_circle_outline,
                                        variant: K9TactileVariant.primary,
                                        compact: true,
                                        borderColor: const Color(0xFFD97706),
                                        borderWidth: 1.5,
                                        onPressed: onScanOcr,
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