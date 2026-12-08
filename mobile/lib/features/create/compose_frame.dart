import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/online.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_photo.dart';
import '../../core/widgets/media_pick.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/nav_bar.dart' show showToast;
import '../../core/widgets/pressable.dart';
import '../../core/widgets/key_tap.dart';

/// Full-screen composer: close on the left, title, publish on the right.
class ComposeFrame extends StatelessWidget {
  const ComposeFrame({
    required this.title,
    required this.body,
    required this.canPublish,
    required this.onPublish,
    this.textActions = false,
    this.bottom,
    this.onClose,
    this.publishLabel = 'Publish',
    super.key,
  });

  /// Runs instead of closing straight away (asks before discarding).
  final VoidCallback? onClose;

  /// Spoken label of the ✓ button ("Publish event", "Save event").
  final String publishLabel;

  final String title;
  final Widget body;
  final bool canPublish;
  final VoidCallback onPublish;

  /// "Cancel" / "Post" text buttons instead of ✕ / ✓ icons.
  final bool textActions;
  final Widget? bottom;

  /// Publishes only with a connection: offline the composer stays open
  /// with everything in it, instead of closing and losing it.
  static bool _checking = false;
  Future<void> _publish(BuildContext context) async {
    if (_checking) return;
    _checking = true;
    try {
      if (await online()) {
        onPublish();
      } else if (context.mounted) {
        showToast(context, offlineKept);
      }
    } finally {
      _checking = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final leading = textActions
        ? TextButton(
            onPressed: onClose ?? () => Navigator.of(context).maybePop(),
            child: Text(
              'Cancel',
              style: TextStyle(fontSize: 17, color: AppColors.text),
            ),
          )
        : IconButton(
            tooltip: 'Close',
            icon: const Icon(LucideIcons.x, size: 24),
            onPressed: onClose ?? () => Navigator.of(context).maybePop(),
          );

    final publish = textActions
        ? Pressable(
            semanticLabel: 'Post',
            onTap: canPublish ? () => _publish(context) : null,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              height: 34,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: canPublish
                    ? AppColors.action
                    : AppColors.dark
                    ? AppColors.fillStrong
                    : const Color(0xFFA3A4A8),
                borderRadius: BorderRadius.circular(AppRadii.pill),
              ),
              child: Text(
                'Post',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: !canPublish && AppColors.dark
                      ? AppColors.text3
                      : Colors.white,
                ),
              ),
            ),
          )
        : Semantics(
            button: true,
            enabled: canPublish,
            label: publishLabel,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: TapDetector(
                onTap: canPublish ? () => _publish(context) : null,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: canPublish ? AppColors.action : AppColors.fill,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    LucideIcons.check,
                    size: 22,
                    color: canPublish ? Colors.white : AppColors.text2,
                  ),
                ),
              ),
            ),
          );

    // With a keyboard: Esc closes (asking first, as the close button
    // does) and Ctrl or Cmd + Enter publishes.
    KeyEventResult onKey(FocusNode _, KeyEvent e) {
      if (e is! KeyDownEvent) return KeyEventResult.ignored;
      if (e.logicalKey == LogicalKeyboardKey.escape) {
        (onClose ?? () => Navigator.of(context).maybePop())();
        return KeyEventResult.handled;
      }
      final keys = HardwareKeyboard.instance;
      if (e.logicalKey == LogicalKeyboardKey.enter &&
          (keys.isControlPressed || keys.isMetaPressed) &&
          canPublish) {
        _publish(context);
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }

    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: onKey,
      child: Scaffold(
        backgroundColor: AppColors.bg,
        body: SafeArea(
          child: Column(
            children: [
              SizedBox(
                height: 56,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 92,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: leading,
                        ),
                      ),
                      Expanded(
                        child: Text(
                          title,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 92,
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: Padding(
                            padding: const EdgeInsets.only(right: 10),
                            child: publish,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(child: body),
              ?bottom,
            ],
          ),
        ),
      ),
    );
  }
}

/// Gallery, camera or a sample still.
Future<Media?> pickSampleStill(BuildContext context) => pickPhoto(context);

/// Filled card that groups fields (`.cform-card`).
class FieldCard extends StatelessWidget {
  const FieldCard({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.fill,
        borderRadius: BorderRadius.circular(AppRadii.m),
      ),
      child: Column(
        children: [
          for (final (i, c) in children.indexed) ...[
            if (i > 0)
              Padding(
                padding: EdgeInsets.only(left: 16),
                child: Divider(height: 1, color: AppColors.line),
              ),
            c,
          ],
        ],
      ),
    );
  }
}

/// Bare text input inside a [FieldCard], with a small label above.
class CardInput extends StatelessWidget {
  const CardInput({
    required this.label,
    required this.controller,
    this.hint,
    this.icon,
    this.maxLines = 1,
    this.keyboardType,
    this.onChanged,
    this.trailing,
    super.key,
  });

  final String label;
  final TextEditingController controller;
  final String? hint;
  final IconData? icon;
  final int maxLines;
  final TextInputType? keyboardType;
  final ValueChanged<String>? onChanged;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 12, 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon != null) ...[
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Icon(icon, size: 20),
            ),
            const SizedBox(width: 14),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.text2,
                  ),
                ),
                TextField(
                  controller: controller,
                  maxLines: maxLines,
                  minLines: 1,
                  keyboardType: keyboardType,
                  onChanged: onChanged,
                  textCapitalization: TextCapitalization.sentences,
                  style: const TextStyle(fontSize: 17),
                  decoration: InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    hintText: hint,
                    hintStyle: TextStyle(color: AppColors.text3),
                    contentPadding: const EdgeInsets.symmetric(vertical: 6),
                  ),
                ),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// A row with a label on the left and a tappable value on the right.
class CardPick extends StatelessWidget {
  const CardPick({
    required this.label,
    required this.value,
    this.onTap,
    this.icon,
    this.leading,
    this.trailingIcon = LucideIcons.chevronDown,
    super.key,
  });

  final String label;
  final String value;

  /// Null for a row that only shows a fixed value.
  final VoidCallback? onTap;
  final IconData? icon;
  final Widget? leading;
  final IconData trailingIcon;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: SizedBox(
        height: 52,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: 14)],
              if (icon != null) ...[
                Icon(icon, size: 20),
                const SizedBox(width: 14),
              ],
              Expanded(
                child: Text(label, style: const TextStyle(fontSize: 17)),
              ),
              Text(
                value,
                style: TextStyle(fontSize: 17, color: AppColors.text2),
              ),
              const SizedBox(width: 6),
              Icon(trailingIcon, size: 16, color: AppColors.text2),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pick one of [options] in a sheet.
Future<String?> pickOne(
  BuildContext context, {
  required String title,
  required List<String> options,
  String? current,
}) => showAppSheet<String>(
  context,
  title: title,
  builder: (sheet) => Container(
    decoration: BoxDecoration(
      color: AppColors.fill,
      borderRadius: BorderRadius.circular(AppRadii.m),
    ),
    child: Column(
      children: [
        for (final o in options)
          ListTile(
            title: Text(o, style: const TextStyle(fontSize: 17)),
            trailing: o == current
                ? const Icon(LucideIcons.check, size: 20)
                : null,
            onTap: () => Navigator.pop(sheet, o),
          ),
      ],
    ),
  ),
);

/// "Discard changes?" with Discard and Keep editing; true to discard.
Future<bool> confirmDiscard(
  BuildContext context, {
  String title = 'Discard changes?',
}) async {
  final discard = await showAppSheet<bool>(
    context,
    title: title,
    builder: (sheet) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppButton(
          'Discard',
          size: ButtonSize.l,
          variant: ButtonVariant.danger,
          onTap: () => Navigator.pop(sheet, true),
        ),
        const SizedBox(height: 10),
        AppButton(
          'Keep editing',
          size: ButtonSize.l,
          variant: ButtonVariant.secondary,
          onTap: () => Navigator.pop(sheet, false),
        ),
      ],
    ),
  );
  return discard ?? false;
}
