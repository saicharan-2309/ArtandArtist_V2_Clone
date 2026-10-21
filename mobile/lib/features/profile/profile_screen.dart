import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/format.dart';
import '../../core/router/routes.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/media_viewer.dart';
import '../../core/widgets/nav_bar.dart';
import '../../data/catalog.dart';
import '../../data/models.dart';
import '../../data/profiles.dart';
import '../../data/saved.dart';
import '../../data/sample_data.dart';
import '../../shell/glass_tab_bar.dart';
import '../discover/discover_data.dart';
import '../discover/widgets/discover_tiles.dart';
import '../inbox/inbox_data.dart';
import '../shared/report_sheet.dart';
import '../../data/house.dart';
import '../house/identity_sheet.dart';
import 'edit_work_page.dart';
import 'profile_fields.dart';
import 'org_screen.dart';
import 'profile_data.dart';
import 'profile_sheets.dart';
import 'widgets/profile_widgets.dart';

/// The viewer's own profile (Profile tab).
class MyProfileScreen extends ConsumerWidget {
  const MyProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final acting = ref.watch(actingProvider);
    if (acting != 'self') {
      return OrgScreen(acting, manage: true, key: ValueKey(acting));
    }
    return ProfileView(ref.watch(catalogProvider).viewer.id, isTab: true);
  }
}

/// Someone else's profile, pushed over the tabs.
class PersonScreen extends ConsumerWidget {
  const PersonScreen(this.id, {super.key});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ProfileView(id);
}

class ProfileView extends ConsumerStatefulWidget {
  const ProfileView(this.id, {this.isTab = false, super.key});

  final String id;
  final bool isTab;

  @override
  ConsumerState<ProfileView> createState() => _ProfileViewState();
}

class _ProfileViewState extends ConsumerState<ProfileView> {
  final _scroll = ScrollController();
  bool _compact = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      final h = MediaQuery.sizeOf(context).height;
      final c = _scroll.offset > h - 160;
      if (c != _compact) setState(() => _compact = c);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  bool get _self => widget.id == ref.read(catalogProvider).viewer.id;

  @override
  Widget build(BuildContext context) {
    final p = ref.watch(profilePersonProvider(widget.id));
    final media = MediaQuery.of(context);
    final heroH = media.size.height - 64;
    final blocked = ref.watch(blockedProvider).contains(widget.id);
    final hero = _self
        ? resolveCover(
            ref.watch(viewerEditProfileProvider).cover,
            person: p,
            portfolio: ref.watch(portfolioProvider(widget.id)),
            reel: ref.watch(profileExtraProvider(widget.id)).reel,
            catalog: ref.watch(catalogProvider),
          )
        : (p.photo, const Alignment(0, -0.5));

    final trailing = <Widget>[
      if (!_self)
        FloatBtn(
          LucideIcons.share,
          label: 'Share',
          onTap: () => showShareSheet(
            context,
            ref,
            label: p.name,
            path: Paths.person(p.id),
          ),
        ),
      if (_self) ...[
        FloatBtn(
          LucideIcons.share,
          label: 'Share your profile',
          onTap: () => showShareSheet(
            context,
            ref,
            label: p.name,
            path: Paths.person(p.id),
          ),
        ),
        const SizedBox(width: 6),
        FloatBtn(
          LucideIcons.settings,
          label: 'Settings',
          onTap: () => context.push(Paths.settings()),
        ),
      ] else ...[
        const SizedBox(width: 6),
        FloatBtn(
          LucideIcons.ellipsis,
          label: 'More options',
          onTap: () => showPartyMoreSheet(context, ref, id: p.id),
        ),
      ],
    ];

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: Stack(
        children: [
          CustomScrollView(
            controller: _scroll,
            slivers: [
              SliverToBoxAdapter(
                child: Stack(
                  children: [
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: ProfileHero(
                        media: hero.$1,
                        height: heroH,
                        alignment: hero.$2,
                        child: _identity(p),
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.only(top: heroH - 22),
                      child: ProfilePanel(
                        bottom: widget.isTab
                            ? GlassTabBar.clearance + media.padding.bottom
                            : 40 + media.padding.bottom,
                        children: blocked
                            ? [_BlockedNotice(id: p.id, name: p.name)]
                            : _sections(p),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          // Floating buttons over the photo.
          if (!_compact)
            Positioned(
              top: media.padding.top + 6,
              left: 16,
              right: 16,
              child: Row(
                children: [
                  if (!widget.isTab)
                    FloatBtn(
                      LucideIcons.chevronLeft,
                      label: 'Back',
                      onTap: () => context.pop(),
                    ),
                  const Spacer(),
                  ...trailing,
                ],
              ),
            ),
          // Compact bar once the hero scrolls away.
          IgnorePointer(
            ignoring: !_compact,
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 160),
              opacity: _compact ? 1 : 0,
              child: Container(
                padding: EdgeInsets.only(top: media.padding.top),
                decoration: BoxDecoration(
                  color: AppColors.bg,
                  border: Border(bottom: BorderSide(color: AppColors.line)),
                ),
                child: SizedBox(
                  height: 52,
                  child: Row(
                    children: [
                      if (!widget.isTab)
                        const Padding(
                          padding: EdgeInsets.only(left: 8),
                          child: BackBtn(),
                        )
                      else
                        const SizedBox(width: 16),
                      Expanded(
                        child: Text(
                          p.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (_self)
                        IconBtn(
                          LucideIcons.settings,
                          label: 'Settings',
                          onTap: () => context.push(Paths.settings()),
                        )
                      else
                        IconBtn(
                          LucideIcons.ellipsis,
                          label: 'More options',
                          onTap: () =>
                              showPartyMoreSheet(context, ref, id: p.id),
                        ),
                      const SizedBox(width: 8),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _identity(Person p) {
    final credits = ref.watch(profileCreditsProvider(p.id)).length;
    final avail = ref.watch(availabilityProvider);
    final following = ref.watch(followingProvider).contains(p.id);

    String? availText;
    if (_self) {
      availText = avail.open
          ? avail.from == null
                ? 'Open to work'
                : 'Open to work from ${Fmt.date(avail.from!)}'
          : null;
    } else if (p.isAvailable) {
      availText = p.availableFrom == null || p.availableFrom == 'Now'
          ? 'Open to work'
          : 'Open to work from ${p.availableFrom}';
    }

    final hasHouse = _self && ref.watch(membershipsProvider).isNotEmpty;
    return HeroIdentity(
      name: p.name,
      onSwitch: hasHouse ? () => showIdentitySheet(context) : null,
      verified: p.id == Sample.viewerId || p.verified,
      lines: [
        p.role,
        [
          p.city,
          if (p.languages.isNotEmpty) p.languages.join(', '),
        ].join(' · '),
      ],
      stats: [
        if (credits > 0) '$credits verified credit${credits == 1 ? '' : 's'}',
        '${p.years} years active',
      ].join(' · '),
      pill: _self
          ? AvailablePill(
              availText ?? 'Not open to work',
              onEdit: () => showAvailabilitySheet(context),
            )
          : availText == null
          ? null
          : AvailablePill(availText),
      actions: _self
          ? SizedBox(
              width: 220,
              child: HeroButton(
                'Edit profile',
                onTap: () => context.push(Paths.editProfile),
              ),
            )
          : Row(
              children: [
                Expanded(
                  child: HeroButton(
                    following ? 'Following' : 'Follow',
                    solid: !following,
                    icon: following ? LucideIcons.check : null,
                    onTap: () =>
                        ref.read(followingProvider.notifier).toggle(p.id),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: HeroButton(
                    'Message',
                    solid: false,
                    onTap: () => _message(p),
                  ),
                ),
              ],
            ),
    );
  }

  void _message(Person p) {
    final id = ref
        .read(conversationsProvider.notifier)
        .start(
          p.id,
          const ThreadContext(
            ThreadKind.direct,
            'Direct',
            'Direct message',
            refId: 'direct',
          ),
        );
    context.push(Paths.conversation(id));
  }

  List<Widget> _sections(Person p) {
    final c = ref.watch(catalogProvider);
    final extra = ref.watch(profileExtraProvider(p.id));
    final portfolio = ref.watch(portfolioProvider(p.id));
    final credits = ref.watch(profileCreditsProvider(p.id));
    final bio = ref.watch(bioProvider(p.id));
    final independent = c.projects
        .where((x) => x.ownerId == p.id && x.orgIds.isEmpty && x.shared)
        .toList();
    // Your own projects not shared yet: private, listed with "Projects
    // you're on".
    final unshared = _self
        ? c.projects
              .where((x) => x.ownerId == p.id && x.orgIds.isEmpty && !x.shared)
              .toList()
        : const <Project>[];
    final reviews = reviewsBy(p.id);
    final now = DateTime.now();
    bool live(AppEvent e) => !e.cancelled && !e.closed && e.start.isAfter(now);
    final speaking = c.events
        .where((e) => e.speakerIds.contains(p.id) && live(e))
        .toList();
    final hosting = c.events.where((e) => e.hostId == p.id && live(e)).toList();
    // Your own events that are no longer public: closed or cancelled.
    final managing = _self
        ? c.events
              .where(
                (e) =>
                    e.hostId == p.id &&
                    !live(e) &&
                    e.start.isAfter(now.subtract(const Duration(days: 1))),
              )
              .toList()
        : const <AppEvent>[];
    Widget eventList(String title, List<AppEvent> list) => PSection(
      title: title,
      child: Column(
        children: [
          for (final e in list)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: EventTicket(
                event: e,
                onTap: () => context.push(Paths.event(e.id)),
              ),
            ),
        ],
      ),
    );
    final collabs = c.opportunities.where((o) => o.authorId == p.id).toList();
    final posts = c.posts.where((x) => x.authorId == p.id).toList();
    final pending = ref.watch(pendingCreditsProvider);
    final avail = ref.watch(availabilityProvider);
    final savedCount = ref.watch(savedProvider).length;

    void openWork(int i) => openMediaViewer(
      context,
      items: [for (final w in portfolio) w.media],
      captions: [for (final w in portfolio) w.caption],
      index: i,
    );

    return [
      if (_self && pending.isNotEmpty) const PendingCreditCard(),
      if (extra.reel != null)
        PSection(
          title: 'Showreel',
          top: _self && pending.isNotEmpty ? 28 : 0,
          child: ReelCard(extra.reel!),
        ),
      if (portfolio.isNotEmpty)
        PSection(
          title: 'Selected work',
          top: extra.reel == null && !(_self && pending.isNotEmpty) ? 0 : 32,
          onSeeAll: () => openWork(0),
          child: WorkBento(items: portfolio, onOpen: openWork),
        ),
      if (credits.isNotEmpty)
        PSection(
          title: 'Verified credits · ${credits.length}',
          onSeeAll: credits.length > 1
              ? () => context.push(Paths.credits(p.id))
              : null,
          child: CreditShelf(personId: p.id),
        ),
      if (independent.isNotEmpty)
        PSection(
          title: 'Independent projects',
          subtitle: _self
              ? "Shared by you. Roles on independent work aren't verified yet."
              : "Shared by ${p.name.split(' ').first}. Roles on independent work aren't verified yet.",
          child: Column(
            children: [
              for (final (i, x) in independent.indexed) ...[
                if (i > 0) Divider(height: 1, color: AppColors.line),
                ThumbRow(
                  media: x.media,
                  title: x.title,
                  lines: ['${x.format} · ${x.year}', x.logline],
                  onTap: () => context.push(Paths.project(x.id)),
                ),
              ],
            ],
          ),
        ),
      if (bio != null)
        PSection(
          title: 'About',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AboutText(bio),
              if (p.gear != null)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Row(
                    children: [
                      const Icon(LucideIcons.camera, size: 20),
                      const SizedBox(width: 18),
                      Expanded(
                        child: Text(
                          p.gear!,
                          style: const TextStyle(fontSize: 17),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      if (extra.skills.isNotEmpty)
        PSection(title: 'Skills', child: SkillChips(extra.skills)),
      if (extra.details.isNotEmpty)
        PSection(
          title: 'Professional details',
          child: Column(
            children: [for (final d in extra.details) DetailPair(d)],
          ),
        ),
      if (extra.workLinks.isNotEmpty || extra.links.isNotEmpty)
        PSection(
          title: 'Featured work and links',
          child: LinksBlock(work: extra.workLinks, links: extra.links),
        ),
      if (_self)
        PSection(
          title: 'Work preferences',
          action: ('Edit', () => showAvailabilitySheet(context)),
          child: Column(
            children: [
              if (!avail.open)
                const DetailPair(
                  Detail(
                    LucideIcons.calendar,
                    'Professional availability',
                    'Not taking work',
                  ),
                ),
              DetailPair(
                Detail(
                  LucideIcons.mapPin,
                  'Where',
                  avail.where.split(' · ').first,
                ),
              ),
              DetailPair(
                Detail(
                  LucideIcons.plane,
                  'Travel',
                  avail.where.contains('travel')
                      ? 'Open to travel'
                      : 'Local only',
                ),
              ),
            ],
          ),
        ),
      if (posts.isNotEmpty)
        PSection(
          title: 'Posts · ${posts.length}',
          child: PostGrid(posts: posts),
        ),
      if (reviews.isNotEmpty)
        PSection(
          title: 'Film reviews · ${reviews.length}',
          onSeeAll: reviews.length > 1
              ? () => context.push('/person/${p.id}/reviews')
              : null,
          child: reviews.length == 1
              ? ProfileReviewCard(
                  projectId: reviews.first.$1,
                  review: reviews.first.$2,
                  width: double.infinity,
                )
              : SizedBox(
                  height: 140,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    clipBehavior: Clip.none,
                    itemCount: reviews.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 12),
                    itemBuilder: (_, i) => ProfileReviewCard(
                      projectId: reviews[i].$1,
                      review: reviews[i].$2,
                    ),
                  ),
                ),
        ),
      if (hosting.isNotEmpty) eventList('Hosting', hosting),
      if (speaking.isNotEmpty) eventList('Speaking at', speaking),
      if (collabs.isNotEmpty)
        PSection(
          title: 'Collaborations',
          child: Column(
            children: [
              for (final (i, o) in collabs.indexed) ...[
                if (i > 0) Divider(height: 1, color: AppColors.line),
                OpportunityListRow(
                  opportunity: o,
                  onTap: () => context.push(Paths.opportunity(o.id)),
                ),
              ],
            ],
          ),
        ),
      if (_self) ...[
        if (credits.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 28),
            child: Text(
              'Verified credits come from productions. You can accept or dispute a credit issued to you; you cannot create your own.',
              style: AppText.meta,
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(top: 28),
          child: Row(
            children: [
              AppButton(
                savedCount == 0 ? 'Saved' : 'Saved $savedCount',
                icon: LucideIcons.bookmark,
                size: ButtonSize.s,
                variant: ButtonVariant.plain,
                onTap: () => context.push(Paths.saved),
              ),
              const SizedBox(width: 8),
              AppButton(
                'Your activity',
                icon: LucideIcons.list,
                size: ButtonSize.s,
                variant: ButtonVariant.plain,
                onTap: () => context.push(Paths.activity),
              ),
            ],
          ),
        ),
        if (pending.isNotEmpty || unshared.isNotEmpty)
          PSection(
            title: "Projects you're on",
            subtitle:
                "Only you and each production see these. They aren't credits.",
            child: Column(
              children: [
                for (final x in unshared)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => context.push(Paths.project(x.id)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: AppColors.bg,
                              borderRadius: BorderRadius.circular(AppRadii.s),
                              border: Border.all(color: AppColors.hairline),
                            ),
                            child: Icon(
                              LucideIcons.lock,
                              size: 14,
                              color: AppColors.text2,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  x.title,
                                  style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  'Your independent project · not shared',
                                  style: AppText.meta,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                for (final x in pending) PrivateProjectRow(x),
              ],
            ),
          ),
        if (managing.isNotEmpty) eventList('Events you manage', managing),
      ],
      if (!_self && portfolio.isEmpty && credits.isEmpty && bio == null)
        Padding(
          padding: EdgeInsets.only(top: 8),
          child: Text(
            'Nothing shared yet.',
            style: TextStyle(fontSize: 15, color: AppColors.text2),
          ),
        ),
    ];
  }
}

class _BlockedNotice extends ConsumerWidget {
  const _BlockedNotice({required this.id, required this.name});

  final String id;
  final String name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('You blocked $name', style: AppText.sectionTitle),
        const SizedBox(height: 8),
        Text(
          "You won't see each other on Art and Artist. They haven't been told.",
          style: TextStyle(fontSize: 15, height: 1.4, color: AppColors.text2),
        ),
        const SizedBox(height: 16),
        AppButton(
          'Unblock',
          variant: ButtonVariant.outline,
          onTap: () => ref.read(blockedProvider.notifier).unblock(id),
        ),
      ],
    );
  }
}
