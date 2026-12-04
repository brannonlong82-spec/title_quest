import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class TitleQuestTheme {
  // Brand Palette
  static const Color navyPrimary = Color(0xFF0F172A);
  static const Color royalBlue = Color(0xFF1E3A8A);
  static const Color goldAccent = Color(0xFFD97706);
  static const Color goldLight = Color(0xFFFEF3C7);
  static const Color emeraldSuccess = Color(0xFF059669);
  static const Color surfaceLight = Color(0xFFF8FAFC);
  static const Color borderSubtle = Color(0xFFE2E8F0);

  static ThemeData build({required bool outdoorMode}) {
    final baseColorScheme = outdoorMode
        ? const ColorScheme.light(
            primary: Colors.black,
            onPrimary: Colors.white,
            secondary: Color(0xFFB45309),
            onSecondary: Colors.white,
            surface: Colors.white,
            onSurface: Colors.black,
            outline: Colors.black,
          )
        : ColorScheme.fromSeed(
            seedColor: royalBlue,
            primary: royalBlue,
            secondary: goldAccent,
            surface: surfaceLight,
            brightness: Brightness.light,
          );

    final baseText = outdoorMode
        ? ThemeData.light().textTheme
        : GoogleFonts.interTextTheme();

    final displayFont = outdoorMode
        ? baseText
        : GoogleFonts.plusJakartaSansTextTheme(baseText);

    final textTheme = displayFont.copyWith(
      headlineMedium: displayFont.headlineMedium?.copyWith(
        fontWeight: FontWeight.w800,
        letterSpacing: -0.5,
        color: outdoorMode ? Colors.black : navyPrimary,
      ),
      titleLarge: displayFont.titleLarge?.copyWith(
        fontWeight: FontWeight.w800,
        letterSpacing: -0.3,
        color: outdoorMode ? Colors.black : navyPrimary,
      ),
      titleMedium: displayFont.titleMedium?.copyWith(
        fontWeight: FontWeight.w700,
        color: outdoorMode ? Colors.black : navyPrimary,
      ),
      bodyMedium: baseText.bodyMedium?.copyWith(
        color: outdoorMode ? Colors.black : const Color(0xFF1E293B),
        height: 1.35,
      ),
      labelLarge: baseText.labelLarge?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: 0.2,
      ),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: baseColorScheme,
      scaffoldBackgroundColor: outdoorMode ? Colors.white : surfaceLight,
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: outdoorMode ? Colors.white : surfaceLight,
        foregroundColor: outdoorMode ? Colors.black : navyPrimary,
        elevation: 0,
        scrolledUnderElevation: outdoorMode ? 0 : 1,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge,
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: outdoorMode ? 0 : 1.5,
        shadowColor: navyPrimary.withValues(alpha: 0.08),
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: outdoorMode ? Colors.black : borderSubtle,
            width: outdoorMode ? 2.2 : 1.0,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: outdoorMode ? Colors.black : royalBlue,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: outdoorMode ? Colors.black : royalBlue,
          side: BorderSide(
            color: outdoorMode ? Colors.black : const Color(0xFFCBD5E1),
            width: outdoorMode ? 2.0 : 1.2,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: outdoorMode ? Colors.black : const Color(0xFFCBD5E1),
            width: outdoorMode ? 2.0 : 1.0,
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: outdoorMode ? Colors.black : const Color(0xFFCBD5E1),
            width: outdoorMode ? 2.0 : 1.0,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: outdoorMode ? Colors.black : royalBlue,
            width: 2.0,
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        side: BorderSide(
          color: outdoorMode ? Colors.black : borderSubtle,
          width: outdoorMode ? 1.8 : 1.0,
        ),
        labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        indicatorColor: outdoorMode
            ? Colors.amber.shade300
            : royalBlue.withValues(alpha: 0.12),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            color: outdoorMode
                ? Colors.black
                : (selected ? royalBlue : const Color(0xFF64748B)),
          );
        }),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: outdoorMode ? Colors.black : royalBlue,
        linearTrackColor: outdoorMode
            ? Colors.grey.shade300
            : const Color(0xFFE2E8F0),
      ),
    );
  }
}