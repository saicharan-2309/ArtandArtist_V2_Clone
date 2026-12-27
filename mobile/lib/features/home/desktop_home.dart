import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/router/routes.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_photo.dart';
import '../../data/catalog.dart';
import '../../data/ratings.dart';
import '../../data/world.dart';
import '../../shell/create_sheet.dart' show CreateAction;
import '../../shell/desktop.dart';
import '../detail/project_screen.dart' show showRateSheet;
import '../discover/discover_data.dart';
import '../profile/connections_screen.dart';
import 'home_feed.dart';
import 'widgets/feed_post.dart';
import 'widgets/get_started.dart';
import 'widgets/home_cards.dart';
import 'widgets/home_top.dart';
import '../../core/widgets/key_tap.dart';

/// Home on a computer: you on the left; in the middle, a box to post and
/// the feed, with this week's projects, events and films between posts;
/// roles and people on the right.
class DesktopHome extends ConsumerStatefulWidget {
  const DesktopHome({super.key});

  static const leftW = 232.0;
  static const rightW = 312.0;

  @override
  ConsumerState<DesktopHome> createState() => _DesktopHomeState();
}

class _DesktopHomeState extends ConsumerState<DesktopHome> {
  @override
  void initState() {
    super.initState();
    // Sign-in loads only what Home's sections need; the feed's posts too.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!ref.read(worldProvider).pages.containsKey(WorldKind.posts)) {
        ref.read(worldProvider.notifier).more(WorldKind.posts);
      }
    });
  }

  /// Near the foot of the feed, the next page of posts.
  bool _onScroll(ScrollNotification n) {
    if (n.depth == 0 &&
        n.metrics.axis == Axis.vertical &&
        n.metrics.extentAfter < 900) {
      ref.read(worldProvider.notifier).more(WorldKind.posts);
    }
    return false;
  }

  void _discover(DiscoverView v) {
    ref.read(discoverViewProvider.notifier).set(v);
    context.go('/discover');
  }

  @override
  Widget build(BuildContext context) {
    final feed = ref.watch(homeFeedProvider);
    final catalog = ref.watch(catalogProvider);
    final myRatings = ref.watch(myRatingsProvider);
    final media = MediaQuery.of(context);
    // The page spans the window (so a dialog dims all of it); the columns
    // keep to the site's width in the middle.
    final width = math.min(contentWidth, media.size.width - deskGap * 2);
    // Three columns when there's room; otherwise "you" moves to the menu.
    final left = width >= 1080;
    final centreW =
        width -
        DesktopHome.rightW -
        deskGap -
        (left ? DesktopHome.leftW + deskGap : 0);
    final inner = centreW - AppSpace.gutter * 2;
    final posts = catalog.posts;

    Widget section(
      String title,
      Widget child, {
      VoidCallback? onSeeAll,
      String? subtitle,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DeskCard(
        clip: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DeskCardHead(title, subtitle: subtitle, onAction: onSeeAll),
            child,
            const SizedBox(height: 16),
          ],
        ),
      ),
    );

    // This week's projects and events, films and the rest: cards between
    // the posts, so the feed has something even before people post.
    final extras = <Widget>[
      if (feed.week.isNotEmpty)
        section(
          'This week',
          WeekCarousel(
            cards: feed.week,
            onOpen: (c) =>
                context.push(c.event ? Paths.event(c.id) : Paths.project(c.id)),
          ),
          subtitle: 'In ${feed.city} and from people you follow',
        ),
      if (feed.network.isNotEmpty)
        section(
          'From your network',
          Rail(
            itemWidth: (inner * 0.8).clamp(0.0, 340.0),
            height: 370,
            children: [
              for (final card in feed.network)
                NetworkCardView(
                  card: card,
                  onOpen: () => context.push(Paths.network),
                ),
            ],
          ),
          onSeeAll: () => context.push(Paths.network),
        ),
      if (feed.events.isNotEmpty)
        section(
          'Events near you',
          Builder(
            builder: (context) {
              final w = (inner * 0.62).clamp(0.0, 285.0);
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
          onSeeAll: () => _discover(DiscoverView.events),
        ),
      if (feed.films.isNotEmpty)
        section(
          'Film talk',
          Builder(
            builder: (context) {
              final w = (inner * 0.8).clamp(0.0, 350.0);
              return Rail(
                itemWidth: w,
                height: w * 4.2 / 4,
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
                      onRate: (stars) =>
                          showRateSheet(context, f.project.id, stars: stars),
                      onTap: () => context.push(Paths.project(f.project.id)),
                    ),
                ],
              );
            },
          ),
          onSeeAll: () => _discover(DiscoverView.reviews),
        ),
      if (feed.comingSoon.isNotEmpty)
        section(
          'Coming soon',
          Builder(
            builder: (context) {
              final w = (inner * 0.5).clamp(0.0, 240.0);
              return Rail(
                itemWidth: w,
                height: w * 4.1 / 3,
                children: [
                  for (final s in feed.comingSoon)
                    ComingSoonCard(
                      item: s,
                      onTap: () => context.push(Paths.project(s.project.id)),
                    ),
                ],
              );
            },
          ),
        ),
      section(
        'Explore by craft',
        // On a computer there's room for every craft at once: rows of cards
        // that fill the card's real width, wrapping to the next line (no
        // side scroll).
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.gutter,
            2,
            AppSpace.gutter,
            6,
          ),
          child: LayoutBuilder(
            builder: (context, box) {
              const gap = 12.0;
              final room = box.maxWidth;
              final perRow = ((room + gap) / (112 + gap)).floor().clamp(
                1,
                _crafts.length,
              );
              // Whole pixels, so rounding never pushes a card to a new row.
              final w = ((room - gap * (perRow - 1)) / perRow).floorToDouble();
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final (i, (label, object)) in _crafts.indexed)
                    SizedBox(
                      width: w,
                      height: w * 188 / 148,
                      child: CraftCard(
                        label: label,
                        object: object,
                        tone: i,
                        onTap: () => _discover(DiscoverView.posts),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        subtitle: 'Work from people in each craft',
      ),
    ];

    // Posts, with an extra card after every few.
    final stream = <Widget>[];
    var e = 0;
    for (final (i, p) in posts.indexed) {
      if (i > 0 && i % 3 == 0 && e < extras.length) stream.add(extras[e++]);
      stream.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: FeedPostCard(post: p),
        ),
      );
    }
    if (posts.isEmpty) {
      // Before anyone's posted: the sections first, then a word on posts.
      stream.addAll(extras.take(2));
      e = 2.clamp(0, extras.length);
      stream.add(const _NoPosts());
    }
    stream.addAll(extras.skip(e));

    // Each column scrolls on its own, under the pointer: the feed runs on
    // while the side columns stop at their last card.
    Widget column(double w, List<Widget> children, {bool side = true}) {
      Widget list = ListView(
        primary: false,
        padding: const EdgeInsets.symmetric(vertical: deskGap),
        children: children,
      );
      if (side) {
        list = ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
          child: list,
        );
      } else {
        list = NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: list,
        );
      }
      // Tab goes through one column before the next, not across them.
      return FocusTraversalGroup(
        child: SizedBox(
          width: w,
          child: MediaQuery(
            data: media.copyWith(size: Size(w, media.size.height)),
            child: list,
          ),
        ),
      );
    }

    return Center(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (left) ...[
            column(DesktopHome.leftW, const [
              _MeCard(),
              SizedBox(height: 12),
              _Shortcuts(),
            ]),
            const SizedBox(width: deskGap),
          ],
          column(centreW, [const _Composer(), ...stream], side: false),
          const SizedBox(width: deskGap),
          column(DesktopHome.rightW, [
            const _GetStarted(),
            if (feed.opportunities.isNotEmpty) ...[
              DeskCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DeskCardHead(
                      'Roles for you',
                      onAction: () => _discover(DiscoverView.opportunities),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: Column(
                        children: [
                          for (final o in feed.opportunities.take(4)) ...[
                            OpportunityRow(
                              opportunity: o,
                              wrapRole: true,
                              owner: catalog.ownerName(o.orgId ?? o.authorId!),
                              onTap: () =>
                                  context.push(Paths.opportunity(o.id)),
                            ),
                            const SizedBox(height: 8),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (feed.peopleNear.isNotEmpty) ...[
              DeskCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DeskCardHead(
                      'People near you',
                      subtitle: feed.city.isEmpty ? null : 'In ${feed.city}',
                      onAction: () => _discover(DiscoverView.people),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                      child: Column(
                        children: [
                          for (final p in feed.peopleNear.take(5))
                            DeskPersonRow(person: p),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            _Browse(onOpen: _discover),
            const SizedBox(height: 16),
            SiteFooter(router: GoRouter.of(context)),
          ]),
        ],
      ),
    );
  }

  static const _crafts = [
    ('Cinematography', 'lens'),
    ('Editing', 'timeline'),
    ('Sound', 'microphone'),
    ('Production design', 'swatches'),
    ('Lighting', 'lamp'),
    ('Direction', 'clapper'),
    ('Costume', 'hanger'),
  ];
}

/// You: the cover band, your photo, name and craft, and your network.
class _MeCard extends ConsumerWidget {
  const _MeCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(catalogProvider).viewer;
    final n = ref.watch(networkProvider);
    final loaded = ref.watch(followersProvider).hasValue;
    Widget count(String label, int? value, NetworkTab tab) => _Row(
      onTap: () => context.push(Paths.connections(tab.name)),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(fontSize: 13, color: AppColors.text2),
            ),
          ),
          Text(
            value == null ? '–' : '$value',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.text,
            ),
          ),
        ],
      ),
    );
    return DeskCard(
      clip: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 108,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // The cover band, in the logo's colours.
                Container(
                  height: 62,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: AppColors.dark
                          ? const [Color(0xFF2B3742), Color(0xFF5A2E24)]
                          : const [Color(0xFF253745), Color(0xFFB5452F)],
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  top: 24,
                  child: Center(
                    child: _Row(
                      onTap: () => context.go('/profile'),
                      label: 'Your profile',
                      plain: true,
                      child: Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.surface,
                            width: 3,
                          ),
                        ),
                        child: Avatar(
                          me.photo,
                          size: 76,
                          initials: me.initials,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
            child: Column(
              children: [
                Text(
                  me.name,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  [me.role, me.city].where((s) => s.isNotEmpty).join(' · '),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: AppColors.text2),
                ),
                if (me.isAvailable) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.available.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(AppRadii.pill),
                    ),
                    child: Text(
                      'Open to work',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.available,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Divider(height: 1, color: AppColors.line),
          const SizedBox(height: 6),
          count(
            'Followers',
            loaded ? n.followers.length : null,
            NetworkTab.followers,
          ),
          count('Following', n.following.length, NetworkTab.following),
          count(
            'Connections',
            loaded ? n.connections.length : null,
            NetworkTab.connections,
          ),
          const SizedBox(height: 6),
          Divider(height: 1, color: AppColors.line),
          _Row(
            onTap: () => context.push(Paths.editProfile),
            child: Row(
              children: [
                Icon(LucideIcons.pencil, size: 15, color: AppColors.text2),
                const SizedBox(width: 8),
                Text(
                  'Edit profile',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.text,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Saved things, your network and the rest, one click away.
class _Shortcuts extends ConsumerWidget {
  const _Shortcuts();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void discover(DiscoverView v) {
      ref.read(discoverViewProvider.notifier).set(v);
      context.go('/discover');
    }

    Widget item(IconData icon, String label, VoidCallback onTap) => _Row(
      onTap: onTap,
      child: Row(
        children: [
          Icon(icon, size: 17, color: AppColors.text2),
          const SizedBox(width: 10),
          Text(
            label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: AppColors.text,
            ),
          ),
        ],
      ),
    );
    return DeskCard(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          item(LucideIcons.bookmark, 'Saved', () => context.push(Paths.saved)),
          item(
            LucideIcons.activity,
            'Your network',
            () => context.push(Paths.network),
          ),
          item(
            LucideIcons.briefcase,
            'Opportunities',
            () => discover(DiscoverView.opportunities),
          ),
          item(
            LucideIcons.clapperboard,
            'Projects',
            () => discover(DiscoverView.projects),
          ),
          item(
            LucideIcons.calendarDays,
            'Events',
            () => discover(DiscoverView.events),
          ),
          item(
            LucideIcons.star,
            'Film reviews',
            () => discover(DiscoverView.reviews),
          ),
        ],
      ),
    );
  }
}

/// "Start a post", and buttons for the other things to make.
class _Composer extends ConsumerWidget {
  const _Composer();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(catalogProvider).viewer;
    final router = GoRouter.of(context);
    Widget quick(IconData icon, Color tint, String label, CreateAction a) =>
        Expanded(
          child: _Row(
            onTap: () => startCreate(ref, router, a),
            label: label,
            centred: true,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 19, color: tint),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.text2,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DeskCard(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
        child: Column(
          children: [
            Row(
              children: [
                Avatar(me.photo, size: 46, initials: me.initials),
                const SizedBox(width: 10),
                Expanded(
                  child: _Row(
                    onTap: () => startCreate(ref, router, CreateAction.post),
                    label: 'Start a post',
                    plain: true,
                    child: Container(
                      height: 46,
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      alignment: Alignment.centerLeft,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(AppRadii.pill),
                        border: Border.all(color: AppColors.fillStrong),
                      ),
                      child: Text(
                        'Share your work, a still or some news',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                          color: AppColors.text2,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                quick(
                  LucideIcons.image,
                  const Color(0xFF3B82C4),
                  'Photo',
                  CreateAction.post,
                ),
                quick(
                  LucideIcons.userSearch,
                  const Color(0xFFB5452F),
                  'Hire',
                  CreateAction.lookingFor,
                ),
                quick(
                  LucideIcons.calendarDays,
                  const Color(0xFFC08A1E),
                  'Event',
                  CreateAction.event,
                ),
                quick(
                  LucideIcons.clapperboard,
                  const Color(0xFF2F8F5B),
                  'Project',
                  CreateAction.project,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The set-up checklist, as a card (it hides itself once all is done).
class _GetStarted extends StatelessWidget {
  const _GetStarted();

  @override
  Widget build(BuildContext context) => const GetStartedCard();
}

/// Everything there is to find, by kind.
class _Browse extends StatelessWidget {
  const _Browse({required this.onOpen});

  final ValueChanged<DiscoverView> onOpen;

  @override
  Widget build(BuildContext context) {
    const kinds = [
      DiscoverView.opportunities,
      DiscoverView.people,
      DiscoverView.projects,
      DiscoverView.events,
      DiscoverView.reviews,
      DiscoverView.posts,
    ];
    return DeskCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const DeskCardHead('Browse'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final v in kinds)
                  _Row(
                    onTap: () => onOpen(v),
                    label: v.label,
                    plain: true,
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(6, 5, 12, 5),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(AppRadii.pill),
                        border: Border.all(color: AppColors.fillStrong),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Image.asset(
                            Media.asset(v.icon),
                            width: 22,
                            height: 22,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            v.label,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppColors.text,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Before anyone has posted.
class _NoPosts extends StatelessWidget {
  const _NoPosts();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DeskCard(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
        child: Column(
          children: [
            Icon(LucideIcons.newspaper, size: 30, color: AppColors.text3),
            const SizedBox(height: 10),
            Text(
              'Your feed fills up as people post',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.text,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Follow people in your craft, or be the first to share your work.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: AppColors.text2),
            ),
          ],
        ),
      ),
    );
  }
}

/// A clickable row in a card, shaded while pointed at.
class _Row extends StatefulWidget {
  const _Row({
    required this.child,
    required this.onTap,
    this.label,
    this.plain = false,
    this.centred = false,
  });

  final Widget child;
  final VoidCallback onTap;
  final String? label;

  /// No padding or shade of its own (it's a whole box already).
  final bool plain;
  final bool centred;

  @override
  State<_Row> createState() => _RowState();
}

class _RowState extends State<_Row> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    Widget child = widget.child;
    if (!widget.plain) {
      child = AnimatedContainer(
        duration: const Duration(milliseconds: 100),
        height: widget.centred ? 42 : null,
        padding: widget.centred
            ? null
            : const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: _hover ? AppColors.fill : Colors.transparent,
          borderRadius: widget.centred ? BorderRadius.circular(8) : null,
        ),
        child: child,
      );
    } else {
      child = AnimatedOpacity(
        duration: const Duration(milliseconds: 100),
        opacity: _hover ? 0.85 : 1,
        child: child,
      );
    }
    return Semantics(
      button: true,
      label: widget.label,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: TapDetector(
          onTap: widget.onTap,
          behavior: HitTestBehavior.opaque,
          child: child,
        ),
      ),
    );
  }
}
