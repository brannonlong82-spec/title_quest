import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

enum K9EmptyIllustrationType {
  roster,
  roadmap,
  trials,
  health,
  kennel,
}

/// Reusable, brand-aligned empty state with custom vector micro-illustrations,
/// gentle micro-animation, and clear primary/secondary calls to action.
class K9EmptyState extends StatelessWidget {
  final K9EmptyIllustrationType type;
  final String title;
  final String subtitle;
  final String? primaryLabel;
  final IconData? primaryIcon;
  final VoidCallback? onPrimaryPressed;
  final String? secondaryLabel;
  final IconData? secondaryIcon;
  final VoidCallback? onSecondaryPressed;
  final bool compact;

  const K9EmptyState({
    super.key,
    required this.type,
    required this.title,
    required this.subtitle,
    this.primaryLabel,
    this.primaryIcon,
    this.onPrimaryPressed,
    this.secondaryLabel,
    this.secondaryIcon,
    this.onSecondaryPressed,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final artSize = compact ? 92.0 : 128.0;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 18 : 24,
        vertical: compact ? 20 : 32,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.04),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _K9MicroIllustration(type: type, size: artSize)
              .animate(onPlay: (c) => c.repeat(reverse: true))
              .moveY(begin: -3, end: 3, duration: 2200.ms, curve: Curves.easeInOut),
          SizedBox(height: compact ? 12 : 18),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: compact ? 16 : 19,
              fontWeight: FontWeight.w800,
              color: const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: compact ? 12.5 : 13.5,
                height: 1.4,
                color: const Color(0xFF475569),
              ),
            ),
          ),
          if (primaryLabel != null && onPrimaryPressed != null) ...[
            SizedBox(height: compact ? 14 : 20),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF1E3A8A),
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: onPrimaryPressed,
                  icon: Icon(primaryIcon ?? LucideIcons.plus, size: 17),
                  label: Text(
                    primaryLabel!,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                if (secondaryLabel != null && onSecondaryPressed != null)
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: onSecondaryPressed,
                    icon: Icon(secondaryIcon ?? LucideIcons.scanLine, size: 17),
                    label: Text(
                      secondaryLabel!,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    ).animate().fadeIn(duration: 320.ms).scale(
          begin: const Offset(0.97, 0.97),
          end: const Offset(1.0, 1.0),
          duration: 320.ms,
          curve: Curves.easeOutCubic,
        );
  }
}

class _K9MicroIllustration extends StatelessWidget {
  final K9EmptyIllustrationType type;
  final double size;

  const _K9MicroIllustration({
    required this.type,
    required this.size,
  });

  @override
  Widget build(BuildContext context) {
    final palette = _paletteFor(type);

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Soft concentric backdrop
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  palette.primary.withValues(alpha: 0.16),
                  palette.accent.withValues(alpha: 0.05),
                  Colors.transparent,
                ],
              ),
            ),
          ),
          // Custom geometric & ribbon vector backdrop
          CustomPaint(
            size: Size(size, size),
            painter: _K9BackdropPainter(
              primary: palette.primary,
              accent: palette.accent,
            ),
          ),
          // Center elevated emblem
          Container(
            width: size * 0.52,
            height: size * 0.52,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [palette.primary, palette.secondary],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(size * 0.16),
              boxShadow: [
                BoxShadow(
                  color: palette.primary.withValues(alpha: 0.28),
                  blurRadius: 12,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: Icon(
              palette.centerIcon,
              color: Colors.white,
              size: size * 0.26,
            ),
          ),
          // Orbiting gold/emerald micro-badge
          Positioned(
            right: size * 0.14,
            bottom: size * 0.15,
            child: Container(
              width: size * 0.24,
              height: size * 0.24,
              decoration: BoxDecoration(
                color: palette.accent,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2.5),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.12),
                    blurRadius: 6,
                  ),
                ],
              ),
              child: Icon(
                palette.badgeIcon,
                color: Colors.white,
                size: size * 0.13,
              ),
            ),
          ),
        ],
      ),
    );
  }

  _IllustrationPalette _paletteFor(K9EmptyIllustrationType t) {
    switch (t) {
      case K9EmptyIllustrationType.roster:
        return const _IllustrationPalette(
          primary: Color(0xFF1E3A8A),
          secondary: Color(0xFF2563EB),
          accent: Color(0xFFD97706),
          centerIcon: LucideIcons.dog,
          badgeIcon: LucideIcons.sparkles,
        );
      case K9EmptyIllustrationType.roadmap:
        return const _IllustrationPalette(
          primary: Color(0xFF1E3A8A),
          secondary: Color(0xFF0F172A),
          accent: Color(0xFF16A34A),
          centerIcon: LucideIcons.trophy,
          badgeIcon: LucideIcons.flag,
        );
      case K9EmptyIllustrationType.trials:
        return const _IllustrationPalette(
          primary: Color(0xFF1D4ED8),
          secondary: Color(0xFF0284C7),
          accent: Color(0xFFD97706),
          centerIcon: LucideIcons.calendarDays,
          badgeIcon: LucideIcons.compass,
        );
      case K9EmptyIllustrationType.health:
        return const _IllustrationPalette(
          primary: Color(0xFF065F46),
          secondary: Color(0xFF10B981),
          accent: Color(0xFF0284C7),
          centerIcon: LucideIcons.heartPulse,
          badgeIcon: LucideIcons.shieldCheck,
        );
      case K9EmptyIllustrationType.kennel:
        return const _IllustrationPalette(
          primary: Color(0xFF312E81),
          secondary: Color(0xFF4F46E5),
          accent: Color(0xFFD97706),
          centerIcon: LucideIcons.award,
          badgeIcon: LucideIcons.crown,
        );
    }
  }
}

class _IllustrationPalette {
  final Color primary;
  final Color secondary;
  final Color accent;
  final IconData centerIcon;
  final IconData badgeIcon;

  const _IllustrationPalette({
    required this.primary,
    required this.secondary,
    required this.accent,
    required this.centerIcon,
    required this.badgeIcon,
  });
}

class _K9BackdropPainter extends CustomPainter {
  final Color primary;
  final Color accent;

  _K9BackdropPainter({required this.primary, required this.accent});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width * 0.39;

    // Dashed orbital ring
    final dashPaint = Paint()
      ..color = primary.withValues(alpha: 0.24)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;

    const segments = 18;
    for (int i = 0; i < segments; i++) {
      final startAngle = (i * 2 * math.pi) / segments;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        startAngle,
        (math.pi / segments) * 0.9,
        false,
        dashPaint,
      );
    }

    // Top-left decorative sparkle dots
    final dotPaint = Paint()..color = accent.withValues(alpha: 0.55);
    canvas.drawCircle(Offset(size.width * 0.20, size.height * 0.24), 3.2, dotPaint);
    canvas.drawCircle(Offset(size.width * 0.15, size.height * 0.33), 2.0, dotPaint);
    canvas.drawCircle(Offset(size.width * 0.80, size.height * 0.22), 2.6, dotPaint);
  }

  @override
  bool shouldRepaint(covariant _K9BackdropPainter oldDelegate) =>
      oldDelegate.primary != primary || oldDelegate.accent != accent;
}