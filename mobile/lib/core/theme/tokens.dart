import 'package:flutter/widgets.dart';

/// Design tokens, taken from the web prototype's computed CSS (light theme,
/// "minimal" look). Keep names aligned with the CSS custom properties so the
/// two stay easy to compare.
/// One set of colour values (`.phone[data-look=minimal]` light or dark).
class Palette {
  const Palette({
    required this.bg,
    required this.surface,
    required this.surface2,
    required this.fill,
    required this.fillStrong,
    required this.line,
    required this.hairline,
    required this.sand,
    required this.tint,
    required this.btnEdge,
    required this.actionTintStrong,
    required this.photo,
    required this.text,
    required this.text2,
    required this.text3,
    required this.navInk2,
    required this.action,
    required this.accent,
    required this.actionTint,
    required this.verified,
    required this.available,
    required this.danger,
    required this.onText,
    required this.glass,
  });

  final Color bg, surface, surface2, fill, fillStrong, line, hairline, sand;
  final Color tint, btnEdge, actionTintStrong, photo;
  final Color text, text2, text3, navInk2;
  final Color action, accent, actionTint, verified, available, danger;

  /// Foreground on a [text]-coloured fill (selected chips, monograms).
  final Color onText;

  /// Floating tab bar and other frosted surfaces.
  final Color glass;
}

/// Design tokens, taken from the web prototype's computed CSS ("minimal"
/// look). Names follow the CSS custom properties. Values switch with the
/// app's brightness; see [AppColors.dark].
abstract final class AppColors {
  static const light = Palette(
    bg: Color(0xFFF3F3F5), // --bg
    surface: Color(0xFFF3F3F5), // --surface
    surface2: Color(0xFFE6E6EA), // --surface-2
    fill: Color(0xFFEAEAEE), // --fill
    fillStrong: Color(0xFFDEDDE0), // --fill-strong
    line: Color(0xFFE0E0E4), // --line
    hairline: Color(0x1706141B), // --hairline, rgba(6,20,27,.09)
    sand: Color(0xFFE4E4E9), // --sand
    tint: Color(0xFFEBEBEF), // --tint
    btnEdge: Color(0x2906141B), // --btn-edge
    actionTintStrong: Color(0x2E253745), // --action-tint-strong
    photo: Color(0xFFE6E6EA), // .photo placeholder
    text: Color(0xFF06141B), // --text
    text2: Color(0xFF5F5F64), // --text-2
    text3: Color(0xFF68686D), // --text-3
    navInk2: Color(0x9E1B1A18), // inactive tab
    action: Color(0xFF06141B), // --action
    accent: Color(0xFF253745), // --accent
    actionTint: Color(0x1A253745), // --action-tint
    verified: Color(0xFF1F5AF6), // --verified
    available: Color(0xFF1E9E5A), // --available
    danger: Color(0xFFB83127), // --danger
    onText: Color(0xFFFFFFFF),
    glass: Color(0xB8F7F7F9),
  );

  static const darkPalette = Palette(
    bg: Color(0xFF0F0F11),
    surface: Color(0xFF17171A),
    surface2: Color(0xFF202024),
    fill: Color(0xFF212125),
    fillStrong: Color(0xFF2B2B30),
    line: Color(0x1FFFFFFF), // rgba(255,255,255,.12)
    hairline: Color(0x1AFFFFFF),
    sand: Color(0xFF1A1A1D),
    tint: Color(0xFF151517),
    btnEdge: Color(0x29FFFFFF),
    actionTintStrong: Color(0x3DFFFFFF),
    photo: Color(0xFF202024),
    text: Color(0xFFF2F2F3),
    text2: Color(0xFFA4A4AA),
    text3: Color(0xFF85858B),
    navInk2: Color(0x9EF2F2F3),
    action: Color(0xFF3B3B41),
    accent: Color(0xFFF2F2F3),
    actionTint: Color(0x24FFFFFF),
    verified: Color(0xFF7FA6FF),
    available: Color(0xFF34C27A),
    danger: Color(0xFFC9443A),
    onText: Color(0xFF0F0F11),
    glass: Color(0xC71C1C20),
  );

  /// Set by the app when the brightness changes; widgets read colours at
  /// build time, so the whole tree is rebuilt after a switch.
  static bool dark = false;

  static Palette get p => dark ? darkPalette : light;

  static Color get bg => p.bg;
  static Color get surface => p.surface;
  static Color get surface2 => p.surface2;
  static Color get fill => p.fill;
  static Color get fillStrong => p.fillStrong;
  static Color get line => p.line;
  static Color get hairline => p.hairline;
  static Color get sand => p.sand;
  static Color get tint => p.tint;
  static Color get btnEdge => p.btnEdge;
  static Color get actionTintStrong => p.actionTintStrong;
  static Color get photo => p.photo;
  static Color get text => p.text;
  static Color get text2 => p.text2;
  static Color get text3 => p.text3;
  static Color get navInk2 => p.navInk2;
  static Color get action => p.action;
  static Color get accent => p.accent;
  static Color get actionTint => p.actionTint;
  static Color get verified => p.verified;
  static Color get available => p.available;
  static Color get danger => p.danger;
  static Color get onText => p.onText;
  static Color get glass => p.glass;

  /// Foreground for selected/active states: [action] in light mode, where
  /// it is near-black, and [text] in dark mode, where [action] is a grey fill.
  static Color get selected => dark ? p.text : p.action;

  // Same in both themes.
  static const star = Color(0xFFE3A33B); // .stars-fill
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
  static BoxDecoration card({double radius = 16, Color? color}) =>
      BoxDecoration(
        color: color ?? AppColors.surface,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: AppColors.hairline),
        boxShadow: AppShadows.card,
      );
}

/// Type scale. Plus Jakarta Sans throughout, as in the prototype.
abstract final class AppText {
  static const family = 'PlusJakartaSans';
  static const serif = 'InstrumentSerif';

  /// Used for any character Plus Jakarta Sans lacks (Telugu script).
  static const fallback = ['NotoSansTelugu'];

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
  static TextStyle get meta =>
      TextStyle(fontSize: 13, height: 1.4, color: AppColors.text2);
  static TextStyle get small =>
      TextStyle(fontSize: 12, height: 1.4, color: AppColors.text2);
}
