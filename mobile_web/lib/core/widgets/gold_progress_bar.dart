import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../theme.dart';

class GoldTitleProgressBar extends StatelessWidget {
  final double progress;
  final bool outdoorMode;
  final double height;

  const GoldTitleProgressBar({
    super.key,
    required this.progress,
    this.outdoorMode = false,
    this.height = 10,
  });

  @override
  Widget build(BuildContext context) {
    final clamped = progress.clamp(0.0, 1.0);
    final isCloseOrComplete = clamped >= 0.75;

    final trackColor = outdoorMode
        ? Colors.grey.shade300
        : const Color(0xFFE2E8F0);

    final fillGradient = outdoorMode
        ? const LinearGradient(colors: [Colors.black, Colors.black])
        : LinearGradient(
            colors: isCloseOrComplete
                ? const [Color(0xFFB45309), TitleQuestTheme.goldAccent, Color(0xFFF59E0B)]
                : const [TitleQuestTheme.royalBlue, TitleQuestTheme.goldAccent],
          );

    return Container(
      height: height,
      width: double.infinity,
      decoration: BoxDecoration(
        color: trackColor,
        borderRadius: BorderRadius.circular(height / 2),
        border: outdoorMode ? Border.all(color: Colors.black, width: 1.2) : null,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final targetWidth = constraints.maxWidth * clamped;
          return Align(
            alignment: Alignment.centerLeft,
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: targetWidth),
              duration: 650.ms,
              curve: Curves.easeOutCubic,
              builder: (context, animatedWidth, _) {
                Widget bar = Container(
                  width: animatedWidth,
                  height: height,
                  decoration: BoxDecoration(
                    gradient: fillGradient,
                    borderRadius: BorderRadius.circular(height / 2),
                    boxShadow: (!outdoorMode && isCloseOrComplete && animatedWidth > 8)
                        ? [
                            BoxShadow(
                              color: TitleQuestTheme.goldAccent.withValues(alpha: 0.35),
                              blurRadius: 6,
                              offset: const Offset(0, 1),
                            ),
                          ]
                        : null,
                  ),
                );

                if (!outdoorMode && isCloseOrComplete && clamped > 0) {
                  bar = bar
                      .animate(onPlay: (c) => c.repeat(period: 2600.ms))
                      .shimmer(
                        duration: 1200.ms,
                        color: Colors.white.withValues(alpha: 0.45),
                      );
                }
                return bar;
              },
            ),
          );
        },
      ),
    );
  }
}