import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/router/routes.dart';
import '../../../core/theme/tokens.dart';
import '../../../data/models.dart';
import '../../home/widgets/home_cards.dart' show PersonCard, Rail;
import '../discover_data.dart';
import 'discover_tiles.dart';
import 'filter_bar.dart';

const _sectionTitle = TextStyle(
  fontSize: 22,
  fontWeight: FontWeight.w600,
  height: 1.2,
);

/// Section with a 22px title and optional "See all" (`.dh-sec` on Discover).
class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child, this.onSeeAll});

  final String title;
  final Widget child;
  final VoidCallback? onSeeAll;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.section),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
            child: SizedBox(
              height: 36,
              child: Row(
                children: [
                  Expanded(child: Text(title, style: _sectionTitle)),
                  if (onSeeAll != null)
                    GestureDetector(
                      onTap: onSeeAll,
                      behavior: HitTestBehavior.opaque,
                      child: Semantics(
                        button: true,
                        label: 'See all: $title',
                        excludeSemantics: true,
                        child: const Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 8,
                          ),
                          child: Text('See all', style: AppText.sectionAction),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}

/// Rows separated by hairlines (`.list > * + *`).
class _Divided extends StatelessWidget {
  const _Divided(this.children);

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) Divider(height: 1, thickness: 1, color: AppColors.line),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(AppSpace.gutter, 40, AppSpace.gutter, 0),
    child: Text(
      'Nothing matches yet. Try another search or filter.',
      textAlign: TextAlign.center,
      style: AppText.meta,
    ),
  );
}

/// "All": a taste of every kind of thing.
class AllView extends ConsumerWidget {
  const AllView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(discoverDataProvider);
    final go = ref.read(discoverViewProvider.notifier).set;
    final people = d.people.take(8).toList();
    final posts = d.postRail;
    final projects = d.projects.take(8).toList();
    final events = d.events
        .where((e) => e.city == d.c.viewer.city)
        .take(2)
        .toList();
    final opps = d.opportunities.take(3).toList();

    if ([people, posts, projects, events, opps].every((l) => l.isEmpty)) {
      return const _Empty();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (people.isNotEmpty)
          _Section(
            title: 'People',
            onSeeAll: () => go(DiscoverView.people),
            child: Rail(
              itemWidth: 160,
              height: PersonCard.railHeight,
              padding: const EdgeInsets.fromLTRB(
                AppSpace.gutter,
                4,
                AppSpace.gutter,
                6,
              ),
              children: [
                for (final p in people)
                  PersonCard(
                    person: p,
                    onTap: () => context.push(Paths.person(p.id)),
                  ),
              ],
            ),
          ),
        if (posts.isNotEmpty)
          _Section(
            title: 'Posts',
            onSeeAll: () => go(DiscoverView.posts),
            child: Rail(
              itemWidth: 132,
              height: 176,
              children: [for (final p in posts) RailPost(post: p)],
            ),
          ),
        if (projects.isNotEmpty)
          _Section(
            title: 'Projects',
            onSeeAll: () => go(DiscoverView.projects),
            child: Rail(
              itemWidth: 128,
              height: 262,
              children: [for (final p in projects) RailProject(project: p)],
            ),
          ),
        if (events.isNotEmpty)
          _Section(
            title: 'Events',
            onSeeAll: () => go(DiscoverView.events),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
              child: Column(
                children: [
                  for (final e in events) ...[
                    EventTicket(event: e),
                    const SizedBox(height: 10),
                  ],
                ],
              ),
            ),
          ),
        if (opps.isNotEmpty)
          _Section(
            title: 'Opportunities',
            onSeeAll: () => go(DiscoverView.opportunities),
            child: _Divided([
              for (final o in opps) OpportunityListRow(opportunity: o),
            ]),
          ),
      ],
    );
  }
}

class PostsView extends ConsumerWidget {
  const PostsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cols = ref.watch(discoverDataProvider).postColumns;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilterBar(facets: [Facet('posts.craft', 'Any craft', craftLabels)]),
        const SizedBox(height: 12),
        if (cols.every((c) => c.isEmpty))
          const _Empty()
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.gutter,
              4,
              AppSpace.gutter,
              0,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (i, col) in cols.indexed) ...[
                  if (i > 0) const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      children: [
                        for (final p in col) ...[
                          MasonryTile(post: p),
                          const SizedBox(height: 10),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class PeopleView extends ConsumerWidget {
  const PeopleView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final people = ref.watch(discoverDataProvider).people;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilterBar(
          facets: [Facet('people.craft', 'Any craft', craftLabels)],
          toggles: const [Toggle('people.open', 'Open to work')],
          moreFilters: const [
            Toggle('people.verified', 'Has verified credits'),
          ],
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${people.length} people',
                  style: TextStyle(fontSize: 13, color: AppColors.text2),
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Production houses',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.selected,
                    ),
                  ),
                  Icon(
                    LucideIcons.chevronRight,
                    size: 16,
                    color: AppColors.selected,
                  ),
                ],
              ),
            ],
          ),
        ),
        if (people.isEmpty)
          const _Empty()
        else
          _Divided([for (final p in people) PersonListRow(person: p)]),
      ],
    );
  }
}

class OpportunitiesView extends ConsumerWidget {
  const OpportunitiesView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final opps = ref.watch(discoverDataProvider).opportunities;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilterBar(
          facets: [
            Facet('opps.type', 'All types', {
              OpportunityKind.crew.name: 'Crew jobs',
              OpportunityKind.casting.name: 'Casting',
              OpportunityKind.collab.name: 'Collaborations',
            }),
          ],
          toggles: const [Toggle('opps.mine', 'My crafts')],
          moreFilters: const [Toggle('opps.paid', 'Paid only')],
        ),
        const SizedBox(height: 12),
        if (opps.isEmpty)
          const _Empty()
        else
          _Divided([for (final o in opps) OpportunityListRow(opportunity: o)]),
      ],
    );
  }
}

class ProjectsView extends ConsumerWidget {
  const ProjectsView({super.key});

  static const _stages = [
    'Development',
    'Pre-production',
    'Shooting',
    'Post-production',
    'Released',
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final projects = ref.watch(discoverDataProvider).projects;
    final rows = [
      for (var i = 0; i < projects.length; i += 2)
        projects.skip(i).take(2).toList(),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilterBar(
          facets: [
            Facet('projects.stage', 'All stages', {
              for (final s in _stages) s: s,
            }),
          ],
        ),
        const SizedBox(height: 12),
        if (projects.isEmpty)
          const _Empty()
        else
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
            child: Column(
              children: [
                for (final row in rows) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: PosterItem(project: row[0])),
                      const SizedBox(width: 14),
                      Expanded(
                        child: row.length > 1
                            ? PosterItem(project: row[1])
                            : const SizedBox(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class EventsView extends ConsumerWidget {
  const EventsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final events = ref.watch(discoverDataProvider).events;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilterBar(
          facets: [
            const Facet('events.city', 'Any city', {
              'Hyderabad': 'Hyderabad',
              'Mumbai': 'Mumbai',
              'Kochi': 'Kochi',
            }),
            const Facet('events.when', 'Any time', {
              'week': 'This week',
              'month': 'This month',
            }),
            Facet('events.type', 'All types', {
              for (final t in EventType.values) t.name: t.kindLabel,
            }),
          ],
        ),
        const SizedBox(height: 12),
        if (events.isEmpty)
          const _Empty()
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.gutter,
              4,
              AppSpace.gutter,
              0,
            ),
            child: Column(
              children: [
                for (final e in events) ...[
                  EventTicket(event: e),
                  const SizedBox(height: 10),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class ReviewsView extends ConsumerWidget {
  const ReviewsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(discoverDataProvider);
    final fresh = d.freshFilms;
    final top = d.topRated;
    final recent = d.recentReviews;

    Widget head(String t) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
      child: SizedBox(
        height: 36,
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(t, style: _sectionTitle),
        ),
      ),
    );

    if (fresh.isEmpty && top.isEmpty && recent.isEmpty) return const _Empty();

    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (fresh.isNotEmpty) ...[
            head('Out this Friday'),
            const SizedBox(height: 8),
            Rail(
              itemWidth: 266,
              height: 266 * 4.1 / 3,
              children: [
                for (final p in fresh)
                  FreshFilmCard(project: p, quote: d.quoteFor(p.id)),
              ],
            ),
            const SizedBox(height: 14),
          ],
          if (top.isNotEmpty) ...[
            const SizedBox(height: AppSpace.section),
            head('Top rated'),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
              child: Column(
                children: [
                  for (final (i, p) in top.indexed) ...[
                    RankRow(rank: i + 1, project: p),
                    const SizedBox(height: 8),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 6),
          ],
          if (recent.isNotEmpty) ...[
            const SizedBox(height: AppSpace.section),
            head('Recent reviews'),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final (project, review) in recent) ...[
                    SizedBox(
                      height: 32,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          project.title,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    ReviewCard(
                      review: review,
                      age: DiscoverData.reviewAge(review, project.releaseDate),
                    ),
                    const SizedBox(height: 10),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
