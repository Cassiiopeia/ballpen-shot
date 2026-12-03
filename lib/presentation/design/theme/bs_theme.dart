import 'package:flutter/material.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_typography.dart';

/// 앱 테마: 다크 고정, BsColors 기반 Material 3
ThemeData buildBsTheme() {
  const ColorScheme colorScheme = ColorScheme.dark(
    primary: BsColors.accent,
    onPrimary: BsColors.onAccent,
    secondary: BsColors.accent,
    onSecondary: BsColors.onAccent,
    surface: BsColors.surface,
    onSurface: BsColors.textPrimary,
    onSurfaceVariant: BsColors.textSecondary,
    surfaceContainerHighest: BsColors.surfaceRaised,
    error: BsColors.danger,
    outline: BsColors.separatorLine,
    scrim: BsColors.scrim,
  );
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: BsColors.background,
    canvasColor: BsColors.background,
    splashFactory: NoSplash.splashFactory,
    highlightColor: BsColors.transparent,
    iconTheme: const IconThemeData(
      color: BsColors.textPrimary,
      size: BsSizes.icon,
    ),
    textTheme: const TextTheme(
      headlineMedium: BsTypography.title,
      titleLarge: BsTypography.headline,
      bodyMedium: BsTypography.body,
      labelLarge: BsTypography.label,
      bodySmall: BsTypography.caption,
    ),
  );
}
