import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/tokens.dart';
import '../../shell/glass_tab_bar.dart';
import 'discover_data.dart';
import 'widgets/discover_header.dart';
import 'widgets/discover_views.dart';

class DiscoverScreen extends ConsumerWidget {
  const DiscoverScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
              const SliverPersistentHeader(
                pinned: true,
                delegate: DiscoverHeaderDelegate(),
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
    );
  }
}
