import 'package:flutter/material.dart';

import 'tokens.dart';

abstract final class AppTheme {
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
    textTheme: TextTheme(bodyMedium: TextStyle(fontSize: 15, color: p.text)),
    iconTheme: IconThemeData(color: p.text),
    dividerColor: p.line,
    snackBarTheme: SnackBarThemeData(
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
}
