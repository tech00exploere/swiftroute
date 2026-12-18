import 'package:flutter/material.dart';

class AppTheme {
  // Brand & Surface Palette
  static const Color accentOrange = Color(0xFFF15A29);
  static const Color electricBlue = Color(0xFF1D4ED8);
  static const Color skyAccent = Color(0xFF38BDF8);
  static const Color obsidianslate = Color(0xFF0F172A);
  static const Color slateSurface = Color(0xFF1E293B);
  static const Color canvasBg = Color(0xFFF8FAFC);
  static const Color softSurface = Color(0xFFF1F5F9);
  static const Color cardWhite = Color(0xFFFFFFFF);
  static const Color borderSubtle = Color(0xFFE2E8F0);
  static const Color warmAmber = Color(0xFFF59E0B);

  // Text Contrast Tokens
  static const Color textDark = Color(0xFF0F172A);
  static const Color textMuted = Color(0xFF475569);
  static const Color textOnDarkMuted = Color(0xFFCBD5E1);

  // Semantic Aliases
  static const Color deepCharcoal = obsidianslate;
  static const Color deliveryOrange = accentOrange;
  static const Color successGreen = Color(0xFF059669);
  static const Color emeraldLight = Color(0xFF10B981);
  static const Color errorRed = Color(0xFFDC2626);

  // High-Contrast Status Pill Tokens
  static const Color statusSearchingBg = Color(0xFFFEF3C7);
  static const Color statusSearchingText = Color(0xFF92400E);
  static const Color statusTransitBg = Color(0xFFE0E7FF);
  static const Color statusTransitText = Color(0xFF3730A3);
  static const Color statusDeliveredBg = Color(0xFFD1FAE5);
  static const Color statusDeliveredText = Color(0xFF065F46);
  static const Color statusErrorBg = Color(0xFFFEE2E2);
  static const Color statusErrorText = Color(0xFF991B1B);

  // Spacing Scale
  static const double spaceXs = 4;
  static const double spaceSm = 8;
  static const double spaceMd = 16;
  static const double spaceLg = 24;

  // Corner Radii
  static const double radiusSm = 10;
  static const double radiusMd = 14;
  static const double radiusLg = 18;
  static const double radiusXl = 22;

  // Responsive Layout Constraints
  static const double maxContentWidth = 520;
  static const double minTouchTarget = 48;

  // Elevation Shadows
  static const BoxShadow cardShadow = BoxShadow(
    color: Color(0x0D0F172A),
    blurRadius: 16,
    offset: Offset(0, 4),
  );

  static const BoxShadow elevatedShadow = BoxShadow(
    color: Color(0x180F172A),
    blurRadius: 24,
    offset: Offset(0, 8),
  );

  // Typography Scale
  static const TextStyle headingLg = TextStyle(
    fontSize: 20,
    fontWeight: FontWeight.w800,
    color: textDark,
    letterSpacing: -0.4,
  );

  static const TextStyle headingMd = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w700,
    color: textDark,
    letterSpacing: -0.2,
  );

  static const TextStyle bodyText = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w500,
    color: textDark,
    height: 1.4,
  );

  static const TextStyle caption = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w500,
    color: textMuted,
    height: 1.35,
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
        secondary: accentOrange,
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
          borderRadius: BorderRadius.circular(radiusLg),
          side: const BorderSide(color: borderSubtle),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: obsidianslate,
          foregroundColor: Colors.white,
          minimumSize: const Size(minTouchTarget, 50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusMd),
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: obsidianslate,
          minimumSize: const Size(minTouchTarget, 48),
          side: const BorderSide(color: borderSubtle),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusMd),
          ),
          textStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          borderSide: const BorderSide(color: borderSubtle),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          borderSide: const BorderSide(color: borderSubtle),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          borderSide: const BorderSide(color: obsidianslate, width: 2),
        ),
      ),
    );
  }
}
