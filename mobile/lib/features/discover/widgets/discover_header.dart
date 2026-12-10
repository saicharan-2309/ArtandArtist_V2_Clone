import '../../../core/theme/text_fit.dart';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/router/routes.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/app_photo.dart';
import '../discover_data.dart';
import '../../../shell/desktop.dart' show Desktop, MouseDrag;
import '../../../core/widgets/key_tap.dart';

/// Sticky search field plus the object-chip row (`.search-wrap`), pinned
/// under the large "Discover" title as the page scrolls.
class DiscoverHeaderDelegate extends SliverPersistentHeaderDelegate {
  /// [grow]: the phone's text size (see textGrow); the chips grow with it.
  /// [dark]: the theme it was built for. A pinned header is only rebuilt
  /// when its delegate changes, so switching theme must change it.
  const DiscoverHeaderDelegate({this.grow = 1, this.dark = false});

  final double grow;
  final bool dark;

  double get _height => 4.0 + 58 + 107 * grow;

  @override
  double get minExtent => _height;

  @override
  double get maxExtent => _height;

  @override
  bool shouldRebuild(covariant DiscoverHeaderDelegate oldDelegate) =>
      oldDelegate.grow != grow || oldDelegate.dark != dark;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: ColoredBox(
          color: AppColors.bg.withValues(alpha: 0.9), // --base at 90%
          child: const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Column(children: [_SearchRow(), _Chips()]),
          ),
        ),
      ),
    );
  }
}

class _SearchRow extends ConsumerStatefulWidget {
  const _SearchRow();

  @override
  ConsumerState<_SearchRow> createState() => _SearchRowState();
}

class _SearchRowState extends ConsumerState<_SearchRow> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final view = ref.watch(discoverViewProvider);
    final hasQuery = ref.watch(discoverQueryProvider).isNotEmpty;

    return SizedBox(
      height: 58,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Container(
              height: 50,
              margin: const EdgeInsets.only(left: AppSpace.gutter, right: 4),
              padding: const EdgeInsets.only(left: 18, right: 4),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(AppRadii.pill),
                border: Border.all(color: AppColors.hairline),
              ),
              child: Row(
                children: [
                  Icon(LucideIcons.search, size: 18, color: AppColors.text),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      focusNode: discoverSearchFocus,
                      onChanged: ref.read(discoverQueryProvider.notifier).set,
                      textInputAction: TextInputAction.search,
                      style: TextStyle(fontSize: 17, color: AppColors.text),
                      cursorColor: AppColors.selected,
                      decoration: InputDecoration(
                        isCollapsed: true,
                        // Fills the pill's height, so the whole bar is the
                        // tap target, not just the line of text.
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 12,
                        ),
                        border: InputBorder.none,
                        // On a computer, the shortcut to get here.
                        hintText: Desktop.of(context)
                            ? '${view.placeholder}   ( / )'
                            : view.placeholder,
                        // A placeholder clips at the edge; no ellipsis.
                        hintStyle: TextStyle(
                          fontSize: 17,
                          color: AppColors.text2,
                          overflow: TextOverflow.clip,
                        ),
                        hintMaxLines: 1,
                      ),
                    ),
                  ),
                  if (hasQuery)
                    MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: Semantics(
                        button: true,
                        label: 'Clear search',
                        child: TapDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            _controller.clear();
                            ref.read(discoverQueryProvider.notifier).set('');
                          },
                          child: SizedBox.square(
                            dimension: 44,
                            child: Center(
                              child: Container(
                                width: 28,
                                height: 28,
                                decoration: BoxDecoration(
                                  color: AppColors.fill,
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  LucideIcons.x,
                                  size: 16,
                                  color: AppColors.text2,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Semantics(
            button: true,
            label: 'Saved',
            excludeSemantics: true,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: TapDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => context.push(Paths.saved),
                child: Padding(
                  padding: EdgeInsets.only(top: 5, right: AppSpace.gutter - 8),
                  child: SizedBox.square(
                    dimension: 40,
                    child: Icon(
                      LucideIcons.bookmark,
                      size: 22,
                      color: AppColors.text,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Chips extends ConsumerWidget {
  const _Chips();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(discoverViewProvider);
    return SizedBox(
      height: 107 * textGrow(context),
      child: MouseDrag(
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(
            AppSpace.gutter,
            4,
            AppSpace.gutter,
            14,
          ),
          itemCount: DiscoverView.values.length,
          separatorBuilder: (_, _) => const SizedBox(width: 10),
          itemBuilder: (context, i) {
            final v = DiscoverView.values[i];
            return _ObjectChip(
              view: v,
              on: v == current,
              onTap: () => ref.read(discoverViewProvider.notifier).set(v),
            );
          },
        ),
      ),
    );
  }
}

/// A raised "object" button that presses in when selected (`.dtab`).
class _ObjectChip extends StatelessWidget {
  const _ObjectChip({
    required this.view,
    required this.on,
    required this.onTap,
  });

  final DiscoverView view;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isCraft = view.icon.startsWith('crafts/');
    return Semantics(
      button: true,
      selected: on,
      label: view.label,
      excludeSemantics: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: TapDetector(
          onTap: onTap,
          // As wide as its label needs (at least the object's 76), so long
          // labels and large system text never run into the next chip.
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 76),
            child: Column(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  width: 68,
                  height: 62,
                  transform: Matrix4.translationValues(0, on ? 2 : 0, 0),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppColors.hairline),
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: on
                          ? [AppColors.tint, AppColors.sand]
                          : [AppColors.surface, AppColors.tint],
                    ),
                    boxShadow: on
                        ? null
                        : const [
                            BoxShadow(
                              color: Color(0x2906141B),
                              offset: Offset(0, 3),
                              spreadRadius: -1,
                            ),
                            BoxShadow(
                              color: Color(0x4D06141B),
                              offset: Offset(0, 8),
                              blurRadius: 14,
                              spreadRadius: -8,
                            ),
                          ],
                  ),
                  // Pressed-in look: a soft shade along the top edge (`inset 0 2px 5px`).
                  foregroundDecoration: on
                      ? BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          gradient: const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment(0, -0.6),
                            colors: [Color(0x2606141B), Color(0x0006141B)],
                          ),
                        )
                      : const BoxDecoration(
                          borderRadius: BorderRadius.all(Radius.circular(18)),
                          border: Border(
                            top: BorderSide(color: Color(0xCCFFFFFF)),
                          ),
                        ),
                  alignment: Alignment.center,
                  child: Image.asset(
                    Media.asset(view.icon),
                    width: isCraft ? 52 : 44,
                    height: isCraft ? 52 : 44,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  view.label,
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.2,
                    fontWeight: on ? FontWeight.w600 : FontWeight.w500,
                    color: on ? AppColors.text : AppColors.text2,
                  ),
                ),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  margin: const EdgeInsets.only(top: 3),
                  width: on ? 18 : 0,
                  height: 2,
                  decoration: BoxDecoration(
                    color: AppColors.selected,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The Discover search field, so the web app's "/" shortcut can put the
/// cursor in it.
final discoverSearchFocus = FocusNode(debugLabel: 'Discover search');
