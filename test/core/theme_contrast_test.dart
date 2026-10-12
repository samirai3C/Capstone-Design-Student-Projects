import 'dart:math' as math;

import 'package:borrowsafe/app/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// WCAG 2.x contrast ratio between two opaque colours.
double contrast(Color a, Color b) {
  double lum(Color c) {
    double ch(double v) => v <= 0.04045
        ? v / 12.92
        : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
  }

  final l1 = lum(a), l2 = lum(b);
  return (math.max(l1, l2) + 0.05) / (math.min(l1, l2) + 0.05);
}

void main() {
  // Text/background pairs the app uses; all must meet WCAG AA (4.5:1).
  final pairs = <String, (Color, Color)>{
    'navy label on pastel-orange button': (
      AppColors.onPrimary,
      AppColors.primary,
    ),
    'navy text on cream': (AppColors.text, AppColors.background),
    'orange ink on white': (AppColors.primaryInk, AppColors.surface),
    'orange ink on cream': (AppColors.primaryInk, AppColors.background),
    'orange ink on pale orange': (AppColors.primaryInk, AppColors.primaryTint),
    'white on orange-ink badge': (Colors.white, AppColors.primaryInk),
    'slate on white': (AppColors.textSecondary, AppColors.surface),
    'slate on cream': (AppColors.textSecondary, AppColors.background),
    'slate on pale orange': (AppColors.textSecondary, AppColors.primaryTint),
    'slate on warm grey': (AppColors.textSecondary, AppColors.surfaceGrey),
    'green on green tint': (AppColors.success, AppColors.successTint),
    'green on white': (AppColors.success, AppColors.surface),
    'error on white': (AppColors.danger, AppColors.surface),
    'white on error': (Colors.white, AppColors.danger),
    'white on navy': (Colors.white, AppColors.navy),
    'pastel orange on navy': (AppColors.primary, AppColors.navy),
  };

  for (final MapEntry(key: name, value: (fg, bg)) in pairs.entries) {
    test('WCAG AA: $name', () {
      expect(contrast(fg, bg), greaterThanOrEqualTo(4.5));
    });
  }

  test('pastel orange is never readable as text on white (fill only)', () {
    expect(contrast(AppColors.primary, AppColors.surface), lessThan(3));
  });

  test('theme uses Manrope and navy labels on filled buttons', () {
    final theme = AppTheme.light();
    expect(AppTheme.fontFamily, 'Manrope');
    final style = theme.filledButtonTheme.style!;
    expect(style.foregroundColor!.resolve({}), AppColors.onPrimary);
    expect(style.backgroundColor!.resolve({}), AppColors.primary);
  });
}
