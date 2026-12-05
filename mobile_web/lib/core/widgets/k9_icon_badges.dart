import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// High-impact gradient icon badge tailored to canine sports, health, and titles.
class K9SportIconBadge extends StatelessWidget {
  final String sport;
  final double size;

  const K9SportIconBadge({
    super.key,
    required this.sport,
    this.size = 36,
  });

  @override
  Widget build(BuildContext context) {
    final s = sport.trim().toLowerCase();
    IconData icon;
    List<Color> colors;

    switch (s) {
      case 'conformation':
        icon = LucideIcons.crown;
        colors = const [Color(0xFF1E3A8A), Color(0xFFD97706)];
        break;
      case 'agility':
        icon = LucideIcons.zap;
        colors = const [Color(0xFF065F46), Color(0xFF10B981)];
        break;
      case 'rally':
        icon = LucideIcons.compass;
        colors = const [Color(0xFF1D4ED8), Color(0xFF38BDF8)];
        break;
      case 'obedience':
        icon = LucideIcons.award;
        colors = const [Color(0xFF4338CA), Color(0xFF818CF8)];
        break;
      case 'scent_work':
        icon = LucideIcons.wind;
        colors = const [Color(0xFFB45309), Color(0xFFF59E0B)];
        break;
      case 'fast_cat':
        icon = LucideIcons.timer;
        colors = const [Color(0xFFBE123C), Color(0xFFFB7185)];
        break;
      case 'therapy':
        icon = LucideIcons.heartHandshake;
        colors = const [Color(0xFF0F766E), Color(0xFF2DD4BF)];
        break;
      case 'health':
      case 'ofa':
        icon = LucideIcons.shieldCheck;
        colors = const [Color(0xFF047857), Color(0xFF34D399)];
        break;
      default:
        icon = LucideIcons.trophy;
        colors = const [Color(0xFF1E3A8A), Color(0xFF3B82F6)];
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: colors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(size * 0.30),
        boxShadow: [
          BoxShadow(
            color: colors.first.withValues(alpha: 0.28),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Icon(
        icon,
        color: Colors.white,
        size: size * 0.54,
      ),
    );
  }
}

/// Framed navigation icon with subtle pill highlight when selected.
class K9NavIcon extends StatelessWidget {
  final IconData icon;
  final bool selected;

  const K9NavIcon({
    super.key,
    required this.icon,
    this.selected = false,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        gradient: selected
            ? const LinearGradient(
                colors: [Color(0xFF1E3A8A), Color(0xFF2563EB)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              )
            : null,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Icon(
        icon,
        size: 21,
        color: selected ? Colors.white : const Color(0xFF475569),
      ),
    );
  }
}