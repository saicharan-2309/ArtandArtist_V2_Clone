import 'package:flutter/widgets.dart';

/// Design tokens, taken from the web prototype's computed CSS (light theme,
/// "minimal" look). Keep names aligned with the CSS custom properties so the
/// two stay easy to compare.
abstract final class AppColors {
  static const bg = Color(0xFFF3F3F5); // --bg
  static const surface = Color(0xFFF3F3F5); // --surface
  static const surface2 = Color(0xFFE6E6EA); // --surface-2
  static const fill = Color(0xFFEAEAEE); // --fill
  static const fillStrong = Color(0xFFDEDDE0); // --fill-strong
  static const line = Color(0xFFE0E0E4); // --line
  static const hairline = Color(0x1706141B); // --hairline, rgba(6,20,27,.09)
  static const sand = Color(0xFFE4E4E9); // --sand
  static const tint = Color(0xFFEBEBEF); // --tint
  static const btnEdge = Color(0x2906141B); // --btn-edge, rgba(6,20,27,.16)
  static const actionTintStrong = Color(0x2E253745); // --action-tint-strong
  static const star = Color(0xFFE3A33B); // .stars-fill
  static const photo = Color(0xFFE6E6EA); // .photo placeholder

  static const text = Color(0xFF06141B); // --text
  static const text2 = Color(0xFF5F5F64); // --text-2
  static const text3 = Color(0xFF68686D); // --text-3
  static const navInk2 = Color(0x9E1B1A18); // inactive tab, rgba(27,26,24,.62)

  static const action = Color(0xFF06141B); // --action
  static const accent = Color(0xFF253745); // --accent
  static const actionTint = Color(0x1A253745); // --action-tint
  static const verified = Color(0xFF1F5AF6); // --verified
  static const available = Color(0xFF1E9E5A); // --available
  static const danger = Color(0xFFB83127); // --danger

  static const ink = Color(0xFF06141B); // rgb(6,20,27), shadow base
  static const cardDark = Color(0xFF0B0B0D); // .wk-card background
}

abstract final class AppSpace {
  static const gutter = 20.0; // --gutter
  static const section = 26.0; // .dh-sec padding-top
}

abstract final class AppRadii {
  static const s = 10.0; // --r-s
  static const m = 14.0; // --r-m
  static const l = 20.0; // --r-l
  static const xl = 28.0; // --r-xl
  static const pill = 999.0; // --r-pill
}

abstract final class AppShadows {
  /// `.phone :is(.dh-irow, .dh-near, …)` card lift. The 1px inset hairline is
  /// drawn as a border by [AppDecor.card].
  static const card = [
    BoxShadow(color: Color(0x0A06141B), offset: Offset(0, 1), blurRadius: 2),
    BoxShadow(
      color: Color(0x1A06141B),
      offset: Offset(0, 8),
      blurRadius: 18,
      spreadRadius: -10,
    ),
  ];

  /// --glass-shadow (floating tab bar).
  static const glass = [
    BoxShadow(color: Color(0x2106141B), offset: Offset(0, 10), blurRadius: 30),
    BoxShadow(color: Color(0x1406141B), offset: Offset(0, 1), blurRadius: 3),
  ];

  /// --shadow-3 (sheets, create menu).
  static const raised = [
    BoxShadow(color: Color(0x2406141B), offset: Offset(0, 10), blurRadius: 30),
    BoxShadow(color: Color(0x1406141B), offset: Offset(0, 1), blurRadius: 3),
  ];
}

abstract final class AppDecor {
  /// Surface card with hairline edge and soft lift (most list cards).
  static BoxDecoration card({
    double radius = 16,
    Color color = AppColors.surface,
  }) => BoxDecoration(
    color: color,
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: AppColors.hairline),
    boxShadow: AppShadows.card,
  );
}

/// Type scale. Plus Jakarta Sans throughout, as in the prototype.
abstract final class AppText {
  static const family = 'PlusJakartaSans';
  static const serif = 'InstrumentSerif';

  static const sectionTitle = TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.w600,
    height: 1.2,
  );
  static const sectionAction = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w600,
  );
  static const body = TextStyle(fontSize: 15, height: 1.4);
  static const meta = TextStyle(
    fontSize: 13,
    height: 1.4,
    color: AppColors.text2,
  );
  static const small = TextStyle(
    fontSize: 12,
    height: 1.4,
    color: AppColors.text2,
  );
}
