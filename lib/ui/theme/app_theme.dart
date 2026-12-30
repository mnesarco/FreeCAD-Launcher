// SPDX-FileCopyrightText: 2026 Frank Martínez <mnesarco at gmail>
// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter/material.dart';

import 'package:freecad_launcher/ui/theme/app_colors.dart';

ThemeData buildAppTheme(Brightness brightness) {
  final scheme = _scheme(brightness);
  final status = brightness == Brightness.dark ? AppStatusColors.dark : AppStatusColors.light;
  final isDark = brightness == Brightness.dark;

  const radius = BorderRadius.all(Radius.circular(6));
  const border = OutlineInputBorder(borderRadius: radius);
  final buttonShape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(6));
  final cardShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(8),
    side: BorderSide(color: scheme.outlineVariant),
  );
  final dialogShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(12),
    side: BorderSide(color: scheme.outlineVariant),
  );

  final theme = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    extensions: [status],
    inputDecorationTheme: InputDecorationThemeData(
      isDense: true,
      filled: true,
      fillColor: scheme.surfaceContainerLow,
      border: border,
      enabledBorder: border.copyWith(borderSide: BorderSide(color: scheme.outline)),
      focusedBorder: border.copyWith(borderSide: BorderSide(color: scheme.primary, width: 1.6)),
      errorBorder: border.copyWith(borderSide: BorderSide(color: scheme.error)),
      focusedErrorBorder: border.copyWith(borderSide: BorderSide(color: scheme.error, width: 1.6)),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: scheme.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      shape: cardShape,
    ),
    listTileTheme: ListTileThemeData(
      iconColor: scheme.onSurfaceVariant,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ),
    dialogTheme: DialogThemeData(backgroundColor: scheme.surfaceContainerHigh, shape: dialogShape),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: isDark ? scheme.surfaceContainerHigh : scheme.inverseSurface,
      contentTextStyle: TextStyle(color: isDark ? scheme.onSurface : scheme.onInverseSurface),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: scheme.onSurface,
      unselectedLabelColor: scheme.onSurfaceVariant,
      indicatorColor: scheme.primary,
      dividerColor: scheme.outlineVariant,
      indicatorSize: TabBarIndicatorSize.label,
      labelStyle: const TextStyle(fontWeight: FontWeight.w600),
    ),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant, space: 1, thickness: 1),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(shape: buttonShape)),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: buttonShape,
        foregroundColor: scheme.onSurface,
        backgroundColor: scheme.surfaceContainerLow,
        side: BorderSide(color: scheme.outlineVariant),
      ),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(shape: buttonShape)),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(shape: WidgetStatePropertyAll(buttonShape)),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: scheme.primary,
      linearTrackColor: scheme.surfaceContainerHighest,
      circularTrackColor: scheme.surfaceContainerHighest,
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: scheme.inverseSurface,
        borderRadius: BorderRadius.circular(6),
      ),
      textStyle: TextStyle(color: scheme.onInverseSurface, fontSize: 12),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thickness: const WidgetStatePropertyAll(8),
      radius: const Radius.circular(4),
      thumbColor: WidgetStatePropertyAll(scheme.outline.withValues(alpha: isDark ? 0.7 : 0.5)),
    ),
  );

  final base = theme.textTheme;
  final body = base.bodyMedium?.copyWith(letterSpacing: 0.1);
  final small = base.bodySmall?.copyWith(
    fontSize: 12.5,
    letterSpacing: 0.1,
    color: scheme.onSurfaceVariant,
  );
  return theme.copyWith(
    listTileTheme: theme.listTileTheme.copyWith(
      titleTextStyle: body?.copyWith(fontWeight: FontWeight.w500),
      subtitleTextStyle: small,
    ),
    textTheme: base.copyWith(
      headlineSmall: base.headlineSmall?.copyWith(fontWeight: FontWeight.w600),
      titleLarge: base.titleLarge?.copyWith(fontSize: 20, fontWeight: FontWeight.w600),
      titleMedium: base.titleMedium?.copyWith(fontSize: 15, fontWeight: FontWeight.w600),
      titleSmall: base.titleSmall?.copyWith(fontWeight: FontWeight.w600),
      bodyLarge: base.bodyLarge?.copyWith(fontSize: 14, letterSpacing: 0.1),
      bodyMedium: body,
      bodySmall: small,
      labelLarge: base.labelLarge?.copyWith(fontWeight: FontWeight.w600),
    ),
  );
}

/// Brand seed for the tones nobody picked by hand, neutral hand-picked surfaces on top.
ColorScheme _scheme(Brightness brightness) {
  final seeded = ColorScheme.fromSeed(
    seedColor: AppBrandColors.tuftsBlue,
    brightness: brightness,
    dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
  );
  return brightness == Brightness.light
      ? seeded.copyWith(
          primary: const Color(0xFF1F6FBF),
          onPrimary: const Color(0xFFFFFFFF),
          primaryContainer: const Color(0xFFE0EBF8),
          onPrimaryContainer: const Color(0xFF175A9E),
          secondaryContainer: const Color(0xFFE0EBF8),
          onSecondaryContainer: const Color(0xFF175A9E),
          error: const Color(0xFFB3261E),
          onError: const Color(0xFFFFFFFF),
          errorContainer: const Color(0xFFFBE3E1),
          onErrorContainer: const Color(0xFF8C1D18),
          surface: const Color(0xFFF6F8FA),
          onSurface: const Color(0xFF1B2128),
          onSurfaceVariant: const Color(0xFF54606C),
          surfaceContainerLowest: const Color(0xFFFFFFFF),
          surfaceContainerLow: const Color(0xFFFFFFFF),
          surfaceContainer: const Color(0xFFEBEFF4),
          surfaceContainerHigh: const Color(0xFFFFFFFF),
          surfaceContainerHighest: const Color(0xFFE6EBF1),
          outline: const Color(0xFF8792A0),
          outlineVariant: const Color(0xFFDBE1E8),
        )
      : seeded.copyWith(
          primary: const Color(0xFF5BA3EA),
          onPrimary: const Color(0xFF0B1520),
          primaryContainer: const Color(0xFF20344A),
          onPrimaryContainer: const Color(0xFF8CC6FF),
          secondaryContainer: const Color(0xFF20344A),
          onSecondaryContainer: const Color(0xFF8CC6FF),
          error: const Color(0xFFFF8A8E),
          onError: const Color(0xFF2B0A0C),
          errorContainer: const Color(0xFF4A1F22),
          onErrorContainer: const Color(0xFFFFB9BB),
          surface: const Color(0xFF14181D),
          onSurface: const Color(0xFFE6EAEE),
          onSurfaceVariant: const Color(0xFF9DA9B5),
          surfaceContainerLowest: const Color(0xFF101318),
          surfaceContainerLow: const Color(0xFF1A1F26),
          surfaceContainer: const Color(0xFF101318),
          surfaceContainerHigh: const Color(0xFF1A1F26),
          surfaceContainerHighest: const Color(0xFF29313A),
          outline: const Color(0xFF6C7884),
          outlineVariant: const Color(0xFF2C343D),
        );
}
