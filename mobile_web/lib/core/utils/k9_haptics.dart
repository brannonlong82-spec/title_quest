import 'package:flutter/services.dart';

/// Tactile feedback helpers tuned for one-handed ringside handling.
/// Safely no-ops on platforms without a haptic motor (e.g., desktop browsers).
class K9Haptics {
  static Future<void> tap() async {
    try {
      await HapticFeedback.selectionClick();
    } catch (_) {}
  }

  static Future<void> impact() async {
    try {
      await HapticFeedback.lightImpact();
    } catch (_) {}
  }

  static Future<void> success() async {
    try {
      await HapticFeedback.mediumImpact();
    } catch (_) {}
  }

  static Future<void> celebrate() async {
    try {
      await HapticFeedback.heavyImpact();
      await Future<void>.delayed(const Duration(milliseconds: 90));
      await HapticFeedback.mediumImpact();
    } catch (_) {}
  }
}