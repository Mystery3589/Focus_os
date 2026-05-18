import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:focus_flutter/config/theme.dart';

// WCAG 2.x contrast ratio helpers.
//
// We keep this in tests (rather than production code) to prevent drift in
// design tokens that would silently reduce readability.

double _srgbToLinear(double c) {
  // c is in [0, 1]
  if (c <= 0.03928) return c / 12.92;
  return math.pow((c + 0.055) / 1.055, 2.4).toDouble();
}

Color _compositeOver(Color fg, Color bg) {
  // Alpha-composite fg over bg (both sRGB).
  final a = fg.a;
  int ch(double f, double b) => ((f * a + b * (1 - a)) * 255.0).round().clamp(0, 255);
  return Color.fromARGB(
    0xFF,
    ch(fg.r, bg.r),
    ch(fg.g, bg.g),
    ch(fg.b, bg.b),
  );
}

double _relativeLuminance(Color c) {
  final r = _srgbToLinear(c.r);
  final g = _srgbToLinear(c.g);
  final b = _srgbToLinear(c.b);
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

double _contrastRatio(Color fg, Color bg) {
  final l1 = _relativeLuminance(fg);
  final l2 = _relativeLuminance(bg);
  final high = l1 > l2 ? l1 : l2;
  final low = l1 > l2 ? l2 : l1;
  return (high + 0.05) / (low + 0.05);
}

void main() {
  test('Theme contrast: primary text is high-contrast on all main surfaces', () {
    // WCAG AAA for normal text is 7:1; primary body text should comfortably exceed that.
    for (final surface in <Color>[AppTheme.background, AppTheme.surface, AppTheme.surface2]) {
      final ratio = _contrastRatio(AppTheme.textPrimary, surface);
      expect(
        ratio,
        greaterThanOrEqualTo(7.0),
        reason: 'textPrimary vs $surface ratio=${ratio.toStringAsFixed(2)}',
      );
    }
  });

  test('Theme contrast: secondary text meets WCAG AA on main surfaces', () {
    // Secondary text is used at 10-12px in charts/tooltips/captions.
    // Enforce WCAG AA (4.5:1) so captions remain readable.
    for (final surface in <Color>[AppTheme.background, AppTheme.surface, AppTheme.surface2]) {
      final ratio = _contrastRatio(AppTheme.textSecondary, surface);
      expect(
        ratio,
        greaterThanOrEqualTo(4.5),
        reason: 'textSecondary vs $surface ratio=${ratio.toStringAsFixed(2)}',
      );
    }
  });

  test('Theme contrast: accent colors are readable as text on background', () {
    // These are used for headings, chips, icons, and sometimes plain text.
    expect(_contrastRatio(AppTheme.primary, AppTheme.background), greaterThanOrEqualTo(4.5));
    expect(_contrastRatio(AppTheme.secondary, AppTheme.background), greaterThanOrEqualTo(4.5));
  });

  test('Theme contrast: borders have non-text contrast against background/surface', () {
    // WCAG non-text contrast (UI components) recommends 3:1.
    // We use borders for card separation and focusable affordances.
    for (final surface in <Color>[AppTheme.background, AppTheme.surface]) {
      final ratio = _contrastRatio(AppTheme.borderColor, surface);
      expect(
        ratio,
        greaterThanOrEqualTo(3.0),
        reason: 'borderColor vs $surface ratio=${ratio.toStringAsFixed(2)}',
      );
    }
  });

  test('Theme contrast: black text on filled primary chip is readable', () {
    // Some chips/buttons use black text when filled with primary.
    expect(_contrastRatio(Colors.black, AppTheme.primary), greaterThanOrEqualTo(4.5));
  });

  test('Theme contrast: textPrimary over cardBg-on-background is readable', () {
    // cardBg is semi-transparent; composite over background to get effective surface.
    final cardSurface = _compositeOver(AppTheme.cardBg, AppTheme.background);
    final ratio = _contrastRatio(AppTheme.textPrimary, cardSurface);
    expect(ratio, greaterThanOrEqualTo(7.0), reason: 'textPrimary vs cardSurface ratio=${ratio.toStringAsFixed(2)}');
  });
}
