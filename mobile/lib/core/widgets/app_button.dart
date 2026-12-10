import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'pressable.dart';

enum ButtonVariant { primary, outline, secondary, plain, danger, solidDanger }

enum ButtonSize {
  s(34, 14, 15),

  /// `.btn--s` given a 44 touch height (`.interest .btn`).
  t(44, 14, 15),
  m(46, 22, 17),
  l(54, 28, 17);

  const ButtonSize(this.height, this.pad, this.font);
  final double height;
  final double pad;
  final double font;
}

/// Pill button (`.btn`): primary is solid ink, outline has a 1px edge,
/// secondary looks the same as outline, danger is solid red, plain is text.
class AppButton extends StatelessWidget {
  const AppButton(
    this.label, {
    required this.onTap,
    this.variant = ButtonVariant.primary,
    this.size = ButtonSize.m,
    this.icon,
    this.expand = false,
    this.semanticLabel,
    this.busy = false,
    this.fontSize,
    super.key,
  });

  final String label;
  final VoidCallback? onTap;
  final ButtonVariant variant;
  final ButtonSize size;
  final IconData? icon;

  /// Fill the available width.
  final bool expand;
  final String? semanticLabel;
  final bool busy;

  /// Overrides the size's text size (`.wp-cta` is 54 tall with 15px text).
  final double? fontSize;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null && !busy;
    final (bg, fg, edge) = switch (variant) {
      ButtonVariant.primary => (AppColors.action, Colors.white, null),
      ButtonVariant.outline => (
        AppColors.bg,
        AppColors.text,
        AppColors.btnEdge,
      ),
      // `.btn--secondary` and `.btn--outline` share one look.
      ButtonVariant.secondary => (
        AppColors.bg,
        AppColors.text,
        AppColors.btnEdge,
      ),
      ButtonVariant.plain => (Colors.transparent, AppColors.text2, null),
      // `.btn--danger`: solid red, white text.
      ButtonVariant.danger => (AppColors.danger, Colors.white, null),
      ButtonVariant.solidDanger => (AppColors.danger, Colors.white, null),
    };

    final content = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (busy)
          SizedBox.square(
            dimension: 16,
            child: CircularProgressIndicator(strokeWidth: 2, color: fg),
          )
        else if (icon != null)
          Icon(icon, size: size.font + 3, color: fg),
        if ((busy || icon != null) && label.isNotEmpty)
          const SizedBox(width: 8),
        if (label.isNotEmpty)
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: fontSize ?? size.font,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
          ),
      ],
    );

    return Opacity(
      opacity: enabled || busy ? 1 : 0.35,
      child: Pressable(
        semanticLabel: semanticLabel ?? label,
        onTap: enabled ? onTap : null,
        child: Container(
          height: size.height,
          width: expand ? double.infinity : null,
          padding: EdgeInsets.symmetric(
            horizontal: variant == ButtonVariant.plain ? 8 : size.pad,
          ),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(AppRadii.pill),
            border: edge == null ? null : Border.all(color: edge),
          ),
          child: content,
        ),
      ),
    );
  }
}

/// Round 40px icon button used in bars (`.icon-btn`).
class IconBtn extends StatelessWidget {
  const IconBtn(
    this.icon, {
    required this.label,
    required this.onTap,
    this.size = 22,
    this.color,
    this.background,
    super.key,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final double size;
  final Color? color;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final button = Pressable(
      semanticLabel: label,
      scale: 0.9,
      onTap: onTap,
      // A 48-point target (Google's minimum; Apple's is 44) around the
      // 40-point circle the design shows.
      child: SizedBox.square(
        dimension: 48,
        child: Center(
          child: Container(
            width: 40,
            height: 40,
            decoration: background == null
                ? null
                : BoxDecoration(color: background, shape: BoxShape.circle),
            child: Icon(icon, size: size, color: color ?? AppColors.text),
          ),
        ),
      ),
    );
    // With a mouse, an icon alone doesn't say what it does: name it on
    // hover (screen readers already have the label).
    return kIsWeb
        ? Tooltip(message: label, excludeFromSemantics: true, child: button)
        : button;
  }
}
