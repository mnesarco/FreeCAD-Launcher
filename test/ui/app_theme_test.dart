// SPDX-FileCopyrightText: 2026 Frank Martínez <mnesarco at gmail>
// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:freecad_launcher/ui/theme/app_colors.dart';
import 'package:freecad_launcher/ui/theme/app_theme.dart';

void main() {
  test('inputs use compact outline borders with 6 px corners', () {
    final theme = buildAppTheme(Brightness.dark);
    final input = theme.inputDecorationTheme;

    expect(input.isDense, isTrue);
    expect(input.contentPadding, isNull);

    final border = input.border;
    expect(border, isA<OutlineInputBorder>());
    expect(
      (border! as OutlineInputBorder).borderRadius,
      const BorderRadius.all(Radius.circular(6)),
    );
    expect(input.enabledBorder, isA<OutlineInputBorder>());
    expect(input.focusedBorder, isA<OutlineInputBorder>());
    expect(input.errorBorder, isA<OutlineInputBorder>());
  });

  test('text and accent colors keep the WCAG AA contrast on every surface', () {
    double contrast(Color a, Color b) {
      final (x, y) = (a.computeLuminance(), b.computeLuminance());
      return x > y ? (x + 0.05) / (y + 0.05) : (y + 0.05) / (x + 0.05);
    }

    for (final brightness in Brightness.values) {
      final theme = buildAppTheme(brightness);
      final scheme = theme.colorScheme;
      expect(theme.brightness, brightness);
      final pairs = {
        'onPrimary': (scheme.onPrimary, scheme.primary),
        'onPrimaryContainer': (scheme.onPrimaryContainer, scheme.primaryContainer),
        'onSecondaryContainer': (scheme.onSecondaryContainer, scheme.secondaryContainer),
        'onErrorContainer': (scheme.onErrorContainer, scheme.errorContainer),
        'neutral badge': (scheme.onSurfaceVariant, scheme.surfaceContainerHighest),
        'selected row': (scheme.onSurfaceVariant, scheme.primaryContainer),
        for (final surface in {
          scheme.surface,
          scheme.surfaceContainerLow,
          scheme.surfaceContainer,
        }) ...{
          'onSurface on $surface': (scheme.onSurface, surface),
          'onSurfaceVariant on $surface': (scheme.onSurfaceVariant, surface),
          if (surface != scheme.surfaceContainer) 'primary on $surface': (scheme.primary, surface),
          if (surface != scheme.surfaceContainer) 'error on $surface': (scheme.error, surface),
        },
      };
      for (final MapEntry(:key, value: (foreground, background)) in pairs.entries) {
        expect(
          contrast(foreground, background),
          greaterThanOrEqualTo(4.5),
          reason: '$key, $brightness',
        );
      }
    }
  });

  test('provides semantic status colors per brightness', () {
    expect(buildAppTheme(Brightness.light).extension<AppStatusColors>(), AppStatusColors.light);
    expect(buildAppTheme(Brightness.dark).extension<AppStatusColors>(), AppStatusColors.dark);
  });

  test('desktop surfaces are toned with hairline cards', () {
    final theme = buildAppTheme(Brightness.dark);

    expect(theme.cardTheme.elevation, 0);
    expect(theme.cardTheme.color, theme.colorScheme.surfaceContainerLow);
    expect(
      (theme.cardTheme.shape! as RoundedRectangleBorder).borderRadius,
      BorderRadius.circular(8),
    );
    expect(theme.filledButtonTheme.style?.shape?.resolve({}), isA<RoundedRectangleBorder>());
  });
}
