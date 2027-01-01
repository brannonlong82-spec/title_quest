import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class TitleQuestTheme {
  static const Color navyPrimary = Color(0xFF0F172A);
  static const Color royalBlue = Color(0xFF1E3A8A);
  static const Color goldAccent = Color(0xFFD97706);
  static const Color goldLight = Color(0xFFFEF3C7);
  static const Color emeraldSuccess = Color(0xFF059669);
  static const Color canvasLight = Color(0xFFF4F6FA);
  static const Color surfaceWhite = Color(0xFFFFFFFF);
  static const Color surfaceTonal = Color(0xFFF1F5F9);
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
            surface: surfaceWhite,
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
        letterSpacing: -0.6,
        color: outdoorMode ? Colors.black : navyPrimary,
      ),
      titleLarge: displayFont.titleLarge?.copyWith(
        fontWeight: FontWeight.w800,
        letterSpacing: -0.4,
        color: outdoorMode ? Colors.black : navyPrimary,
      ),
      titleMedium: displayFont.titleMedium?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
        color: outdoorMode ? Colors.black : navyPrimary,
      ),
      bodyMedium: baseText.bodyMedium?.copyWith(
        color: outdoorMode ? Colors.black : const Color(0xFF1E293B),
        height: 1.4,
      ),
      labelLarge: baseText.labelLarge?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: 0.15,
      ),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: baseColorScheme,
      scaffoldBackgroundColor: outdoorMode ? Colors.white : canvasLight,
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: outdoorMode ? Colors.white : surfaceWhite,
        foregroundColor: outdoorMode ? Colors.black : navyPrimary,
        elevation: 0,
        scrolledUnderElevation: outdoorMode ? 0 : 0.5,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge,
      ),
      cardTheme: CardThemeData(
        color: surfaceWhite,
        surfaceTintColor: Colors.transparent,
        elevation: outdoorMode ? 0 : 3,
        shadowColor: navyPrimary.withValues(alpha: 0.06),
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: outdoorMode
              ? const BorderSide(color: Colors.black, width: 2.2)
              : BorderSide.none,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: outdoorMode ? Colors.black : royalBlue,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: outdoorMode ? Colors.black : royalBlue,
          backgroundColor: outdoorMode ? Colors.white : surfaceTonal,
          side: outdoorMode
              ? const BorderSide(color: Colors.black, width: 2.0)
              : BorderSide.none,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: outdoorMode ? Colors.white : surfaceTonal,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: outdoorMode
              ? const BorderSide(color: Colors.black, width: 2.0)
              : BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: outdoorMode
              ? const BorderSide(color: Colors.black, width: 2.0)
              : BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(
            color: outdoorMode ? Colors.black : royalBlue,
            width: 2.0,
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: outdoorMode ? Colors.white : surfaceTonal,
        selectedColor: outdoorMode
            ? Colors.amber.shade300
            : royalBlue.withValues(alpha: 0.14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
        side: outdoorMode
            ? const BorderSide(color: Colors.black, width: 1.8)
            : BorderSide.none,
        labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surfaceWhite,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shadowColor: navyPrimary.withValues(alpha: 0.08),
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