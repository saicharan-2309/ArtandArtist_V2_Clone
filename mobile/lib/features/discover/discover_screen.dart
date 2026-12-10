import 'dart:math' as math;
import '../../core/theme/text_fit.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/tokens.dart';
import '../../data/world.dart';
import '../../shell/glass_tab_bar.dart';
import '../../core/widgets/app_photo.dart' show Media;
import '../../shell/desktop.dart';
import 'discover_data.dart';
import 'widgets/discover_header.dart';
import 'widgets/discover_views.dart';
import '../../core/widgets/key_tap.dart';

class DiscoverScreen extends ConsumerStatefulWidget {
  const DiscoverScreen({this.view, super.key});

  /// Opens a chip directly, e.g. `/discover?view=posts`.
  final String? view;

  @override
  ConsumerState<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends ConsumerState<DiscoverScreen> {
  Timer? _searching;

  @override
  void dispose() {
    _searching?.cancel();
    super.dispose();
  }

  /// Signed in, only a page of everything is loaded; typing asks the
  /// server too, so anyone can be found.
  void _search(String q) {
    _searching?.cancel();
    _searching = Timer(
      const Duration(milliseconds: 400),
      () => ref.read(worldProvider.notifier).search(q),
    );
  }

  /// What each view lists, to load more of.
  static List<WorldKind> _kinds(DiscoverView v) => switch (v) {
    DiscoverView.all => WorldKind.values,
    DiscoverView.posts => const [WorldKind.posts],
    DiscoverView.people => const [WorldKind.people, WorldKind.houses],
    DiscoverView.opportunities => const [WorldKind.roles],
    DiscoverView.projects || DiscoverView.reviews => const [WorldKind.projects],
    DiscoverView.events => const [WorldKind.events],
  };

  /// The first page of everything the view lists. Sign-in loads only
  /// what Home needs (people in the person's own city, for one); without
  /// this, a short list never scrolls, so the rest never loaded.
  void _fill(DiscoverView v) {
    final loader = ref.read(worldProvider.notifier);
    for (final kind in _kinds(v)) {
      if (!ref.read(worldProvider).pages.containsKey(kind)) loader.more(kind);
    }
  }

  /// Near the end of a list, the next page.
  bool _onScroll(ScrollNotification n) {
    // The page itself, not a rail scrolling sideways inside it.
    if (n.depth == 0 &&
        n.metrics.axis == Axis.vertical &&
        n.metrics.extentAfter < 800) {
      final loader = ref.read(worldProvider.notifier);
      final view = ref.read(discoverViewProvider);
      if (view == DiscoverView.all) return false;
      for (final kind in _kinds(view)) {
        loader.more(kind);
      }
    }
    return false;
  }

  @override
  void didUpdateWidget(DiscoverScreen old) {
    super.didUpdateWidget(old);
    if (widget.view != old.view) _apply();
  }

  @override
  void initState() {
    super.initState();
    _apply();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _fill(ref.read(discoverViewProvider)),
    );
  }

  void _apply() {
    final v = DiscoverView.values
        .where((v) => v.name == widget.view)
        .firstOrNull;
    if (v != null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => ref.read(discoverViewProvider.notifier).set(v),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(discoverQueryProvider, (_, q) => _search(q));
    ref.listen(discoverViewProvider, (_, v) => _fill(v));
    final view = ref.watch(discoverViewProvider);
    final bottom = MediaQuery.paddingOf(context).bottom;

    final body = switch (view) {
      DiscoverView.all => const AllView(),
      DiscoverView.posts => const PostsView(),
      DiscoverView.people => const PeopleView(),
      DiscoverView.opportunities => const OpportunitiesView(),
      DiscoverView.projects => const ProjectsView(),
      DiscoverView.events => const EventsView(),
      DiscoverView.reviews => const ReviewsView(),
    };

    if (Desktop.of(context)) return _desktop(context, view, body);

    return ColoredBox(
      color: AppColors.bg,
      child: SafeArea(
        bottom: false,
        child: GestureDetector(
          // Tapping outside the search field dismisses the keyboard.
          onTap: () => FocusScope.of(context).unfocus(),
          behavior: HitTestBehavior.translucent,
          // Not a control: screen readers shouldn't offer the whole page
          // as an unnamed button.
          excludeFromSemantics: true,
          child: NotificationListener<ScrollNotification>(
            onNotification: _onScroll,
            child: CustomScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              slivers: [
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      AppSpace.gutter,
                      20,
                      AppSpace.gutter,
                      16,
                    ),
                    child: Text(
                      'Discover',
                      style: TextStyle(
                        fontSize: 34,
                        fontWeight: FontWeight.w600,
                        height: 1.05,
                        letterSpacing: -0.34,
                      ),
                    ),
                  ),
                ),
                SliverPersistentHeader(
                  pinned: true,
                  delegate: DiscoverHeaderDelegate(
                    grow: textGrow(context),
                    dark: Theme.of(context).brightness == Brightness.dark,
                  ),
                ),
                SliverPadding(
                  padding: EdgeInsets.only(
                    top: 16,
                    bottom: GlassTabBar.clearance + bottom,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 180),
                      child: KeyedSubtree(key: ValueKey(view), child: body),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// On a computer: the kinds of thing to find down the left, the results
  /// in a card (the search box is in the top bar).
  Widget _desktop(BuildContext context, DiscoverView view, Widget body) {
    final media = MediaQuery.of(context);
    const navW = 232.0;
    // The page spans the window (so a dialog dims all of it); the columns
    // keep to the site's width in the middle.
    final width = math.min(contentWidth, media.size.width - deskGap * 2);
    final mainW = width - navW - deskGap;
    final query = ref.watch(discoverQueryProvider);
    final where = view == DiscoverView.all
        ? 'everything'
        : view.label.toLowerCase();
    final title = query.isNotEmpty
        ? 'Results for “$query”'
        : view == DiscoverView.all
        ? 'Discover'
        : view.label;
    return Center(
      child: SizedBox(
        width: width,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FocusTraversalGroup(
              child: SizedBox(
                width: navW,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(vertical: deskGap),
                  child: DeskCard(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final v in DiscoverView.values)
                          _DeskViewItem(
                            view: v,
                            on: v == view,
                            onTap: () =>
                                ref.read(discoverViewProvider.notifier).set(v),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: deskGap),
            FocusTraversalGroup(
              child: SizedBox(
                width: mainW,
                child: MediaQuery(
                  data: media.copyWith(size: Size(mainW, media.size.height)),
                  child: NotificationListener<ScrollNotification>(
                    onNotification: _onScroll,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(vertical: deskGap),
                      child: DeskCard(
                        clip: true,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                AppSpace.gutter,
                                20,
                                AppSpace.gutter,
                                14,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 22,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.text,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          query.isNotEmpty
                                              ? 'In $where'
                                              : view.placeholder.replaceFirst(
                                                  'Search',
                                                  'Find',
                                                ),
                                          style: TextStyle(
                                            fontSize: 14,
                                            color: AppColors.text2,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (query.isNotEmpty)
                                    DeskPillButton(
                                      'Clear search',
                                      outlined: true,
                                      onTap: () => ref
                                          .read(discoverQueryProvider.notifier)
                                          .set(''),
                                    ),
                                ],
                              ),
                            ),
                            Divider(height: 1, color: AppColors.line),
                            const SizedBox(height: 14),
                            AnimatedSwitcher(
                              duration: const Duration(milliseconds: 180),
                              child: KeyedSubtree(
                                key: ValueKey(view),
                                child: body,
                              ),
                            ),
                            const SizedBox(height: 24),
                          ],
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
    );
  }
}

/// One kind of thing to find, down the left of Discover on a computer.
class _DeskViewItem extends StatefulWidget {
  const _DeskViewItem({
    required this.view,
    required this.on,
    required this.onTap,
  });

  final DiscoverView view;
  final bool on;
  final VoidCallback onTap;

  @override
  State<_DeskViewItem> createState() => _DeskViewItemState();
}

class _DeskViewItemState extends State<_DeskViewItem> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final on = widget.on;
    return Semantics(
      button: true,
      selected: on,
      label: widget.view.label,
      excludeSemantics: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: TapDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 100),
            height: 48,
            padding: const EdgeInsets.only(left: 13, right: 12),
            decoration: BoxDecoration(
              color: on
                  ? AppColors.fill
                  : _hover
                  ? AppColors.surface2
                  : Colors.transparent,
              border: Border(
                left: BorderSide(
                  color: on ? AppColors.brand : Colors.transparent,
                  width: 3,
                ),
              ),
            ),
            child: Row(
              children: [
                Image.asset(
                  Media.asset(widget.view.icon),
                  width: 28,
                  height: 28,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    widget.view == DiscoverView.all
                        ? 'Everything'
                        : widget.view.label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                      color: AppColors.text,
                    ),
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
