import '../../core/theme/text_fit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/router/routes.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_photo.dart';
import '../../core/widgets/nav_bar.dart';
import '../../core/widgets/pressable.dart';
import '../../data/catalog.dart';
import '../../data/models.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/group_list.dart';
import '../../data/house.dart';
import '../../shell/glass_tab_bar.dart';
import '../create/new_project_sheet.dart';
import '../house/house_routes.dart';
import '../house/house_edit_sheet.dart';
import '../house/identity_sheet.dart';
import '../house/role_sheets.dart';
import '../inbox/inbox_sheets.dart';
import '../discover/discover_data.dart';
import '../discover/widgets/discover_tiles.dart';
import '../inbox/inbox_data.dart';
import '../shared/report_sheet.dart';
import 'widgets/profile_widgets.dart';
import '../../shell/desktop.dart' show Desktop, DeskPillButton, MouseDrag;
import '../../core/widgets/key_tap.dart';

/// A production house's page (`org`).
class OrgScreen extends ConsumerStatefulWidget {
  const OrgScreen(this.id, {this.manage = false, super.key});

  final String id;

  /// The house's own view on the Profile tab while acting as it.
  final bool manage;

  @override
  ConsumerState<OrgScreen> createState() => _OrgScreenState();
}

class _OrgScreenState extends ConsumerState<OrgScreen> {
  final _scroll = ScrollController();
  final _hiringKey = GlobalKey();
  bool _compact = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      final c = _scroll.offset > profileHeroHeight(context) - 96;
      if (c != _compact) setState(() => _compact = c);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = ref.watch(catalogProvider);
    final org = c.org(widget.id);
    final following = ref.watch(followingProvider).contains(org.id);
    final projects = c.projects
        .where((p) => p.orgIds.contains(org.id) && (p.shared || widget.manage))
        .toList();
    final making = projects.where((p) => !p.isReleased).toList();
    final made = projects.where((p) => p.isReleased).toList();
    final private = ref.watch(privateRolesProvider);
    final closed = ref.watch(closedRolesProvider);
    final hiring = c.opportunities
        .where(
          (o) =>
              o.orgId == org.id &&
              !private.contains(o.id) &&
              !closed.containsKey(o.id),
        )
        .toList();
    final about = ref.watch(houseAboutProvider)[org.id] ?? org.about;
    final interested = ref
        .watch(houseInterestsProvider)
        .where((i) => c.opportunity(i.opportunityId).orgId == org.id)
        .length;
    final pending = ref.watch(pendingHousesProvider).contains(org.id);
    final events =
        c.events.where((e) => e.hostId == org.id && !e.cancelled).toList()
          ..sort((a, b) => a.start.compareTo(b.start));

    // People credited on the house's work, with how many films each.
    final worked = <String, List<Credit>>{};
    for (final p in projects) {
      for (final cr in p.credits) {
        worked.putIfAbsent(cr.personId, () => []).add(cr);
      }
    }
    final workedIds = worked.keys.toList()
      ..sort((a, b) => worked[b]!.length.compareTo(worked[a]!.length));

    final media = MediaQuery.of(context);
    final heroH = profileHeroHeight(context);
    final now = making.firstOrNull ?? made.firstOrNull;
    final blocked = ref.watch(blockedProvider).contains(org.id);

    void toggleFollow() => ref.read(followingProvider.notifier).toggle(org.id);

    final panel = blocked
        ? [
            Text('You blocked ${org.name}', style: AppText.sectionTitle),
            const SizedBox(height: 6),
            Text(
              'Unblock from More to see their work and roles again.',
              style: AppText.meta,
            ),
            const SizedBox(height: 12),
            AppButton(
              'Unblock',
              variant: ButtonVariant.outline,
              onTap: () => ref.read(blockedProvider.notifier).unblock(org.id),
            ),
          ]
        : [
            if (widget.manage)
              _ManagePanel(
                orgId: org.id,
                interested: interested,
                pending: pending,
              ),
            if (projects.isEmpty) ...[
              const Text('Nothing public yet', style: AppText.sectionTitle),
              const SizedBox(height: 6),
              Text(
                widget.manage
                    ? 'Projects appear here once you share them on Art and Artist.'
                    : "${org.name} hasn't shared any projects yet.",
                style: AppText.meta,
              ),
            ],
            if (making.isNotEmpty)
              PSection(
                title: 'Now making',
                child: Column(
                  children: [
                    for (final p in making)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _MakingCard(p, manage: widget.manage),
                      ),
                  ],
                ),
              ),
            if (made.isNotEmpty)
              PSection(
                title: 'Made by us',
                top: making.isEmpty ? 0 : 32,
                child: SizedBox(
                  height: 290 * textGrow(context),
                  child: MouseDrag(
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      clipBehavior: Clip.none,
                      itemCount: made.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 12),
                      itemBuilder: (_, i) => _MadePoster(
                        made[i],
                        line: made[i].orgIds.first != org.id
                            ? '${made[i].format} · with ${c.org(made[i].orgIds.first).name}'
                            : made[i].format,
                      ),
                    ),
                  ),
                ),
              ),
            if (hiring.isNotEmpty)
              KeyedSubtree(
                key: _hiringKey,
                child: PSection(
                  title: 'Hiring · ${hiring.length}',
                  child: Column(
                    children: [
                      for (final (i, o) in hiring.indexed) ...[
                        if (i > 0) Divider(height: 1, color: AppColors.line),
                        OpportunityListRow(
                          opportunity: o,
                          onTap: () => context.push(Paths.opportunity(o.id)),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            if (workedIds.isNotEmpty)
              PSection(
                title: 'Worked with',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      height: 112,
                      child: MouseDrag(
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          clipBehavior: Clip.none,
                          itemCount: workedIds.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 8),
                          itemBuilder: (_, i) {
                            final id = workedIds[i];
                            final n = worked[id]!.length;
                            return _WorkedWith(
                              personId: id,
                              line: n > 1 ? '$n films' : worked[id]!.first.role,
                            );
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Icon(
                          LucideIcons.circleCheck,
                          size: 13,
                          color: AppColors.verified,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            '${worked.length} people accepted credits on our work',
                            style: TextStyle(
                              fontSize: 15,
                              color: AppColors.text2,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            if (events.isNotEmpty)
              PSection(
                title: 'Upcoming events',
                child: Column(
                  children: [
                    for (final e in events)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: EventTicket(
                          event: e,
                          onTap: () => context.push(Paths.event(e.id)),
                        ),
                      ),
                  ],
                ),
              ),
          ];

    // On a computer: a professional network's page head, on white.
    if (Desktop.of(context)) {
      return Scaffold(
        backgroundColor: AppColors.bg,
        body: CustomScrollView(
          controller: _scroll,
          slivers: [
            SliverToBoxAdapter(
              child: DeskProfileHeader(
                cover: (now ?? projects.firstOrNull)?.media,
                avatar: org.logo != null
                    ? ClipOval(child: AppPhoto(org.logo))
                    : Container(
                        alignment: Alignment.center,
                        decoration: const BoxDecoration(
                          color: AppColors.ink,
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          org.initials,
                          style: const TextStyle(
                            fontSize: 48,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                name: org.name,
                verified: org.verified && !pending,
                onSwitch: widget.manage
                    ? () => showIdentitySheet(context)
                    : null,
                lines: [
                  if (about.isNotEmpty) about,
                  'Production house · ${org.city}',
                ],
                stats: [
                  '${projects.length} projects',
                  '${worked.length} credited people',
                  '${hiring.length} open role${hiring.length == 1 ? '' : 's'}',
                ].join(' · '),
                pill: now == null
                    ? null
                    : _NowPill(now, released: making.isEmpty),
                topLeft: widget.manage
                    ? null
                    : FloatBtn(
                        LucideIcons.chevronLeft,
                        label: 'Back',
                        onTap: () => context.pop(),
                      ),
                actions: Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: widget.manage
                      ? [
                          DeskPillButton(
                            'Open a role',
                            icon: LucideIcons.plus,
                            onTap: () => _openRole(making),
                          ),
                          DeskPillButton(
                            'Edit page',
                            icon: LucideIcons.pencil,
                            outlined: true,
                            onTap: () => showEditHouseSheet(context, org.id),
                          ),
                        ]
                      : blocked
                      ? const []
                      : [
                          DeskPillButton(
                            following ? 'Following' : 'Follow',
                            icon: following
                                ? LucideIcons.check
                                : LucideIcons.plus,
                            outlined: following,
                            onTap: toggleFollow,
                          ),
                          if (hiring.isNotEmpty)
                            DeskPillButton(
                              'Open roles',
                              outlined: true,
                              onTap: _toHiring,
                            ),
                        ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpace.gutter + 8,
                  24,
                  AppSpace.gutter + 8,
                  48,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: panel,
                ),
              ),
            ),
          ],
        ),
      );
    }

    double scrolled() =>
        _scroll.hasClients ? _scroll.offset.clamp(0.0, heroH) : 0.0;
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: Stack(
        children: [
          // The photo, fixed behind the page: the sheet slides up over it.
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: AnimatedBuilder(
              animation: _scroll,
              builder: (context, _) => ProfileHero(
                media: (now ?? projects.firstOrNull)?.media,
                height: heroH,
                alignment: Alignment.center,
                scroll: scrolled(),
                identity: false,
                child: const SizedBox.shrink(),
              ),
            ),
          ),
          CustomScrollView(
            controller: _scroll,
            slivers: [
              SliverToBoxAdapter(
                child: Stack(
                  children: [
                    // Name and buttons: scroll with the page.
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: ProfileHero(
                        media: null,
                        height: heroH,
                        photo: false,
                        // `.hhero-cue` ends 14 above the hero's foot.
                        identityBottom: 14,
                        child: HeroIdentity(
                          name: org.name,
                          verified: org.verified && !pending,
                          onSwitch: widget.manage
                              ? () => showIdentitySheet(context)
                              : null,
                          // Measured on the prototype's house page.
                          nameSize: 37,
                          nameWeight: FontWeight.w700,
                          statsIcon: false,
                          statsTop: 8,
                          markGap: 12,
                          overlineGap: 5,
                          taglineColor: const Color(0xEBFFFFFF),
                          mark: Column(
                            children: [
                              if (now != null) ...[
                                _NowPill(now, released: making.isEmpty),
                                const SizedBox(height: 18),
                              ],
                              if (org.logo case final logo?)
                                Container(
                                  width: 52,
                                  height: 52,
                                  clipBehavior: Clip.antiAlias,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: Colors.white,
                                      width: 2,
                                    ),
                                  ),
                                  child: AppPhoto(logo),
                                )
                              else
                                Container(
                                  width: 52,
                                  height: 52,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: AppColors.ink,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: Colors.white,
                                      width: 2,
                                    ),
                                  ),
                                  child: Text(
                                    org.initials,
                                    style: const TextStyle(
                                      fontSize: 19,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          overline: 'Production house · ${org.city}',
                          lines: const [],
                          tagline: about,
                          stats: [
                            '${projects.length} projects',
                            '${worked.length} credited people',
                            '${hiring.length} open role${hiring.length == 1 ? '' : 's'}',
                          ].join(' · '),
                          actions: Column(
                            children: [
                              Row(
                                children: widget.manage
                                    ? [
                                        Expanded(
                                          child: HeroButton(
                                            'Edit page',
                                            solid: false,
                                            onTap: () => showEditHouseSheet(
                                              context,
                                              org.id,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: HeroButton(
                                            'Open a role',
                                            onTap: () => _openRole(making),
                                          ),
                                        ),
                                      ]
                                    : blocked
                                    ? const []
                                    : [
                                        Expanded(
                                          child: HeroButton(
                                            following ? 'Following' : 'Follow',
                                            solid: !following,
                                            icon: following
                                                ? LucideIcons.check
                                                : null,
                                            onTap: toggleFollow,
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: HeroButton(
                                            'Open roles',
                                            solid: false,
                                            onTap: _toHiring,
                                          ),
                                        ),
                                      ],
                              ),
                              // `.hhero-cue`: a 36-tall box 2 under the buttons.
                              const SizedBox(height: 2),
                              MouseRegion(
                                cursor: SystemMouseCursors.click,
                                child: TapDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () => _scroll.animateTo(
                                    heroH - 80,
                                    duration: const Duration(milliseconds: 400),
                                    curve: Curves.easeOutCubic,
                                  ),
                                  child: const SizedBox(
                                    height: 48,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          'Explore work',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: Color(0xFFF3F3F3),
                                          ),
                                        ),
                                        SizedBox(width: 4),
                                        Icon(
                                          LucideIcons.chevronDown,
                                          size: 14,
                                          color: Color(0xDBFFFFFF),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.only(top: heroH - 22),
                      child: ProfilePanel(
                        bottom: widget.manage
                            ? GlassTabBar.clearance + media.padding.bottom
                            : 40 + media.padding.bottom,
                        children: panel,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (!_compact)
            Positioned(
              top: media.padding.top + 6,
              left: 16,
              right: 16,
              child: Row(
                children: [
                  if (!widget.manage)
                    FloatBtn(
                      LucideIcons.chevronLeft,
                      label: 'Back',
                      onTap: () => context.pop(),
                    ),
                  const Spacer(),
                  FloatBtn(
                    LucideIcons.share,
                    label: 'Share',
                    onTap: () => showShareSheet(
                      context,
                      ref,
                      label: org.name,
                      path: Paths.org(org.id),
                    ),
                  ),
                  const SizedBox(width: 6),
                  if (widget.manage)
                    FloatBtn(
                      LucideIcons.settings,
                      label: 'Settings',
                      onTap: () => context.push(Paths.settings()),
                    )
                  else
                    FloatBtn(
                      LucideIcons.ellipsis,
                      label: 'More options',
                      onTap: () => showPartyMoreSheet(context, ref, id: org.id),
                    ),
                ],
              ),
            ),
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
                      if (widget.manage)
                        const SizedBox(width: 16)
                      else
                        const Padding(
                          padding: EdgeInsets.only(left: 8),
                          child: BackBtn(),
                        ),
                      Expanded(
                        child: Text(
                          org.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (widget.manage)
                        IconBtn(
                          LucideIcons.repeat,
                          label: 'Switch who you are acting as',
                          onTap: () => showIdentitySheet(context),
                        )
                      else ...[
                        if (!blocked)
                          AppButton(
                            following ? 'Following' : 'Follow',
                            size: ButtonSize.s,
                            variant: following
                                ? ButtonVariant.outline
                                : ButtonVariant.primary,
                            onTap: toggleFollow,
                          ),
                        IconBtn(
                          LucideIcons.ellipsis,
                          label: 'More options',
                          onTap: () =>
                              showPartyMoreSheet(context, ref, id: org.id),
                        ),
                      ],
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

  /// Pick which project the role is for, then add it.
  void _openRole(List<Project> making) {
    if (making.isEmpty) {
      showToast(context, 'Start a project first, then add roles to it');
      return;
    }
    if (making.length == 1) {
      showAddRoleSheet(context, project: making.first, orgId: widget.id);
      return;
    }
    showAppSheet<void>(
      context,
      title: 'Which project?',
      builder: (sheet) => Group(
        children: [
          for (final p in making)
            GroupRow(
              label: p.title,
              detail: '${p.format} · ${p.stage}',
              onTap: () {
                Navigator.pop(sheet);
                showAddRoleSheet(context, project: p, orgId: widget.id);
              },
            ),
        ],
      ),
    );
  }

  void _toHiring() {
    final ctx = _hiringKey.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeOutCubic,
      );
    }
  }
}

/// "Now making · Neela Akasham · Pre-production" over the hero.
class _NowPill extends StatelessWidget {
  const _NowPill(this.p, {this.released = false});

  final Project p;

  /// "Latest release · Title · Year" when nothing is being made.
  final bool released;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
      decoration: BoxDecoration(
        color: const Color(0x59000000),
        borderRadius: BorderRadius.circular(AppRadii.pill),
        border: Border.all(color: const Color(0x38FFFFFF)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            constraints: const BoxConstraints(maxWidth: 130),
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(AppRadii.pill),
            ),
            child: Text(
              released ? 'Latest release' : 'Now making',
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              released ? '${p.title} · ${p.year}' : '${p.title} · ${p.stage}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MakingCard extends ConsumerWidget {
  const _MakingCard(this.p, {this.manage = false});

  final Project p;
  final bool manage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final roles = ref.watch(catalogProvider).hiringCount(p);
    return Pressable(
      scale: 0.98,
      onTap: () =>
          context.push(manage ? HousePaths.project(p.id) : Paths.project(p.id)),
      child: Container(
        decoration: AppDecor.card(radius: AppRadii.l),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 180,
              width: double.infinity,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  AppPhoto(p.media),
                  Positioned(
                    top: 14,
                    left: 14,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0x8C000000),
                        borderRadius: BorderRadius.circular(AppRadii.pill),
                      ),
                      child: Text(
                        p.stage,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.title,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    p.format,
                    style: TextStyle(fontSize: 15, color: AppColors.text2),
                  ),
                  if (roles > 0) ...[
                    Padding(
                      padding: EdgeInsets.symmetric(vertical: 10),
                      child: Divider(height: 1, color: AppColors.line),
                    ),
                    Text(
                      '$roles open role${roles == 1 ? '' : 's'}',
                      style: AppText.meta,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MadePoster extends StatelessWidget {
  const _MadePoster(this.p, {required this.line});

  final Project p;
  final String line;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: () => context.push(Paths.project(p.id)),
      semanticLabel: '${p.title}, ${p.format}',
      child: SizedBox(
        width: 144,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadii.s),
              child: SizedBox(
                height: 216,
                width: 144,
                child: AppPhoto(p.media),
              ),
            ),
            const SizedBox(height: 9),
            Text(
              p.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
            Text(
              line,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}

class _WorkedWith extends ConsumerWidget {
  const _WorkedWith({required this.personId, required this.line});

  final String personId;
  final String line;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(catalogProvider).person(personId);
    return Pressable(
      onTap: () => context.openParty(ref, personId),
      semanticLabel: '${p.name}, $line',
      child: SizedBox(
        width: 80,
        child: Column(
          children: [
            Avatar(p.photo, size: 64, initials: p.initials),
            const SizedBox(height: 8),
            Text(
              p.name.split(' ').first,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            Text(
              line,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.small,
            ),
          ],
        ),
      ),
    );
  }
}

/// What needs the house's attention, plus team and new projects.
class _ManagePanel extends ConsumerWidget {
  const _ManagePanel({
    required this.orgId,
    required this.interested,
    required this.pending,
  });

  final String orgId;
  final int interested;
  final bool pending;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final team = ref.watch(houseTeamProvider(orgId)).value?.length ?? 1;
    return Padding(
      padding: const EdgeInsets.only(bottom: 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (pending)
            Container(
              margin: const EdgeInsets.only(bottom: 14),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.fill,
                borderRadius: BorderRadius.circular(AppRadii.m),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(LucideIcons.hourglass, size: 18, color: AppColors.text2),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Waiting for verification. Until then, roles stay '
                      'private to the house and credits cannot be issued.',
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.4,
                        color: AppColors.text2,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Group(
            children: [
              GroupRow(
                icon: LucideIcons.users,
                label: 'Interest to review',
                value: interested == 0 ? 'None' : '$interested',
                onTap: interested == 0
                    ? null
                    : () => showReviewInterestSheet(context, asId: orgId),
              ),
              GroupRow(
                icon: LucideIcons.userCog,
                label: 'Team',
                value: '$team ${team == 1 ? 'person' : 'people'}',
                onTap: () => context.push(HousePaths.members(orgId)),
              ),
              GroupRow(
                icon: LucideIcons.plus,
                label: 'New project',
                onTap: () => showNewProjectSheet(context),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
