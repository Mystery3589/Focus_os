
import 'package:flutter/material.dart';

class AppTheme {
  static const Color background = Color(0xFF0a0e14);
  // Surface ladder: background < surface < surface2.
  // These are intentionally subtle; we want UI depth without obvious gradients.
  static const Color surface = Color(0xFF0d1521);
  static const Color surface2 = Color(0xFF101c2a);
  static const Color primary = Color(0xFF4cc9ff);
  static const Color secondary = Color(0xFFb38bff);
  static const Color cardBg = Color(0xCC0a0e14); // 80% opacity
  // Increased contrast vs background/surface for clearer card boundaries.
  static const Color borderColor = Color(0xFF4c709a);
  static const Color textPrimary = Color(0xFFe0f2ff);
  static const Color textSecondary = Color(0xFF8bacc1);

  // --- Design tokens ---
  // Keep token set intentionally small; consistency beats options.
  static const double radiusCard = 12.0;
  static const double radiusInput = 10.0;
  static const double radiusPill = 999.0;

  // Spacing scale (8pt rhythm with a 4pt mini-step).
  static const double s4 = 4.0;
  static const double s8 = 8.0;
  static const double s12 = 12.0;
  static const double s16 = 16.0;
  static const double s20 = 20.0;
  static const double s24 = 24.0;
  static const double s32 = 32.0;

  // Motion.
  static const Duration motionFast = Duration(milliseconds: 160);
  static const Duration motionMedium = Duration(milliseconds: 240);
  static const Duration motionSlow = Duration(milliseconds: 320);

  // Common paddings.
  static const EdgeInsets cardPaddingStandard = EdgeInsets.all(16);
  static const EdgeInsets cardPaddingDense = EdgeInsets.all(12);

  // --- Typography (premium ramp) ---
  // Note: we keep this font-agnostic for now. When you bundle a premium font
  // as an asset, set ThemeData.fontFamily and these styles will inherit it.
  static TextStyle _labelStyle({required double size, required FontWeight weight}) {
    return TextStyle(
      fontSize: size,
      fontWeight: weight,
      height: 1.15,
      letterSpacing: 0.2,
      // Default to tabular figures so numerals don’t jitter anywhere.
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );
  }

  /// Ensures numerals don’t jitter (tabular figures) for timers/KPIs.
  static TextStyle tabularFigures(TextStyle base) {
    final current = base.fontFeatures ?? const <FontFeature>[];
    // Avoid duplicate fontFeatures if called multiple times.
    final hasTabular = current.any((f) => f.feature == 'tnum');
    return base.copyWith(
      fontFeatures: hasTabular ? current : <FontFeature>[...current, const FontFeature.tabularFigures()],
    );
  }

  /// Consistent caption style for chart captions/tooltips.
  static TextStyle caption(TextStyle base) {
    return base.copyWith(
      color: textSecondary,
      fontSize: 12,
      height: 1.25,
      fontWeight: FontWeight.w500,
    );
  }

  /// Caption token that doesn't require a base style.
  ///
  /// Prefer this for quick one-offs (axis labels, tooltips) where the
  /// surrounding DefaultTextStyle should still provide fontFamily, etc.
  static TextStyle captionStyle({
    double fontSize = 12,
    Color? color,
    FontWeight fontWeight = FontWeight.w500,
    double height = 1.25,
  }) {
    return TextStyle(
      color: color ?? textSecondary,
      fontSize: fontSize,
      height: height,
      fontWeight: fontWeight,
    );
  }

  /// A reusable “big number” helper (KPIs/timers). Always tabular.
  static TextStyle numericEmphasis(TextStyle base, {double? fontSize, FontWeight? weight}) {
    final b = base.copyWith(
      fontSize: fontSize ?? base.fontSize,
      fontWeight: weight ?? (base.fontWeight ?? FontWeight.w800),
      height: 1.0,
      letterSpacing: 0.2,
    );
    return tabularFigures(b);
  }

  static TextTheme buildTextTheme(TextTheme base) {
    // Map a simple, consistent ramp onto Material roles.
    // Keep weights restrained: Regular/Semibold, with Bold reserved for hero.
    return base.copyWith(
      displayLarge: const TextStyle(
        fontSize: 44,
        fontWeight: FontWeight.w800,
        height: 1.0,
        fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
      ),
      displayMedium: const TextStyle(
        fontSize: 36,
        fontWeight: FontWeight.w800,
        height: 1.05,
        fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
      ),
      headlineLarge: const TextStyle(
        fontSize: 28,
        fontWeight: FontWeight.w800,
        height: 1.15,
        fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
      ),
      headlineMedium: const TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w800,
        height: 1.2,
        fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
      ),
      titleLarge: const TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w800,
        height: 1.25,
        fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
      ),
      titleMedium: const TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w700,
        height: 1.25,
        fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
      ),
      bodyLarge: const TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w500,
        height: 1.35,
        fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
      ),
      bodyMedium: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        height: 1.35,
        fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
      ),
      bodySmall: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        height: 1.35,
        fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
      ),
      labelLarge: _labelStyle(size: 12, weight: FontWeight.w700),
      labelMedium: _labelStyle(size: 11, weight: FontWeight.w700),
      labelSmall: _labelStyle(size: 10, weight: FontWeight.w700),
    ).apply(
      bodyColor: textPrimary,
      displayColor: textPrimary,
    );
  }

  static ThemeData get darkTheme {
    final baseTextTheme = ThemeData.dark().textTheme;
    final textTheme = buildTextTheme(baseTextTheme);

    // Desktop/web polish: a consistent overlay for hover/focus/press across
    // Material buttons that don't use our custom Cyber* widgets.
    WidgetStateProperty<Color?> overlayFor(Color base) {
      return WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) return null;
        if (states.contains(WidgetState.pressed)) return base.withValues(alpha: 0.14);
        if (states.contains(WidgetState.focused)) return base.withValues(alpha: 0.10);
        if (states.contains(WidgetState.hovered)) return base.withValues(alpha: 0.06);
        return null;
      });
    }

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: 'Inter',
      scaffoldBackgroundColor: background,
      hoverColor: primary.withValues(alpha: 0.06),
      focusColor: primary.withValues(alpha: 0.10),
      tooltipTheme: TooltipThemeData(
        textStyle: captionStyle(color: textPrimary, fontWeight: FontWeight.w600, height: 1.25),
        decoration: BoxDecoration(
          color: surface2,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: borderColor),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      ),
      colorScheme: const ColorScheme.dark(
        primary: primary,
        secondary: secondary,
        surface: surface,
        onSurface: textPrimary,
        outline: borderColor,
      ),
      // Avoid runtime Google Fonts fetching on Android (offline-safe).
      // If you want a custom font later, prefer bundling it as an asset in pubspec.
      textTheme: textTheme,
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          overlayColor: overlayFor(primary),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          overlayColor: overlayFor(primary),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ButtonStyle(
          overlayColor: overlayFor(primary),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          overlayColor: overlayFor(primary),
        ),
      ),
      cardTheme: CardThemeData(
        color: cardBg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusCard),
          side: const BorderSide(color: borderColor),
        ),
      ),
    );
  }
}

/// Theme extension used to propagate app-level UI density into deeply nested
/// widgets that don't have direct access to Riverpod state.
@immutable
class AppUiDensity extends ThemeExtension<AppUiDensity> {
  final bool compact;

  const AppUiDensity({required this.compact});

  @override
  AppUiDensity copyWith({bool? compact}) {
    return AppUiDensity(compact: compact ?? this.compact);
  }

  @override
  AppUiDensity lerp(ThemeExtension<AppUiDensity>? other, double t) {
    if (other is! AppUiDensity) return this;
    // Bool doesn't lerp; switch at halfway.
    return t < 0.5 ? this : other;
  }
}
