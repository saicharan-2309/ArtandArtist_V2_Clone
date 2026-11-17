import '../../core/theme/text_fit.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/tokens.dart';
import '../../data/world.dart';
import '../../shell/glass_tab_bar.dart';
import 'discover_data.dart';
import 'widgets/discover_header.dart';
import 'widgets/discover_views.dart';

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

    return ColoredBox(
      color: AppColors.bg,
      child: SafeArea(
        bottom: false,
        child: GestureDetector(
          // Tapping outside the search field dismisses the keyboard.
          onTap: () => FocusScope.of(context).unfocus(),
          behavior: HitTestBehavior.translucent,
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
}
