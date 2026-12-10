import '../../../core/theme/text_fit.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/router/routes.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/party.dart';
import '../../../core/widgets/stars.dart';
import '../../../core/widgets/pressable.dart';
import '../../../data/models.dart';
import '../../home/widgets/home_cards.dart' show PersonCard, Rail;
import '../discover_data.dart';
import 'discover_tiles.dart';
import 'filter_bar.dart';
import '../../../shell/desktop.dart' show ColumnRows, Desktop, desktopColumns;
import '../../../core/widgets/key_tap.dart';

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
            // 48 tall so "See all" is a full-size tap target.
            child: SizedBox(
              height: 48,
              child: Row(
                children: [
                  Expanded(child: Text(title, style: _sectionTitle)),
                  if (onSeeAll != null)
                    MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: TapDetector(
                        onTap: onSeeAll,
                        behavior: HitTestBehavior.opaque,
                        child: Semantics(
                          button: true,
                          label: 'See all: $title',
                          excludeSemantics: true,
                          child: const Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 14,
                            ),
                            child: Text(
                              'See all',
                              style: AppText.sectionAction,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 2),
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
    // On a desktop, rows side by side.
    final columns = desktopColumns(context, minWidth: 420);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
      child: columns > 1
          ? ColumnRows(columns: columns, divided: true, children: children)
          : Column(
              children: [
                for (var i = 0; i < children.length; i++) ...[
                  if (i > 0)
                    Divider(height: 1, thickness: 1, color: AppColors.line),
                  children[i],
                ],
              ],
            ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty(this.title, [this.body]);

  final String title;
  final String? body;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 40, AppSpace.gutter, 0),
    child: Column(
      children: [
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
        if (body != null) ...[
          const SizedBox(height: 6),
          Text(body!, textAlign: TextAlign.center, style: AppText.meta),
        ],
      ],
    ),
  );
}

/// Event tickets, side by side on a desktop.
Widget _tickets(BuildContext context, List<AppEvent> events) {
  final columns = desktopColumns(context, minWidth: 440);
  if (columns > 1) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: ColumnRows(
        columns: columns,
        gap: 14,
        runGap: 14,
        children: [for (final e in events) EventTicket(event: e)],
      ),
    );
  }
  return Column(
    children: [
      for (final e in events) ...[
        EventTicket(event: e),
        const SizedBox(height: 10),
      ],
    ],
  );
}

/// "Show 4 people" with the draft facets applied.
String _show(
  WidgetRef ref,
  Map<String, String> draft,
  String noun,
  int Function(DiscoverData d) count,
) {
  final d = ref.read(discoverDataProvider);
  final n = count(DiscoverData(d.c, d.query, draft));
  return 'Show $n $noun';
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
      return _Empty(
        'Nothing for "${d.query.trim()}"',
        'Try a name, a craft like colourist, a city or a film title.',
      );
    }

    // `.dall` puts 28 between sections.
    final sections = <Widget>[
      if (people.isNotEmpty)
        _Section(
          title: 'People',
          onSeeAll: () => go(DiscoverView.people),
          child: Rail(
            itemWidth: 160,
            height: PersonCard.railHeight(context),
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
            height: 262 * textGrow(context),
            children: [for (final p in projects) RailProject(project: p)],
          ),
        ),
      if (events.isNotEmpty)
        _Section(
          title: 'Events',
          onSeeAll: () => go(DiscoverView.events),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
            child: Column(children: [_tickets(context, events)]),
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
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, w) in sections.indexed) ...[
          if (i > 0) const SizedBox(height: 28),
          w,
        ],
      ],
    );
  }
}

class PostsView extends ConsumerWidget {
  const PostsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final two = ref.watch(discoverDataProvider).postColumns;
    // On a desktop, the same order dealt across more columns.
    final n = desktopColumns(context, minWidth: 240);
    final cols = n <= 2
        ? two
        : () {
            final order = [
              for (
                var i = 0;
                i < two.map((c) => c.length).fold(0, math.max);
                i++
              )
                for (final c in two)
                  if (i < c.length) c[i],
            ];
            return [
              for (var k = 0; k < n; k++)
                [
                  for (final (i, p) in order.indexed)
                    if (i % n == k) p,
                ],
            ];
          }();
    final craft = ref.watch(discoverFacetsProvider)['posts.craft'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilterBar(
          facets: [
            Facet(
              'posts.craft',
              'Any craft',
              craftLabels,
              title: 'Craft',
              groups: craftGroups,
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (cols.every((c) => c.isEmpty))
          _Empty(
            craft == null
                ? 'No posts yet'
                : 'No posts in ${craftLabels[craft]!.toLowerCase()} yet',
          )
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
                      // Every tile the full width of its column.
                      crossAxisAlignment: CrossAxisAlignment.stretch,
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
    final d = ref.watch(discoverDataProvider);
    final facets = ref.watch(discoverFacetsProvider);
    final houses = facets['people.view'] == 'houses';
    final people = d.people;
    final orgs = d.houses;
    final city = d.c.viewer.city;
    final filtered = facets.keys.any((k) => k.startsWith('people.'));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!houses)
          FilterBar(
            facets: [
              if (d.forHouse && d.houseRoles.isNotEmpty)
                Facet(
                  'people.role',
                  'Any role',
                  {
                    'our-roles': 'All our roles',
                    for (final r in d.houseRoles)
                      r.id: '${r.role} · ${r.project}',
                  },
                  title: 'People for a role',
                  chipLabels: {
                    'our-roles': 'Our roles',
                    for (final r in d.houseRoles) r.id: r.role,
                  },
                )
              else
                Facet(
                  'people.craft',
                  'Any craft',
                  craftLabels,
                  title: 'Craft',
                  groups: craftGroups,
                ),
            ],
            toggles: const [Toggle('people.open', 'Open to work')],
            more: MoreFilters(
              title: 'Filter people',
              tiles: [
                FilterTile('people.near', 'In $city', LucideIcons.mapPin),
                const FilterTile(
                  'people.verified',
                  'Verified credits',
                  LucideIcons.badgeCheck,
                ),
                const FilterTile(
                  'people.travel',
                  'Open to travel',
                  LucideIcons.plane,
                ),
              ],
              chips: [
                const FilterChips('Experience', 'people.exp', experienceBands),
                FilterChips('Works in', 'people.lang', {
                  '': 'Any',
                  for (final l in workLanguages) l: l,
                }),
              ],
              showLabel: (ref, draft) =>
                  _show(ref, draft, 'people', (d) => d.people.length),
            ),
          ),
        const SizedBox(height: 10),
        // `.fbar-count`: as tall as the 32px "Production houses" link.
        Container(
          constraints: const BoxConstraints(minHeight: 32),
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  houses
                      ? '${orgs.length} production ${orgs.length == 1 ? 'house' : 'houses'}'
                      : '${people.length} ${people.length == 1 ? 'person' : 'people'}',
                  style: TextStyle(fontSize: 13, color: AppColors.text2),
                ),
              ),
              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: TapDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => ref
                      .read(discoverFacetsProvider.notifier)
                      .set('people.view', houses ? null : 'houses'),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        houses ? 'People' : 'Production houses',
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
                ),
              ),
            ],
          ),
        ),
        if (houses)
          _Divided([for (final o in orgs) _HouseRow(org: o)])
        else if (people.isEmpty)
          _Empty('No one matches', filtered ? 'Try removing a filter.' : null)
        else
          _Divided([
            for (final p in people)
              PersonListRow(person: p, forRole: d.matchedRoles[p.id]?.role),
          ]),
      ],
    );
  }
}

/// A production house in the People list (`.prow`).
class _HouseRow extends StatelessWidget {
  const _HouseRow({required this.org});

  final Org org;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      scale: 0.985,
      onTap: () => context.push(Paths.org(org.id)),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            OrgMark(org.initials, logo: org.logo, size: 48),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          org.name,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (org.verified) ...[
                        const SizedBox(width: 4),
                        const VerifiedBadge(size: 13),
                      ],
                    ],
                  ),
                  Text('Production house · ${org.city}', style: AppText.meta),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class OpportunitiesView extends ConsumerWidget {
  const OpportunitiesView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final opps = ref.watch(discoverDataProvider).opportunities;
    final query = ref.watch(discoverQueryProvider).trim();
    final filtered = ref
        .watch(discoverFacetsProvider)
        .keys
        .any((k) => k.startsWith('opps.'));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilterBar(
          facets: [
            Facet('opps.type', 'All types', {
              OpportunityKind.crew.name: 'Crew jobs',
              OpportunityKind.casting.name: 'Casting',
              OpportunityKind.collab.name: 'Collaborations',
            }, title: 'Type'),
          ],
          toggles: const [Toggle('opps.mine', 'My crafts')],
          more: MoreFilters(
            title: 'Filters',
            tiles: const [
              FilterTile('opps.paid', 'Paid', LucideIcons.indianRupee),
              FilterTile(
                'opps.verified',
                'Verified productions',
                LucideIcons.badgeCheck,
              ),
              FilterTile('opps.travel', 'Travel covered', LucideIcons.plane),
              FilterTile('opps.near', 'Near me', LucideIcons.mapPin),
            ],
            showLabel: (ref, draft) => _show(
              ref,
              draft,
              'opportunities',
              (d) => d.opportunities.length,
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (opps.isEmpty)
          // Nothing searched or filtered: there simply are none open.
          query.isEmpty && !filtered
              ? const _Empty(
                  'No open roles right now',
                  'New roles and collaborations show up here as they are posted.',
                )
              : _Empty(
                  'No opportunities match',
                  query.isEmpty
                      ? 'Try removing a filter.'
                      : 'Nothing for "$query".',
                )
        else
          _Divided([for (final o in opps) OpportunityListRow(opportunity: o)]),
      ],
    );
  }
}

class ProjectsView extends ConsumerWidget {
  const ProjectsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final projects = ref.watch(discoverDataProvider).projects;
    final searching =
        ref.watch(discoverQueryProvider).trim().isNotEmpty ||
        ref
            .watch(discoverFacetsProvider)
            .keys
            .any((k) => k.startsWith('projects.'));
    final perRow = Desktop.of(context)
        ? desktopColumns(context, minWidth: 190)
        : 2;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilterBar(
          facets: [
            const Facet(
              'projects.stage',
              'All stages',
              projectStages,
              title: 'Stage',
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (projects.isEmpty)
          searching
              ? const _Empty('No projects match')
              : const _Empty(
                  'No shared projects yet',
                  'Projects show up here once their productions share them.',
                )
        else
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
            child: Padding(
              padding: const EdgeInsets.only(bottom: 24),
              child: ColumnRows(
                columns: perRow,
                gap: 14,
                runGap: 24,
                children: [for (final p in projects) PosterItem(project: p)],
              ),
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
    final d = ref.watch(discoverDataProvider);
    final events = d.events;
    // Cities of upcoming events, whatever the city filter says.
    final cities = {
      for (final e in DiscoverData(d.c, d.query, const {}).events)
        if (e.city.isNotEmpty) e.city,
    }.toList()..sort();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilterBar(
          facets: [
            Facet('events.city', 'Any city', {
              for (final city in cities) city: city,
            }, title: 'City'),
            const Facet('events.when', 'Any time', {
              'week': 'Next 7 days',
              'month': 'Next 30 days',
            }, title: 'When'),
            Facet('events.type', 'All types', {
              for (final t in EventType.values) t.name: t.kindLabel,
            }, title: 'Type'),
          ],
        ),
        const SizedBox(height: 12),
        if (events.isEmpty)
          const _Empty('No events match', 'Try another city or date.')
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.gutter,
              4,
              AppSpace.gutter,
              0,
            ),
            child: Column(children: [_tickets(context, events)]),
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
    // `.fri-card` is a `.csoon-card`: min(76%, 300px) of the scroller.
    final friW =
        ((MediaQuery.sizeOf(context).width - AppSpace.gutter * 2) * 0.76).clamp(
          0.0,
          300.0,
        );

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

    if (fresh.isEmpty && top.isEmpty && recent.isEmpty) {
      return const _Empty('No films match');
    }

    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (fresh.isNotEmpty) ...[
            head('Out this Friday'),
            const SizedBox(height: 8),
            Rail(
              itemWidth: friW,
              height: friW * 4.1 / 3,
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
              child: ColumnRows(
                columns: desktopColumns(context, minWidth: 420),
                gap: 14,
                runGap: 8,
                children: [
                  for (final (i, p) in top.indexed)
                    RankRow(rank: i + 1, project: p),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],
          if (recent.isNotEmpty) ...[
            const SizedBox(height: AppSpace.section),
            head('Recent reviews'),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
              child: ColumnRows(
                columns: desktopColumns(context, minWidth: 420),
                gap: 14,
                children: [
                  for (final (project, review) in recent)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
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
                          age: DiscoverData.reviewAge(
                            review,
                            project.releaseDate,
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
