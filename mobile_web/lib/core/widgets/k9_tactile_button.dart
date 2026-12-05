import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

enum K9TactileVariant {
  primary,
  gold,
  tonal,
  outlined,
}

class K9TactileButton extends StatefulWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final K9TactileVariant variant;
  final bool textured;
  final bool outdoorMode;
  final bool compact;
  final bool expand;
  final bool loading;
  final bool enableHaptics;

  const K9TactileButton({
    super.key,
    required this.label,
    this.icon,
    required this.onPressed,
    this.variant = K9TactileVariant.primary,
    this.textured = true,
    this.outdoorMode = false,
    this.compact = false,
    this.expand = false,
    this.loading = false,
    this.enableHaptics = true,
  });

  @override
  State<K9TactileButton> createState() => _K9TactileButtonState();
}

class _K9TactileButtonState extends State<K9TactileButton> {
  bool _pressed = false;
  bool _hovered = false;

  bool get _enabled => widget.onPressed != null && !widget.loading;

  void _handleTapDown(TapDownDetails _) {
    if (!_enabled) return;
    setState(() => _pressed = true);
  }

  void _handleTapUp(TapUpDetails _) {
    if (!_enabled) return;
    setState(() => _pressed = false);
  }

  void _handleTapCancel() {
    if (_pressed) {
      setState(() => _pressed = false);
    }
  }

  void _handleTap() {
    if (!_enabled) return;
    if (widget.enableHaptics) {
      HapticFeedback.lightImpact();
    }
    widget.onPressed?.call();
  }

  List<Color> _gradientColors() {
    if (!_enabled) {
      return const [Color(0xFFE2E8F0), Color(0xFFCBD5E1)];
    }
    if (widget.outdoorMode) {
      switch (widget.variant) {
        case K9TactileVariant.primary:
          return const [Colors.black, Color(0xFF111827)];
        case K9TactileVariant.gold:
          return const [Color(0xFFB45309), Color(0xFF92400E)];
        case K9TactileVariant.tonal:
          return const [Colors.white, Color(0xFFF1F5F9)];
        case K9TactileVariant.outlined:
          return const [Colors.white, Colors.white];
      }
    }

    switch (widget.variant) {
      case K9TactileVariant.primary:
        return _hovered
            ? const [Color(0xFF2563EB), Color(0xFF1E3A8A), Color(0xFF0F172A)]
            : const [Color(0xFF1E3A8A), Color(0xFF172554), Color(0xFF0F172A)];
      case K9TactileVariant.gold:
        return _hovered
            ? const [Color(0xFFFBBF24), Color(0xFFD97706), Color(0xFFB45309)]
            : const [Color(0xFFF59E0B), Color(0xFFD97706), Color(0xFF92400E)];
      case K9TactileVariant.tonal:
        return _hovered
            ? const [Color(0xFFEFF6FF), Color(0xFFDBEAFE)]
            : const [Color(0xFFF8FAFC), Color(0xFFEFF6FF)];
      case K9TactileVariant.outlined:
        return _hovered
            ? const [Color(0xFFF8FAFC), Color(0xFFF1F5F9)]
            : const [Colors.white, Color(0xFFFAFAFA)];
    }
  }

  Color _foregroundColor() {
    if (!_enabled) return const Color(0xFF94A3B8);
    if (widget.outdoorMode) {
      switch (widget.variant) {
        case K9TactileVariant.primary:
        case K9TactileVariant.gold:
          return Colors.white;
        case K9TactileVariant.tonal:
        case K9TactileVariant.outlined:
          return Colors.black;
      }
    }
    switch (widget.variant) {
      case K9TactileVariant.primary:
      case K9TactileVariant.gold:
        return Colors.white;
      case K9TactileVariant.tonal:
        return const Color(0xFF1E3A8A);
      case K9TactileVariant.outlined:
        return const Color(0xFF0F172A);
    }
  }

  Border _borderSide() {
    if (widget.outdoorMode) {
      return Border.all(
        color: Colors.black,
        width: 2.0,
      );
    }
    if (!_enabled) {
      return Border.all(color: const Color(0xFFCBD5E1), width: 1.0);
    }
    switch (widget.variant) {
      case K9TactileVariant.primary:
        return Border.all(
          color: Colors.white.withValues(alpha: 0.22),
          width: 1.0,
        );
      case K9TactileVariant.gold:
        return Border.all(
          color: const Color(0xFFFEF3C7).withValues(alpha: 0.55),
          width: 1.0,
        );
      case K9TactileVariant.tonal:
        return Border.all(
          color: const Color(0xFFBFDBFE),
          width: 1.2,
        );
      case K9TactileVariant.outlined:
        return Border.all(
          color: _hovered ? const Color(0xFF1E3A8A) : const Color(0xFFCBD5E1),
          width: 1.4,
        );
    }
  }

  List<BoxShadow> _shadows() {
    if (!_enabled || widget.outdoorMode) return const [];
    final double blur = _pressed ? 3.0 : (_hovered ? 12.0 : 8.0);
    final double yOff = _pressed ? 1.0 : (_hovered ? 5.0 : 3.0);

    Color shadowColor;
    switch (widget.variant) {
      case K9TactileVariant.primary:
        shadowColor = const Color(0xFF0F172A).withValues(alpha: _pressed ? 0.14 : 0.24);
        break;
      case K9TactileVariant.gold:
        shadowColor = const Color(0xFFB45309).withValues(alpha: _pressed ? 0.16 : 0.30);
        break;
      case K9TactileVariant.tonal:
      case K9TactileVariant.outlined:
        shadowColor = const Color(0xFF0F172A).withValues(alpha: _pressed ? 0.04 : 0.08);
        break;
    }

    return [
      BoxShadow(
        color: shadowColor,
        blurRadius: blur,
        offset: Offset(0, yOff),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final fg = _foregroundColor();
    final radius = BorderRadius.circular(widget.compact ? 10 : 13);
    final double hPad = widget.compact ? 11 : 16;
    final double vPad = widget.compact ? 7 : 11;
    final double fontSize = widget.compact ? 12 : 13.5;
    final double iconSize = widget.compact ? 15 : 18;

    Widget content = Row(
      mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (widget.loading) ...[
          SizedBox(
            width: iconSize,
            height: iconSize,
            child: CircularProgressIndicator(
              strokeWidth: 2.0,
              color: fg,
            ),
          ),
          const SizedBox(width: 8),
        ] else if (widget.icon != null) ...[
          Icon(widget.icon, size: iconSize, color: fg),
          SizedBox(width: widget.compact ? 5 : 7),
        ],
        Flexible(
          child: Text(
            widget.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: fg,
              fontSize: fontSize,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.2,
            ),
          ),
        ),
      ],
    );

    Widget box = AnimatedScale(
      scale: _pressed ? 0.965 : 1.0,
      duration: const Duration(milliseconds: 95),
      curve: Curves.easeOutCubic,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: LinearGradient(
            colors: _gradientColors(),
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
          border: _borderSide(),
          boxShadow: _shadows(),
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: Stack(
            children: [
              if (widget.textured && !widget.outdoorMode && _enabled)
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: _TactileTexturePainter(
                        tintColor: (widget.variant == K9TactileVariant.primary ||
                                widget.variant == K9TactileVariant.gold)
                            ? Colors.white
                            : const Color(0xFF1E3A8A),
                      ),
                    ),
                  ),
                ),
              Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: radius,
                  onTap: _enabled ? _handleTap : null,
                  onTapDown: _handleTapDown,
                  onTapUp: _handleTapUp,
                  onTapCancel: _handleTapCancel,
                  onHover: (h) {
                    if (_hovered != h) setState(() => _hovered = h);
                  },
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: hPad, vertical: vPad),
                    child: content,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (widget.expand) {
      return SizedBox(width: double.infinity, child: box);
    }
    return box;
  }
}

class _TactileTexturePainter extends CustomPainter {
  final Color tintColor;

  const _TactileTexturePainter({required this.tintColor});

  @override
  void paint(Canvas canvas, Size size) {
    final diagPaint = Paint()
      ..color = tintColor.withValues(alpha: 0.045)
      ..strokeWidth = 1.0;

    const double step = 8.0;
    for (double x = -size.height; x < size.width + size.height; x += step) {
      canvas.drawLine(
        Offset(x, 0),
        Offset(x + size.height, size.height),
        diagPaint,
      );
    }

    // Subtle top rim highlight for tactile bevel feel
    final highlightPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          tintColor.withValues(alpha: 0.14),
          tintColor.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height * 0.45));
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height * 0.45), highlightPaint);
  }

  @override
  bool shouldRepaint(covariant _TactileTexturePainter oldDelegate) {
    return oldDelegate.tintColor != tintColor;
  }
}