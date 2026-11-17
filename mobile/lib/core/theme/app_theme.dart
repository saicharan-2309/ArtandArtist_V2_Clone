import 'package:flutter/material.dart';

import 'tokens.dart';

abstract final class AppTheme {
  static TextTheme _flat(TextTheme t) => TextTheme(
    displayLarge: t.displayLarge?.copyWith(letterSpacing: 0, wordSpacing: 0.6),
    displayMedium: t.displayMedium?.copyWith(
      letterSpacing: 0,
      wordSpacing: 0.6,
    ),
    displaySmall: t.displaySmall?.copyWith(letterSpacing: 0, wordSpacing: 0.6),
    headlineLarge: t.headlineLarge?.copyWith(
      letterSpacing: 0,
      wordSpacing: 0.6,
    ),
    headlineMedium: t.headlineMedium?.copyWith(
      letterSpacing: 0,
      wordSpacing: 0.6,
    ),
    headlineSmall: t.headlineSmall?.copyWith(
      letterSpacing: 0,
      wordSpacing: 0.6,
    ),
    titleLarge: t.titleLarge?.copyWith(letterSpacing: 0, wordSpacing: 0.6),
    titleMedium: t.titleMedium?.copyWith(letterSpacing: 0, wordSpacing: 0.6),
    titleSmall: t.titleSmall?.copyWith(letterSpacing: 0, wordSpacing: 0.6),
    bodyLarge: t.bodyLarge?.copyWith(letterSpacing: 0, wordSpacing: 0.6),
    bodyMedium: t.bodyMedium?.copyWith(letterSpacing: 0, wordSpacing: 0.6),
    bodySmall: t.bodySmall?.copyWith(letterSpacing: 0, wordSpacing: 0.6),
    labelLarge: t.labelLarge?.copyWith(letterSpacing: 0, wordSpacing: 0.6),
    labelMedium: t.labelMedium?.copyWith(letterSpacing: 0, wordSpacing: 0.6),
    labelSmall: t.labelSmall?.copyWith(letterSpacing: 0, wordSpacing: 0.6),
  );

  static ThemeData _from(Palette p, Brightness b) => ThemeData(
    useMaterial3: true,
    brightness: b,
    fontFamily: AppText.family,
    fontFamilyFallback: AppText.fallback,
    scaffoldBackgroundColor: p.bg,
    canvasColor: p.bg,
    colorScheme: ColorScheme.fromSeed(
      seedColor: p.accent,
      brightness: b,
      surface: p.surface,
    ).copyWith(primary: p.action, onPrimary: Colors.white, onSurface: p.text),
    // Material's type scale adds letter spacing (0.1–0.5) to every style;
    // the prototype sets text with none, so clear it everywhere. Its body
    // has `word-spacing: .04em` (0.6 at 15px), which every Text inherits.
    textTheme: _flat(
      Typography.material2021().black
          .copyWith(bodyMedium: TextStyle(fontSize: 15, color: p.text))
          .apply(
            fontFamily: AppText.family,
            fontFamilyFallback: AppText.fallback,
            bodyColor: p.text,
            displayColor: p.text,
          ),
    ),
    iconTheme: IconThemeData(color: p.text),
    dividerColor: p.line,
    snackBarTheme: SnackBarThemeData(
      // `.toast`: ink pill-ish card, 20px corners, underlined action.
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20),
      actionTextColor: b == Brightness.dark ? p.text : Colors.white,
      backgroundColor: b == Brightness.dark ? p.fillStrong : p.text,
      contentTextStyle: TextStyle(
        fontFamily: AppText.family,
        fontSize: 15,
        color: b == Brightness.dark ? p.text : Colors.white,
      ),
    ),
    datePickerTheme: DatePickerThemeData(backgroundColor: p.surface),
    timePickerTheme: TimePickerThemeData(backgroundColor: p.surface),
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
  );

  static final light = _from(AppColors.light, Brightness.light);
  static final dark = _from(AppColors.darkPalette, Brightness.dark);
  static final webLight = _from(AppColors.webLight, Brightness.light);
  static final webDark = _from(AppColors.webDark, Brightness.dark);
}
