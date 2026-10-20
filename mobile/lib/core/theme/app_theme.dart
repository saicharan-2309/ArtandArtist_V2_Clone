import 'package:flutter/material.dart';

import 'tokens.dart';

abstract final class AppTheme {
  static final light = ThemeData(
    useMaterial3: true,
    fontFamily: AppText.family,
    scaffoldBackgroundColor: AppColors.bg,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.accent,
      surface: AppColors.surface,
    ).copyWith(primary: AppColors.action, onSurface: AppColors.text),
    textTheme: const TextTheme(
      bodyMedium: TextStyle(fontSize: 15, color: AppColors.text),
    ),
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
  );

  // Dark mode exists in the prototype (Settings → Appearance); it is wired up
  // with the settings screens.
  static final dark = light;
}
