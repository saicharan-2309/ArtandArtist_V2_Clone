import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:go_router/go_router.dart';

import '../../data/catalog.dart';
import '../../data/house.dart';
import '../../data/saved.dart';
import '../router/routes.dart';
import 'nav_bar.dart';
import '../theme/tokens.dart';
import 'key_tap.dart';

/// Saves or unsaves [id] and says so the way the prototype does:
/// the first save points to Saved, the first event explains reminders,
/// a house save goes to your own account, and unsaving offers Undo.
void toggleSaved(BuildContext context, WidgetRef ref, String id) {
  final saved = ref.read(savedProvider);
  final notifier = ref.read(savedProvider.notifier);
  final c = ref.read(catalogProvider);
  final isEvent = c.events.any((e) => e.id == id);
  // The router, not this context: the card that was tapped may have been
  // rebuilt away (Home's saved strip appears) before "View" is pressed.
  final router = GoRouter.of(context);
  void view() => router.push(Paths.saved);

  if (saved.contains(id)) {
    notifier.toggle(id);
    showToast(
      context,
      'Removed from Saved',
      actionLabel: 'Undo',
      onAction: () => notifier.restore(id),
    );
    return;
  }
  final firstEvent =
      isEvent && !saved.any((s) => c.events.any((e) => e.id == s));
  notifier.toggle(id);
  final text = ref.read(actingProvider) != 'self'
      ? 'Saved to your account'
      : firstEvent
      ? "Interested. It's in Saved, and we'll remind you before it starts."
      : saved.isEmpty
      ? 'Saved. Find it in Saved, on your profile.'
      : isEvent
      ? "Interested. We'll remind you before it starts."
      : 'Saved';
  showToast(context, text, actionLabel: 'View', onAction: view);
}

enum SaveStyle {
  /// No background (list rows), 40px target.
  plain,

  /// White disc over photos (`.save--floating`), 36px.
  floating,

  /// Surface disc with a lift (`.pcard-save`), 36px.
  raised,
}

/// Bookmark toggle backed by [savedProvider].
class SaveButton extends ConsumerWidget {
  const SaveButton({
    required this.id,
    required this.label,
    this.style = SaveStyle.plain,
    super.key,
  });

  final String id;
  final String label;
  final SaveStyle style;

  /// The tappable square; the visible disc is 36 (40 plain) in its middle.
  static const tapSize = 48.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved = ref.watch(savedProvider.select((s) => s.contains(id)));
    final size = style == SaveStyle.plain ? 40.0 : 36.0;

    final decoration = switch (style) {
      SaveStyle.plain => null,
      SaveStyle.floating => BoxDecoration(
        color: AppColors.dark
            ? const Color(0xF02B2B30)
            : const Color(0xF0FFFFFF),
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.hairline, width: 0.5),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1F06141B),
            offset: Offset(0, 1),
            blurRadius: 2,
          ),
          BoxShadow(
            color: Color(0x2406141B),
            offset: Offset(0, 4),
            blurRadius: 14,
          ),
        ],
      ),
      SaveStyle.raised => BoxDecoration(
        color: AppColors.surface,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(color: AppColors.hairline, spreadRadius: 1),
          BoxShadow(
            color: Color(0x4006141B),
            offset: Offset(0, 3),
            blurRadius: 8,
            spreadRadius: -3,
          ),
        ],
      ),
    };

    return Semantics(
      button: true,
      toggled: saved,
      label: saved ? 'Saved: $label' : 'Save $label',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: TapDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => toggleSaved(context, ref, id),
          // A 48-point target around the smaller disc the design shows
          // (placements allow for the difference).
          child: SizedBox.square(
            dimension: tapSize,
            child: Center(
              child: Container(
                width: size,
                height: size,
                decoration: decoration,
                alignment: Alignment.center,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 160),
                  child: _BookmarkGlyph(key: ValueKey(saved), filled: saved),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BookmarkGlyph extends StatelessWidget {
  const _BookmarkGlyph({required this.filled, super.key});

  final bool filled;

  @override
  Widget build(BuildContext context) {
    // Lucide's bookmark is outline-only; the saved state stacks a filled
    // Material bookmark under it so the outline stays identical.
    return SizedBox.square(
      dimension: 18,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (filled) Icon(Icons.bookmark, size: 19, color: AppColors.text),
          Icon(LucideIcons.bookmark, size: 18, color: AppColors.text),
        ],
      ),
    );
  }
}
