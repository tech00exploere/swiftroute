import 'package:flutter/material.dart';

class AppTheme {
  // Quiet Luxury Mobility Palette
  static const Color canvasBg = Color(0xFFF8FAFC);
  static const Color cardWhite = Color(0xFFFFFFFF);
  static const Color borderSubtle = Color(0xFFE2E8F0);
  static const Color obsidianslate = Color(0xFF0F172A);
  static const Color warmAmber = Color(0xFFF59E0B);
  static const Color textMuted = Color(0xFF64748B);
  static const Color textDark = Color(0xFF0F172A);

  // Legacy Theme Alias Compatibility
  static const Color deepCharcoal = Color(0xFF0F172A);
  static const Color deliveryOrange = Color(0xFF0F172A);
  static const Color successGreen = Color(0xFF059669);
  static const Color errorRed = Color(0xFFDC2626);

  // Status Pill Colors
  static const Color statusSearchingBg = Color(0xFFFEF3C7);
  static const Color statusSearchingText = Color(0xFFB45309);
  static const Color statusTransitBg = Color(0xFFE0E7FF);
  static const Color statusTransitText = Color(0xFF4338CA);
  static const Color statusDeliveredBg = Color(0xFFD1FAE5);
  static const Color statusDeliveredText = Color(0xFF047857);

  static const BoxShadow cardShadow = BoxShadow(
    color: Color(0x0A0F172A),
    blurRadius: 16,
    offset: Offset(0, 4),
  );

  static TextStyle currencyStyle({
    required double fontSize,
    Color color = obsidianslate,
    FontWeight fontWeight = FontWeight.w800,
  }) {
    return TextStyle(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: -0.8,
    );
  }

  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: canvasBg,
      colorScheme: ColorScheme.fromSeed(
        seedColor: obsidianslate,
        primary: obsidianslate,
        surface: cardWhite,
        onSurface: textDark,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: obsidianslate,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.bold,
          color: Colors.white,
        ),
      ),
      cardTheme: CardThemeData(
        color: cardWhite,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: borderSubtle),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: obsidianslate,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: borderSubtle),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: borderSubtle),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: obsidianslate, width: 2),
        ),
      ),
    );
  }
}
