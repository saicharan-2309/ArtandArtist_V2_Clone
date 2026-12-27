import '../../core/theme/text_fit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/routes.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/section_head.dart';
import '../../data/catalog.dart';
import '../../data/house.dart';
import '../house/house_home.dart';
import '../../data/ratings.dart';
import '../../shell/glass_tab_bar.dart';
import '../detail/project_screen.dart';
import '../discover/discover_data.dart';
import '../notifications/notifications_data.dart';
import '../notifications/notifications_sheet.dart';
import '../../shell/desktop.dart' show Desktop, DeskCard, contentWidth, deskGap;
import 'desktop_home.dart';
import '../discover/widgets/discover_tiles.dart' show PersonListRow;
import 'home_feed.dart';
import 'widgets/home_cards.dart';
import 'widgets/get_started.dart';
import 'widgets/home_top.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  static const _crafts = [
    ('Cinematography', 'lens'),
    ('Editing', 'timeline'),
    ('Sound', 'microphone'),
    ('Production design', 'swatches'),
    ('Lighting', 'lamp'),
    ('Direction', 'clapper'),
    ('Costume', 'hanger'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Acting for a house, Home is the house's desk.
    final acting = ref.watch(actingProvider);
    // On a computer: columns of cards (a house's desk in one card).
    if (Desktop.of(context)) {
      if (acting == 'self') return const DesktopHome();
      final width = MediaQuery.sizeOf(context).width - deskGap * 2;
      return Center(
        child: SizedBox(
          width: width < contentWidth ? width : contentWidth,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: deskGap),
            child: DeskCard(clip: true, child: HouseHome(acting)),
          ),
        ),
      );
    }
    if (acting != 'self') return HouseHome(acting);
    final feed = ref.watch(homeFeedProvider);
    final catalog = ref.watch(catalogProvider);
    final myRatings = ref.watch(myRatingsProvider);
    final insets = MediaQuery.paddingOf(context);
    // On a desktop the page is wide: the feed keeps a readable column and
    // roles and people sit in a column on the right.
    final desk = Desktop.of(context);
    final pageW = MediaQuery.sizeOf(context).width;
    const sideW = 380.0;
    final mainW = desk ? pageW - sideW - 1 : pageW;
    // Rail cards are a share of the scroller's inner width, as in the
    // prototype's `flex: 0 0 min(88%, 340px)` and friends.
    final inner = mainW - AppSpace.gutter * 2;
    final netW = (inner * 0.88).clamp(0.0, 340.0);
    final soonW = (inner * 0.76).clamp(0.0, 300.0);
    final filmW = (inner * 0.88).clamp(0.0, 350.0);

    Widget section(
      String title,
      Widget child, {
      VoidCallback? onSeeAll,
      double top = AppSpace.section,
      bool show = true,
    }) => !show
        ? const SizedBox.shrink()
        : Padding(
            padding: EdgeInsets.only(top: top),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SectionHead(title, onSeeAll: onSeeAll),
                const SizedBox(height: 12),
                child,
              ],
            ),
          );

    void discover(DiscoverView v) {
      ref.read(discoverViewProvider.notifier).set(v);
      context.go('/discover');
    }

    void openWeek(WeekCard c) =>
        context.push(c.event ? Paths.event(c.id) : Paths.project(c.id));

    return ColoredBox(
      color: AppColors.bg,
      child: SingleChildScrollView(
        padding: EdgeInsets.only(
          top: insets.top,
          bottom: GlassTabBar.clearance + insets.bottom,
        ),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            // Soft grey wash behind the top of the page (`.screen.dh--next`).
            Positioned(
              top: -insets.top,
              left: 0,
              right: 0,
              height: 620,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0, 0.38, 0.7, 1],
                    colors: AppColors.dark
                        ? const [
                            Color(0xFF232327),
                            Color(0xFF1C1C1F),
                            Color(0xFF141416),
                            Color(0x000F0F11),
                          ]
                        : const [
                            Color(0xFFDCDCE0),
                            Color(0xFFE6E6EA),
                            Color(0xFFEEEEF1),
                            Color(0x00F3F3F5),
                          ],
                  ),
                ),
              ),
            ),
            _layout(
              context,
              desk: desk,
              mainW: mainW,
              sideW: sideW,
              header: HomeHeader(
                city: feed.city,
                unread: ref.watch(unreadNotificationsProvider),
                onBell: () => showNotificationsSheet(context),
              ),
              side: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(
                    AppSpace.gutter,
                    18,
                    AppSpace.gutter,
                    0,
                  ),
                  child: GetStartedCard(),
                ),
                if (feed.opportunities.isNotEmpty)
                  section(
                    'Opportunities for you',
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpace.gutter,
                      ),
                      child: Column(
                        children: [
                          for (final o in feed.opportunities) ...[
                            OpportunityRow(
                              opportunity: o,
                              owner: catalog.ownerName(o.orgId ?? o.authorId!),
                              onTap: () =>
                                  context.push(Paths.opportunity(o.id)),
                            ),
                            const SizedBox(height: 8),
                          ],
                        ],
                      ),
                    ),
                    onSeeAll: () => discover(DiscoverView.opportunities),
                    top: 18,
                  ),
                if (feed.peopleNear.isNotEmpty)
                  section(
                    'People near you',
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpace.gutter,
                      ),
                      child: Column(
                        children: [
                          for (final p in feed.peopleNear.take(6))
                            PersonListRow(person: p),
                        ],
                      ),
                    ),
                    onSeeAll: () => discover(DiscoverView.people),
                  ),
              ],
              body: [
                HomeTiles(
                  onOpen: (k) => discover(switch (k) {
                    'roles' => DiscoverView.opportunities,
                    'people' => DiscoverView.people,
                    'projects' => DiscoverView.projects,
                    'events' => DiscoverView.events,
                    _ => DiscoverView.reviews,
                  }),
                ),
                const ContinueStrip(),
                section(
                  'This week',
                  WeekCarousel(cards: feed.week, onOpen: openWeek),
                  top: 18,
                  show: feed.week.isNotEmpty,
                ),
                if (!desk && feed.opportunities.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpace.section),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SectionHead(
                          'Opportunities for you',
                          onSeeAll: () => discover(DiscoverView.opportunities),
                        ),
                        const SizedBox(height: 12),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpace.gutter,
                          ),
                          child: Column(
                            children: [
                              for (final o in feed.opportunities) ...[
                                OpportunityRow(
                                  opportunity: o,
                                  owner: catalog.ownerName(
                                    o.orgId ?? o.authorId!,
                                  ),
                                  onTap: () =>
                                      context.push(Paths.opportunity(o.id)),
                                ),
                                if (o != feed.opportunities.last)
                                  const SizedBox(height: 8),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                section(
                  'Explore by craft',
                  Rail(
                    itemWidth: 148,
                    height: 188,
                    children: [
                      for (final (i, (label, object)) in _crafts.indexed)
                        CraftCard(
                          label: label,
                          object: object,
                          tone: i,
                          onTap: () => discover(DiscoverView.posts),
                        ),
                    ],
                  ),
                ),
                section(
                  'From your network',
                  Rail(
                    itemWidth: netW,
                    // A little taller on the narrowest phones, where the text
                    // wraps onto more lines.
                    height: (netW < 260 ? 394 : 370) * textGrow(context),
                    children: [
                      for (final card in feed.network)
                        NetworkCardView(
                          card: card,
                          onOpen: () => context.push(Paths.network),
                        ),
                    ],
                  ),
                  onSeeAll: () => context.push(Paths.network),
                  show: feed.network.isNotEmpty,
                ),
                section(
                  'Coming soon',
                  CentredRail(
                    itemWidth: soonW,
                    height: soonW * 4.1 / 3,
                    count: feed.comingSoon.length,
                    itemBuilder: (context, i) => ComingSoonCard(
                      item: feed.comingSoon[i],
                      onTap: () => context.push(
                        Paths.project(feed.comingSoon[i].project.id),
                      ),
                    ),
                  ),
                  show: feed.comingSoon.isNotEmpty,
                ),
                section(
                  'Events near you',
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final w =
                          ((constraints.maxWidth - AppSpace.gutter * 2) * 0.78)
                              .clamp(0.0, 285.0);
                      return Rail(
                        itemWidth: w,
                        height: w * 3 / 4 + 146,
                        gap: 14,
                        padding: const EdgeInsets.fromLTRB(
                          AppSpace.gutter,
                          0,
                          AppSpace.gutter,
                          3,
                        ),
                        children: [
                          for (final e in feed.events)
                            EventCard(
                              event: e,
                              onTap: () => context.push(Paths.event(e.id)),
                            ),
                        ],
                      );
                    },
                  ),
                  onSeeAll: () => discover(DiscoverView.events),
                  show: feed.events.isNotEmpty,
                ),
                section(
                  'Film talk',
                  Rail(
                    itemWidth: filmW,
                    height: filmW * 4.2 / 4,
                    children: [
                      for (final f in feed.films)
                        FilmTalkCard(
                          film: myRatings.containsKey(f.project.id)
                              ? FilmTalk(
                                  project: f.project,
                                  rating: f.rating,
                                  count: f.count,
                                  quote: f.quote,
                                  myStars: myRatings[f.project.id],
                                )
                              : f,
                          quoteBy: catalog.person(f.quote.personId),
                          onRate: (stars) => showRateSheet(
                            context,
                            f.project.id,
                            stars: stars,
                          ),
                          onTap: () =>
                              context.push(Paths.project(f.project.id)),
                        ),
                    ],
                  ),
                  onSeeAll: () => discover(DiscoverView.reviews),
                  show: feed.films.isNotEmpty,
                ),
                section(
                  'People near you',
                  Rail(
                    itemWidth: 160,
                    height: PersonCard.railHeight(context),
                    padding: const EdgeInsets.fromLTRB(
                      AppSpace.gutter,
                      4,
                      AppSpace.gutter,
                      6,
                    ),
                    children: [
                      for (final p in feed.peopleNear)
                        PersonCard(
                          person: p,
                          onTap: () => context.push(Paths.person(p.id)),
                        ),
                    ],
                  ),
                  onSeeAll: () => discover(DiscoverView.people),
                  show: !desk && feed.peopleNear.isNotEmpty,
                ),
                KeepExploring(
                  onOpen: (c) => discover(switch (c) {
                    'Events' => DiscoverView.events,
                    'Projects' => DiscoverView.projects,
                    'People' => DiscoverView.people,
                    _ => DiscoverView.opportunities,
                  }),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// The header, then the feed; on a desktop the feed and the side column
  /// side by side, each told its own width.
  static Widget _layout(
    BuildContext context, {
    required bool desk,
    required double mainW,
    required double sideW,
    required Widget header,
    required List<Widget> body,
    required List<Widget> side,
  }) {
    if (!desk) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [header, ...body],
      );
    }
    final media = MediaQuery.of(context);
    Widget sized(double w, Widget child) => SizedBox(
      width: w,
      child: MediaQuery(
        data: media.copyWith(size: Size(w, media.size.height)),
        child: child,
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            sized(
              mainW,
              // Rails scroll past their edge; not into the side column.
              ClipRect(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: body,
                ),
              ),
            ),
            const SizedBox(width: 1),
            sized(
              sideW,
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: side,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
