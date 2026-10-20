import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/saved.dart';
import '../theme/tokens.dart';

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
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => ref.read(savedProvider.notifier).toggle(id),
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
