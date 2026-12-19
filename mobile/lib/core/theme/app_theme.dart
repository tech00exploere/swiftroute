import 'package:flutter/material.dart';

/// Semantic Light/Dark palette registered via Material 3 [ThemeExtension] so
/// theme switches smoothly interpolate across every surface and control.
@immutable
class SwiftRoutePalette extends ThemeExtension<SwiftRoutePalette> {
  const SwiftRoutePalette({
    required this.canvas,
    required this.surface,
    required this.subtleSurface,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
    required this.textSubtle,
    required this.brandPrimary,
    required this.brandPrimaryHover,
    required this.onBrandPrimary,
    required this.telemetryBlue,
    required this.success,
    required this.warning,
    required this.error,
    required this.heroStart,
    required this.heroEnd,
    required this.navSurface,
  });

  final Color canvas;
  final Color surface;
  final Color subtleSurface;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;
  final Color textSubtle;
  final Color brandPrimary;
  final Color brandPrimaryHover;
  final Color onBrandPrimary;
  final Color telemetryBlue;
  final Color success;
  final Color warning;
  final Color error;
  final Color heroStart;
  final Color heroEnd;
  final Color navSurface;

  static const SwiftRoutePalette light = SwiftRoutePalette(
    canvas: Color(0xFFF6F8FC),
    surface: Color(0xFFFFFFFF),
    subtleSurface: Color(0xFFEEF2F9),
    border: Color(0xFFE3E8F2),
    textPrimary: Color(0xFF0E1525),
    textSecondary: Color(0xFF475569),
    textSubtle: Color(0xFF64748B),
    brandPrimary: Color(0xFFF15A29),
    brandPrimaryHover: Color(0xFFD9481E),
    onBrandPrimary: Colors.white,
    telemetryBlue: Color(0xFF2563EB),
    success: Color(0xFF059669),
    warning: Color(0xFFD97706),
    error: Color(0xFFDC2626),
    heroStart: Color(0xFF0E1525),
    heroEnd: Color(0xFF172542),
    navSurface: Color(0xFFFFFFFF),
  );

  static const SwiftRoutePalette dark = SwiftRoutePalette(
    canvas: Color(0xFF0A0F1D),
    surface: Color(0xFF111A2E),
    subtleSurface: Color(0xFF19243D),
    border: Color(0xFF243352),
    textPrimary: Color(0xFFF8FAFC),
    textSecondary: Color(0xFFCBD5E1),
    textSubtle: Color(0xFF94A3B8),
    brandPrimary: Color(0xFFFF6B3D),
    brandPrimaryHover: Color(0xFFF15A29),
    onBrandPrimary: Colors.white,
    telemetryBlue: Color(0xFF38BDF8),
    success: Color(0xFF10B981),
    warning: Color(0xFFFBBF24),
    error: Color(0xFFF87171),
    heroStart: Color(0xFF0B1222),
    heroEnd: Color(0xFF16233E),
    navSurface: Color(0xFF0D1426),
  );

  @override
  SwiftRoutePalette copyWith({
    Color? canvas,
    Color? surface,
    Color? subtleSurface,
    Color? border,
    Color? textPrimary,
    Color? textSecondary,
    Color? textSubtle,
    Color? brandPrimary,
    Color? brandPrimaryHover,
    Color? onBrandPrimary,
    Color? telemetryBlue,
    Color? success,
    Color? warning,
    Color? error,
    Color? heroStart,
    Color? heroEnd,
    Color? navSurface,
  }) {
    return SwiftRoutePalette(
      canvas: canvas ?? this.canvas,
      surface: surface ?? this.surface,
      subtleSurface: subtleSurface ?? this.subtleSurface,
      border: border ?? this.border,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textSubtle: textSubtle ?? this.textSubtle,
      brandPrimary: brandPrimary ?? this.brandPrimary,
      brandPrimaryHover: brandPrimaryHover ?? this.brandPrimaryHover,
      onBrandPrimary: onBrandPrimary ?? this.onBrandPrimary,
      telemetryBlue: telemetryBlue ?? this.telemetryBlue,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      error: error ?? this.error,
      heroStart: heroStart ?? this.heroStart,
      heroEnd: heroEnd ?? this.heroEnd,
      navSurface: navSurface ?? this.navSurface,
    );
  }

  @override
  SwiftRoutePalette lerp(ThemeExtension<SwiftRoutePalette>? other, double t) {
    if (other is! SwiftRoutePalette) return this;
    return SwiftRoutePalette(
      canvas: Color.lerp(canvas, other.canvas, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      subtleSurface: Color.lerp(subtleSurface, other.subtleSurface, t)!,
      border: Color.lerp(border, other.border, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textSubtle: Color.lerp(textSubtle, other.textSubtle, t)!,
      brandPrimary: Color.lerp(brandPrimary, other.brandPrimary, t)!,
      brandPrimaryHover: Color.lerp(brandPrimaryHover, other.brandPrimaryHover, t)!,
      onBrandPrimary: Color.lerp(onBrandPrimary, other.onBrandPrimary, t)!,
      telemetryBlue: Color.lerp(telemetryBlue, other.telemetryBlue, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      error: Color.lerp(error, other.error, t)!,
      heroStart: Color.lerp(heroStart, other.heroStart, t)!,
      heroEnd: Color.lerp(heroEnd, other.heroEnd, t)!,
      navSurface: Color.lerp(navSurface, other.navSurface, t)!,
    );
  }
}

extension SwiftRouteThemeContext on BuildContext {
  SwiftRoutePalette get palette =>
      Theme.of(this).extension<SwiftRoutePalette>() ??
      (Theme.of(this).brightness == Brightness.dark
          ? SwiftRoutePalette.dark
          : SwiftRoutePalette.light);
}

class AppTheme {
  // Brand & Surface Palette — "Signal & Midnight" (1:1 with SwiftRoute logo DNA)
  static const Color accentOrange = Color(0xFFF15A29);
  static const Color accentOrangeLight = Color(0xFFFF6B3D);
  static const Color electricBlue = Color(0xFF2563EB);
  static const Color skyAccent = Color(0xFF38BDF8);
  static const Color obsidianslate = Color(0xFF0E1525);
  static const Color slateSurface = Color(0xFF172542);
  static const Color canvasBg = Color(0xFFF6F8FC);
  static const Color softSurface = Color(0xFFEEF2F9);
  static const Color cardWhite = Color(0xFFFFFFFF);
  static const Color borderSubtle = Color(0xFFE3E8F2);
  static const Color warmAmber = Color(0xFFF59E0B);

  // Text Contrast Tokens
  static const Color textDark = Color(0xFF0E1525);
  static const Color textMuted = Color(0xFF475569);
  static const Color textOnDarkMuted = Color(0xFFCBD5E1);

  // Semantic Aliases
  static const Color deepCharcoal = obsidianslate;
  static const Color deliveryOrange = accentOrange;
  static const Color successGreen = Color(0xFF059669);
  static const Color emeraldLight = Color(0xFF10B981);
  static const Color errorRed = Color(0xFFDC2626);

  // High-Contrast Status Pill Tokens
  static const Color statusSearchingBg = Color(0xFFFFF4ED);
  static const Color statusSearchingText = Color(0xFFC2410C);
  static const Color statusTransitBg = Color(0xFFEFF6FF);
  static const Color statusTransitText = Color(0xFF1D4ED8);
  static const Color statusDeliveredBg = Color(0xFFECFDF5);
  static const Color statusDeliveredText = Color(0xFF047857);
  static const Color statusErrorBg = Color(0xFFFEF2F2);
  static const Color statusErrorText = Color(0xFFB91C1C);

  // High-Contrast Dark Mode Surface Tokens
  static const Color darkCanvasBg = Color(0xFF0A0F1D);
  static const Color darkCardSurface = Color(0xFF111A2E);
  static const Color darkSoftSurface = Color(0xFF19243D);
  static const Color darkBorderSubtle = Color(0xFF243352);
  static const Color darkTextPrimary = Color(0xFFF8FAFC);
  static const Color darkTextMuted = Color(0xFF94A3B8);
  static const Color highContrastAmber = Color(0xFFFF8A5B);

  // Spacing Scale
  static const double spaceXs = 4;
  static const double spaceSm = 8;
  static const double spaceMd = 16;
  static const double spaceLg = 24;

  // Corner Radii
  static const double radiusSm = 10;
  static const double radiusMd = 14;
  static const double radiusLg = 18;
  static const double radiusXl = 24;

  // Responsive Layout Constraints
  static const double desktopBreakpoint = 600;
  static const double splitAuthBreakpoint = 900;
  static const double maxContentWidth = 720;
  static const double minTouchTarget = 48;

  // Theme-aware color helpers
  static bool isDark(BuildContext context) => Theme.of(context).brightness == Brightness.dark;
  static Color canvasColor(BuildContext context) => context.palette.canvas;
  static Color cardColor(BuildContext context) => context.palette.surface;
  static Color subtleColor(BuildContext context) => context.palette.subtleSurface;
  static Color borderColor(BuildContext context) => context.palette.border;
  static Color titleColor(BuildContext context) => context.palette.textPrimary;
  static Color mutedColor(BuildContext context) => context.palette.textSecondary;

  // Subtle Layered Elevation Shadows (Linear / Stripe restraint)
  static const BoxShadow cardShadow = BoxShadow(
    color: Color(0x0A0E1525),
    blurRadius: 14,
    offset: Offset(0, 4),
  );

  static const BoxShadow elevatedShadow = BoxShadow(
    color: Color(0x160E1525),
    blurRadius: 24,
    offset: Offset(0, 10),
  );

  static const BoxShadow brandGlowShadow = BoxShadow(
    color: Color(0x33F15A29),
    blurRadius: 18,
    offset: Offset(0, 6),
  );

  // Typography Helpers
  static const List<String> _displayFallbacks = ['Plus Jakarta Sans', 'Inter', 'Roboto', 'sans-serif'];
  static const List<String> _bodyFallbacks = ['Inter', 'Plus Jakarta Sans', 'Roboto', 'sans-serif'];

  static const TextStyle headingLg = TextStyle(
    fontFamily: 'Plus Jakarta Sans',
    fontFamilyFallback: _displayFallbacks,
    fontSize: 21,
    fontWeight: FontWeight.w800,
    color: textDark,
    letterSpacing: -0.5,
    height: 1.2,
  );

  static const TextStyle headingMd = TextStyle(
    fontFamily: 'Plus Jakarta Sans',
    fontFamilyFallback: _displayFallbacks,
    fontSize: 16,
    fontWeight: FontWeight.w700,
    color: textDark,
    letterSpacing: -0.25,
    height: 1.25,
  );

  static const TextStyle bodyText = TextStyle(
    fontFamily: 'Inter',
    fontFamilyFallback: _bodyFallbacks,
    fontSize: 14,
    fontWeight: FontWeight.w500,
    color: textDark,
    height: 1.45,
  );

  static const TextStyle caption = TextStyle(
    fontFamily: 'Inter',
    fontFamilyFallback: _bodyFallbacks,
    fontSize: 12,
    fontWeight: FontWeight.w500,
    color: textMuted,
    height: 1.35,
  );

  /// Live currency/KPI text with [FontFeature.tabularFigures] so digits never
  /// jitter horizontally during WebSocket price, balance, or ETA refreshes.
  static TextStyle currencyStyle({
    required double fontSize,
    Color color = obsidianslate,
    FontWeight fontWeight = FontWeight.w800,
  }) {
    return TextStyle(
      fontFamily: 'Plus Jakarta Sans',
      fontFamilyFallback: _displayFallbacks,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: -0.6,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
  }

  static TextStyle otpCodeStyle({
    double fontSize = 20,
    Color color = Colors.white,
  }) {
    return TextStyle(
      fontFamily: 'Plus Jakarta Sans',
      fontFamilyFallback: _displayFallbacks,
      fontSize: fontSize,
      fontWeight: FontWeight.w800,
      color: color,
      letterSpacing: 4.5,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
  }

  static TextTheme _buildTextTheme(Color primary, Color secondary) {
    return TextTheme(
      headlineMedium: TextStyle(
        fontFamily: 'Plus Jakarta Sans',
        fontFamilyFallback: _displayFallbacks,
        fontSize: 24,
        fontWeight: FontWeight.w800,
        color: primary,
        letterSpacing: -0.6,
      ),
      titleLarge: TextStyle(
        fontFamily: 'Plus Jakarta Sans',
        fontFamilyFallback: _displayFallbacks,
        fontSize: 19,
        fontWeight: FontWeight.w800,
        color: primary,
        letterSpacing: -0.4,
      ),
      titleMedium: TextStyle(
        fontFamily: 'Plus Jakarta Sans',
        fontFamilyFallback: _displayFallbacks,
        fontSize: 16,
        fontWeight: FontWeight.w700,
        color: primary,
        letterSpacing: -0.2,
      ),
      bodyLarge: TextStyle(
        fontFamily: 'Inter',
        fontFamilyFallback: _bodyFallbacks,
        fontSize: 15,
        fontWeight: FontWeight.w500,
        color: primary,
      ),
      bodyMedium: TextStyle(
        fontFamily: 'Inter',
        fontFamilyFallback: _bodyFallbacks,
        fontSize: 14,
        fontWeight: FontWeight.w400,
        color: primary,
      ),
      bodySmall: TextStyle(
        fontFamily: 'Inter',
        fontFamilyFallback: _bodyFallbacks,
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: secondary,
      ),
      labelLarge: TextStyle(
        fontFamily: 'Inter',
        fontFamilyFallback: _bodyFallbacks,
        fontSize: 14,
        fontWeight: FontWeight.w700,
        color: primary,
      ),
    );
  }

  static ThemeData get lightTheme {
    final scheme = ColorScheme.fromSeed(
      seedColor: accentOrange,
      brightness: Brightness.light,
      primary: accentOrange,
      onPrimary: Colors.white,
      secondary: electricBlue,
      onSecondary: Colors.white,
      surface: cardWhite,
      onSurface: textDark,
      error: errorRed,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      fontFamily: 'Inter',
      fontFamilyFallback: _bodyFallbacks,
      scaffoldBackgroundColor: canvasBg,
      colorScheme: scheme,
      textTheme: _buildTextTheme(textDark, textMuted),
      extensions: const [SwiftRoutePalette.light],
      appBarTheme: const AppBarTheme(
        backgroundColor: obsidianslate,
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: 'Plus Jakarta Sans',
          fontFamilyFallback: _displayFallbacks,
          fontSize: 17,
          fontWeight: FontWeight.w800,
          color: Colors.white,
          letterSpacing: -0.3,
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
      dividerColor: borderSubtle,
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: accentOrange,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size(minTouchTarget, 50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusMd),
          ),
          textStyle: const TextStyle(
            fontFamily: 'Plus Jakarta Sans',
            fontFamilyFallback: _displayFallbacks,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: textDark,
          minimumSize: const Size(minTouchTarget, 48),
          side: const BorderSide(color: borderSubtle),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusMd),
          ),
          textStyle: const TextStyle(
            fontFamily: 'Inter',
            fontFamilyFallback: _bodyFallbacks,
            fontSize: 14,
            fontWeight: FontWeight.w700,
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
          borderSide: const BorderSide(color: accentOrange, width: 1.8),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: cardWhite,
        indicatorColor: accentOrange.withValues(alpha: 0.14),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const TextStyle(color: accentOrange, fontWeight: FontWeight.w700, fontSize: 12);
          }
          return const TextStyle(color: textMuted, fontWeight: FontWeight.w500, fontSize: 12);
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: cardWhite,
        indicatorColor: accentOrange.withValues(alpha: 0.14),
        selectedIconTheme: const IconThemeData(color: accentOrange),
        unselectedIconTheme: const IconThemeData(color: textMuted),
        selectedLabelTextStyle: const TextStyle(color: accentOrange, fontWeight: FontWeight.w700, fontSize: 12),
        unselectedLabelTextStyle: const TextStyle(color: textMuted, fontWeight: FontWeight.w500, fontSize: 12),
      ),
    );
  }

  static ThemeData get darkTheme {
    final scheme = ColorScheme.fromSeed(
      seedColor: accentOrangeLight,
      brightness: Brightness.dark,
      primary: accentOrangeLight,
      onPrimary: Colors.white,
      secondary: skyAccent,
      onSecondary: obsidianslate,
      surface: darkCardSurface,
      onSurface: darkTextPrimary,
      error: const Color(0xFFF87171),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: 'Inter',
      fontFamilyFallback: _bodyFallbacks,
      scaffoldBackgroundColor: darkCanvasBg,
      colorScheme: scheme,
      textTheme: _buildTextTheme(darkTextPrimary, darkTextMuted),
      extensions: const [SwiftRoutePalette.dark],
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFF0B1120),
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: 'Plus Jakarta Sans',
          fontFamilyFallback: _displayFallbacks,
          fontSize: 17,
          fontWeight: FontWeight.w800,
          color: Colors.white,
          letterSpacing: -0.3,
        ),
      ),
      cardTheme: CardThemeData(
        color: darkCardSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusLg),
          side: const BorderSide(color: darkBorderSubtle),
        ),
      ),
      dividerColor: darkBorderSubtle,
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: accentOrangeLight,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size(minTouchTarget, 50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusMd),
          ),
          textStyle: const TextStyle(
            fontFamily: 'Plus Jakarta Sans',
            fontFamilyFallback: _displayFallbacks,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: darkTextPrimary,
          minimumSize: const Size(minTouchTarget, 48),
          side: const BorderSide(color: darkBorderSubtle),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusMd),
          ),
          textStyle: const TextStyle(
            fontFamily: 'Inter',
            fontFamilyFallback: _bodyFallbacks,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: darkSoftSurface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          borderSide: const BorderSide(color: darkBorderSubtle),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          borderSide: const BorderSide(color: darkBorderSubtle),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          borderSide: const BorderSide(color: accentOrangeLight, width: 1.8),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: const Color(0xFF0D1426),
        indicatorColor: accentOrangeLight.withValues(alpha: 0.2),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const TextStyle(color: accentOrangeLight, fontWeight: FontWeight.w700, fontSize: 12);
          }
          return const TextStyle(color: darkTextMuted, fontWeight: FontWeight.w500, fontSize: 12);
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: const Color(0xFF0D1426),
        indicatorColor: accentOrangeLight.withValues(alpha: 0.2),
        selectedIconTheme: const IconThemeData(color: accentOrangeLight),
        unselectedIconTheme: const IconThemeData(color: darkTextMuted),
        selectedLabelTextStyle: const TextStyle(color: accentOrangeLight, fontWeight: FontWeight.w700, fontSize: 12),
        unselectedLabelTextStyle: const TextStyle(color: darkTextMuted, fontWeight: FontWeight.w500, fontSize: 12),
      ),
    );
  }
}
