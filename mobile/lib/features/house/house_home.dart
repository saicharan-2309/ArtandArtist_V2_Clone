import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/router/routes.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_photo.dart';
import '../../core/widgets/nav_bar.dart';
import '../../core/widgets/party.dart';
import '../../core/widgets/pressable.dart';
import '../../core/widgets/section_head.dart';
import '../../core/widgets/snap_physics.dart';
import '../../data/catalog.dart';
import '../../data/house.dart';
import '../../data/models.dart';
import '../../shell/glass_tab_bar.dart';
import '../create/new_project_sheet.dart';
import '../discover/discover_data.dart';
import '../discover/widgets/discover_tiles.dart';
import '../inbox/inbox_data.dart';
import '../inbox/inbox_sheets.dart';
import '../notifications/notifications_data.dart';
import '../notifications/notifications_sheet.dart';
import 'house_routes.dart';
import 'identity_sheet.dart';
import '../../shell/desktop.dart' show MouseDrag;
import '../../core/widgets/key_tap.dart';

/// Something waiting on the house (`b9`).
class Decision {
  const Decision({
    required this.id,
    required this.kind,
    required this.title,
    required this.fact,
    required this.projectId,
    this.roleId,
    this.days = 0,
  });

  /// 'association', 'correction', 'amendment', 'closing' or 'interest'.
  final String kind;
  final String id;
  final String title;
  final String fact;
  final String projectId;
  final String? roleId;
  final int days;
}

/// A house's projects, open roles and what needs it, as the house Home
/// reads them (`i4`).
class HouseDesk {
  HouseDesk(this.ref, this.orgId);

  final WidgetRef ref;
  final String orgId;

  Catalog get c => ref.watch(catalogProvider);

  List<Project> get projects =>
      c.projects.where((p) => p.orgIds.contains(orgId)).toList();

  List<Opportunity> get roles {
    final closed = ref.watch(closedRolesProvider);
    final private = ref.watch(privateRolesProvider);
    return c.opportunities
        .where(
          (o) =>
              o.orgId == orgId &&
              !closed.containsKey(o.id) &&
              !private.contains(o.id) &&
              (o.closesInDays == null || o.closesInDays! >= 0),
        )
        .toList();
  }

  int interestFor(String roleId, {bool onlyNew = false}) {
    final blocked = ref.watch(blockedProvider);
    final review = ref.watch(interestReviewProvider);
    return ref
        .watch(houseInterestsProvider)
        .where(
          (i) =>
              i.opportunityId == roleId &&
              !blocked.contains(i.personId) &&
              (!onlyNew || !review.containsKey(i.id)),
        )
        .length;
  }

  Project? projectFor(Opportunity o) =>
      projects.where((p) => p.title == o.project).firstOrNull;

  List<Decision> get decisions {
    final ids = {for (final p in projects) p.id};
    final out = <Decision>[];
    for (final a in ref.watch(associationsProvider)) {
      if (!ids.contains(a.projectId)) continue;
      if (a.credit == CreditState.correction) {
        out.add(
          Decision(
            id: 'correction:${a.id}',
            kind: 'correction',
            title: 'Correct a credit',
            fact: a.creditLine ?? a.workingRole,
            projectId: a.projectId,
          ),
        );
      }
    }
    for (final r in roles) {
      final p = projectFor(r);
      if (p == null) continue;
      final days = r.closesInDays;
      if (days != null && days <= 3) {
        out.add(
          Decision(
            id: 'closing:${r.id}',
            kind: 'closing',
            title: r.role,
            fact: days == 0
                ? 'Closes today'
                : days == 1
                ? 'Closes tomorrow'
                : 'Closes in $days days',
            projectId: p.id,
            roleId: r.id,
            days: days,
          ),
        );
      } else {
        final n = interestFor(r.id, onlyNew: true);
        if (n > 0) {
          out.add(
            Decision(
              id: 'interest:${r.id}',
              kind: 'interest',
              title: r.role,
              fact: '$n new ${n == 1 ? 'person' : 'people'} interested',
              projectId: p.id,
              roleId: r.id,
            ),
          );
        }
      }
    }
    const order = {
      'association': 0,
      'correction': 1,
      'amendment': 2,
      'closing': 3,
      'interest': 4,
    };
    return out..sort(
      (a, b) => order[a.kind]!.compareTo(order[b.kind]!) != 0
          ? order[a.kind]!.compareTo(order[b.kind]!)
          : a.days != b.days
          ? a.days.compareTo(b.days)
          : a.id.compareTo(b.id),
    );
  }

  List<AppEvent> get events => c.events
      .where(
        (e) =>
            e.hostId == orgId &&
            !e.cancelled &&
            e.start.isAfter(DateTime.now()),
      )
      .toList();
}

/// Home while acting for a house (`k7`).
class HouseHome extends ConsumerWidget {
  const HouseHome(this.orgId, {super.key});

  final String orgId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final desk = HouseDesk(ref, orgId);
    final c = desk.c;
    final house = c.org(orgId);
    final pending = ref.watch(pendingHousesProvider).contains(orgId);
    final all = desk.projects;
    final making = all.where((p) => !p.isReleased).toList();
    final released = all.where((p) => p.isReleased && p.shared).toList();
    final roles = desk.roles;
    final decisions = desk.decisions;
    final events = desk.events;
    final ranked = rankForRoles(
      c,
      ref.watch(discoverDataProvider).allPeople,
      roles,
      house.city,
    ).take(6).toList();
    final people = [for (final (p, _) in ranked) p];
    final posterW = MediaQuery.sizeOf(context).width - 2 * AppSpace.gutter - 28;
    final insets = MediaQuery.paddingOf(context);

    void seeAll(String kind) => context.push(HouseList.path(orgId, kind));

    Widget section(String title, Widget child, {VoidCallback? onSeeAll}) =>
        Padding(
          padding: const EdgeInsets.only(top: AppSpace.section),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionHead(title, onSeeAll: onSeeAll),
              const SizedBox(height: 12),
              child,
            ],
          ),
        );

    return ColoredBox(
      color: AppColors.bg,
      child: ListView(
        padding: EdgeInsets.only(
          top: insets.top + 18,
          bottom: GlassTabBar.clearance + insets.bottom,
        ),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
            child: SizedBox(
              height: 44,
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      button: true,
                      label: 'Acting for ${house.name}. Switch identity',
                      excludeSemantics: true,
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: TapDetector(
                          onTap: () => showIdentitySheet(context),
                          child: Row(
                            children: [
                              OrgMark(
                                house.initials,
                                logo: house.logo,
                                size: 36,
                              ),
                              const SizedBox(width: 10),
                              Flexible(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            house.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 15,
                                              height: 1.4,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 5),
                                        const Icon(
                                          LucideIcons.chevronDown,
                                          size: 16,
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      'Acting for the house',
                                      style: TextStyle(
                                        fontSize: 12,
                                        height: 1.35,
                                        color: AppColors.text2,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Semantics(
                    button: true,
                    label: 'Notifications',
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: TapDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => showNotificationsSheet(context),
                        child: SizedBox.square(
                          dimension: 40,
                          child: Stack(
                            children: [
                              const Center(
                                child: Icon(LucideIcons.bell, size: 22),
                              ),
                              // Only this house's unread (`forId === acting`).
                              if (ref
                                  .watch(notificationsProvider)
                                  .any(
                                    (n) =>
                                        n.forId == orgId &&
                                        ref
                                            .watch(unreadIdsProvider)
                                            .contains(n.id),
                                  ))
                                Positioned(
                                  left: 23,
                                  top: 9,
                                  child: Container(
                                    width: 8,
                                    height: 8,
                                    decoration: BoxDecoration(
                                      color: AppColors.text,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.gutter,
              18,
              AppSpace.gutter,
              14,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    house.city,
                    style: TextStyle(fontSize: 15, color: AppColors.text2),
                  ),
                ),
                AppButton(
                  'New project',
                  icon: LucideIcons.plus,
                  size: ButtonSize.s,
                  onTap: () => showNewProjectSheet(context),
                ),
              ],
            ),
          ),
          if (pending)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.gutter,
                16,
                AppSpace.gutter,
                0,
              ),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.fill,
                  borderRadius: BorderRadius.circular(AppRadii.m),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(LucideIcons.lock, size: 18),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Verification pending',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            'You can prepare private projects. Public roles, sharing and credits unlock after verification.',
                            style: AppText.meta,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (decisions.isNotEmpty)
            section(
              'Needs you',
              _Pad(
                DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border(top: BorderSide(color: AppColors.hairline)),
                  ),
                  child: Column(
                    children: [
                      for (final d in decisions.take(3)) _DecisionRow(d, orgId),
                    ],
                  ),
                ),
              ),
              onSeeAll: decisions.length > 3 ? () => seeAll('attention') : null,
            ),
          if (making.isNotEmpty)
            section(
              'Your projects',
              _Rail(
                gap: 12,
                item: posterW,
                children: [
                  for (final p in making.take(3))
                    _ProjectCard(
                      p,
                      desk: desk,
                      publicPage: false,
                      width: posterW,
                    ),
                ],
              ),
              onSeeAll: all.length > making.length || making.length > 3
                  ? () => seeAll('projects')
                  : null,
            ),
          if (all.isEmpty)
            _Pad(
              Padding(
                padding: const EdgeInsets.only(top: AppSpace.section),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Start your next project',
                      style: AppText.sectionTitle,
                    ),
                    const SizedBox(height: 12),
                    AppButton(
                      'New project',
                      size: ButtonSize.l,
                      onTap: () => showNewProjectSheet(context),
                    ),
                    const SizedBox(height: 10),
                    AppButton(
                      'Your house page',
                      size: ButtonSize.l,
                      variant: ButtonVariant.secondary,
                      onTap: () => context.push(Paths.org(orgId)),
                    ),
                  ],
                ),
              ),
            )
          else if (making.isEmpty)
            _Pad(
              Padding(
                padding: const EdgeInsets.only(top: AppSpace.section),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'What are you making next?',
                      style: AppText.sectionTitle,
                    ),
                    const SizedBox(height: 12),
                    AppButton(
                      'New project',
                      onTap: () => showNewProjectSheet(context),
                    ),
                  ],
                ),
              ),
            ),
          if (roles.isNotEmpty)
            section(
              'Open roles',
              _Pad(
                Column(
                  children: [for (final r in roles.take(3)) _RoleRow(r, desk)],
                ),
              ),
              onSeeAll: roles.length > 3 ? () => seeAll('roles') : null,
            ),
          if (people.isNotEmpty)
            section(
              roles.isEmpty ? 'People worth knowing' : 'People for your roles',
              _Rail(
                gap: 12,
                item: 180,
                tail: MediaQuery.sizeOf(context).width - 192,
                children: [for (final (p, fit) in ranked) _PersonCard(p, fit)],
              ),
              onSeeAll: () {
                ref
                    .read(discoverViewProvider.notifier)
                    .set(DiscoverView.people);
                ref
                    .read(discoverFacetsProvider.notifier)
                    .set('people.role', roles.isEmpty ? null : 'our-roles');
                context.go('/discover');
              },
            ),
          if (events.isNotEmpty)
            section(
              'Your events',
              _Pad(
                Column(
                  children: [
                    for (final e in events.take(2)) ...[
                      EventTicket(event: e),
                      const SizedBox(height: 10),
                    ],
                  ],
                ),
              ),
              onSeeAll: events.length > 2 ? () => seeAll('events') : null,
            ),
          if (released.isNotEmpty)
            section(
              'Your released films',
              _Rail(
                gap: 12,
                item: posterW,
                children: [
                  for (final p in released.take(3))
                    _ProjectCard(
                      p,
                      desk: desk,
                      publicPage: true,
                      width: posterW,
                    ),
                ],
              ),
              onSeeAll: released.length > 3 ? () => seeAll('releases') : null,
            ),
          Container(
            margin: const EdgeInsets.fromLTRB(
              AppSpace.gutter,
              30,
              AppSpace.gutter,
              0,
            ),
            padding: const EdgeInsets.only(top: 24),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: AppColors.hairline)),
            ),
            child: Column(
              children: [
                const Text(
                  "You're up to date.",
                  style: TextStyle(fontSize: 15, height: 1.4),
                ),
                const SizedBox(height: 12),
                AppButton(
                  'Find people',
                  icon: LucideIcons.chevronRight,
                  variant: ButtonVariant.plain,
                  onTap: () {
                    ref
                        .read(discoverViewProvider.notifier)
                        .set(DiscoverView.people);
                    context.go('/discover');
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A sideways rail with the page's side margins (`.dhouse-projects`).
class _Rail extends StatelessWidget {
  const _Rail({
    required this.gap,
    required this.item,
    required this.children,
    this.tail = 16,
  });

  /// Room after the last card (`:after`), so it can snap to the start.
  final double tail;

  final double gap;

  /// Card width, for snapping card by card (`scroll-snap-align: start`).
  final double item;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => MouseDrag(
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: SnapPhysics(extent: item + gap),
      padding: EdgeInsets.fromLTRB(
        AppSpace.gutter,
        0,
        AppSpace.gutter + gap + tail,
        8,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, w) in children.indexed) ...[
            if (i > 0) SizedBox(width: gap),
            w,
          ],
        ],
      ),
    ),
  );
}

class _Pad extends StatelessWidget {
  const _Pad(this.child);

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
    child: child,
  );
}

/// One "Needs you" row (`.dhouse-decision`): hairline below, the title,
/// then the fact in ink and the project in grey.
class _DecisionRow extends ConsumerWidget {
  const _DecisionRow(this.d, this.orgId);

  final Decision d;
  final String orgId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final project = ref.watch(catalogProvider).project(d.projectId);
    return Pressable(
      scale: 0.99,
      semanticLabel: '${d.title}, ${project.title}',
      onTap: () => switch (d.kind) {
        'interest' => showReviewInterestSheet(
          context,
          asId: orgId,
          opportunityId: d.roleId,
        ),
        _ when d.roleId != null => context.push(Paths.opportunity(d.roleId!)),
        _ => context.push(HousePaths.project(d.projectId)),
      },
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.hairline)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    d.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 17,
                      height: 1.3,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: d.fact,
                          style: TextStyle(
                            fontSize: 12,
                            color: d.kind == 'closing'
                                ? AppColors.danger
                                : AppColors.selected,
                          ),
                        ),
                        TextSpan(text: ' · ${project.title}'),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.35,
                      color: AppColors.text2,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Icon(LucideIcons.chevronRight, size: 20, color: AppColors.text),
          ],
        ),
      ),
    );
  }
}

/// The prototype's art for a project with no poster (`.title-card`).
class _TitleCard extends StatelessWidget {
  const _TitleCard(this.title, {this.small = false});

  final String title;

  /// In a 64-wide thumbnail (`.dhouse-role .title-card`).
  final bool small;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: AppColors.dark ? const Color(0xFF050506) : const Color(0xFF06141B),
    child: Padding(
      padding: EdgeInsets.all(small ? 6 : 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Container(width: 22, height: 2, color: AppColors.accent),
          const SizedBox(height: 8),
          Text(
            title,
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: small ? 12 : 18,
              height: 1.05,
              fontWeight: FontWeight.w600,
              color: Color(0xFFF4EFE6),
            ),
          ),
        ],
      ),
    ),
  );
}

/// A project as a poster card (`.dhouse-project`): 4:5 art in the Home
/// rail, 4:3 on "See all", then the title, format and one fact.
class _ProjectCard extends ConsumerWidget {
  const _ProjectCard(
    this.p, {
    required this.desk,
    required this.publicPage,
    this.width,
    this.aspect = 4 / 5,
  });

  final Project p;
  final HouseDesk desk;
  final bool publicPage;
  final double? width;

  /// Width over height of the art.
  final double aspect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final open = desk.roles.where((r) => r.project == p.title).length;
    final waiting = ref
        .watch(associationsProvider)
        .where((a) => a.projectId == p.id && a.credit == CreditState.proposed)
        .length;
    final ratings = desk.c.reviews(p.id).length;
    final format = p.format
        .replaceFirst('Feature film', 'Feature')
        .replaceFirst('Web series', 'Series')
        .replaceFirst('Docuseries', 'Documentary');
    const factStyle = TextStyle(fontSize: 13, height: 1.4);
    final Widget fact = p.isReleased
        ? Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '★ ${desk.c.rating(p.id).toStringAsFixed(1)}',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: AppColors.text,
                  ),
                ),
                TextSpan(
                  text: ' · $ratings ${ratings == 1 ? 'rating' : 'ratings'}',
                ),
              ],
            ),
            style: factStyle.copyWith(color: AppColors.text2),
          )
        : Text(
            open > 0
                ? '$open open ${open == 1 ? 'role' : 'roles'}'
                : waiting > 0
                ? '$waiting ${waiting == 1 ? 'credit' : 'credits'} waiting for acceptance'
                : 'View project',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: factStyle.copyWith(color: AppColors.text2),
          );
    return Pressable(
      scale: 0.99,
      semanticLabel: 'Open ${p.title}',
      onTap: () => context.push(
        publicPage ? Paths.project(p.id) : HousePaths.project(p.id),
      ),
      child: Container(
        width: width,
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: AppColors.hairline),
        ),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(22),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(
              aspectRatio: aspect,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (p.poster) AppPhoto(p.media) else _TitleCard(p.title),
                  Positioned(left: 14, top: 14, child: _Badge(p.stage)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 13, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    p.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 18,
                      height: 1.3,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    format,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.35,
                      color: AppColors.text2,
                    ),
                  ),
                  const SizedBox(height: 11),
                  Container(
                    padding: const EdgeInsets.only(top: 10),
                    decoration: BoxDecoration(
                      border: Border(
                        top: BorderSide(color: AppColors.hairline),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(child: fact),
                        if (!publicPage) ...[
                          const SizedBox(width: 8),
                          Icon(
                            p.shared ? LucideIcons.globe : LucideIcons.lock,
                            size: 16,
                            color: AppColors.text2,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            p.shared ? 'Public' : 'Private',
                            style: factStyle.copyWith(color: AppColors.text2),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The stage over a poster (`.dh-badge`).
class _Badge extends StatelessWidget {
  const _Badge(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: const Color(0x94000000),
      borderRadius: BorderRadius.circular(AppRadii.pill),
    ),
    child: Text(
      label,
      style: const TextStyle(
        fontSize: 12,
        height: 1.25,
        fontWeight: FontWeight.w600,
        color: Colors.white,
      ),
    ),
  );
}

/// An open role (`.dhouse-role`): the project's art, the role and
/// project in grey, then interest and closing in ink.
class _RoleRow extends ConsumerWidget {
  const _RoleRow(this.r, this.desk);

  final Opportunity r;
  final HouseDesk desk;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final n = desk.interestFor(r.id);
    final days = r.closesInDays;
    final closes = days == null
        ? null
        : days == 0
        ? 'Closes today'
        : days == 1
        ? 'Closes tomorrow'
        : 'Closes in $days days';
    final grey = TextStyle(fontSize: 13, height: 1.3, color: AppColors.text2);
    return Pressable(
      scale: 0.99,
      semanticLabel: 'Manage ${r.role}, ${r.project}',
      onTap: () => context.push(Paths.opportunity(r.id)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 10, 4, 10),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox.square(
                dimension: 64,
                child: switch (desk.projects
                    .where((p) => p.title == r.project)
                    .firstOrNull) {
                  final p? when !p.poster => _TitleCard(p.title, small: true),
                  final p? => AppPhoto(p.media),
                  null => AppPhoto(r.media),
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    r.role,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: grey.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    r.project,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: grey.copyWith(height: 1.35),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    [
                      n > 0 ? '$n interested' : 'No interest yet',
                      ?closes,
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.4,
                      fontWeight: FontWeight.w500,
                      color: AppColors.text,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Icon(LucideIcons.chevronRight, size: 17, color: AppColors.text),
            const SizedBox(width: 10),
          ],
        ),
      ),
    );
  }
}

/// Someone for the house's roles (`.dhouse-person`): a 4:5 photo with
/// the name, the role they fit, and Follow.
class _PersonCard extends ConsumerWidget {
  const _PersonCard(this.p, this.fit);

  final Person p;
  final Opportunity? fit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(catalogProvider);
    final on = ref.watch(followingProvider).contains(p.id);
    return SizedBox(
      width: 180,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Pressable(
            scale: 0.99,
            semanticLabel: p.name,
            onTap: () => context.push(Paths.person(p.id)),
            child: Container(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(18),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AspectRatio(aspectRatio: 4 / 5, child: AppPhoto(p.photo)),
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 17,
                            height: 1.3,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          [
                            p.role,
                            p.city,
                          ].where((s) => s.isNotEmpty).join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.35,
                            color: AppColors.text2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Pressable(
            onTap: () {
              if (fit case final r?) {
                ref
                    .read(discoverViewProvider.notifier)
                    .set(DiscoverView.people);
                ref
                    .read(discoverFacetsProvider.notifier)
                    .set('people.role', r.id);
                context.go('/discover');
              } else {
                context.push(Paths.person(p.id));
              }
            },
            child: Container(
              constraints: const BoxConstraints(minHeight: 44),
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 8),
              child: Text(
                switch (fit) {
                  final r? => 'For ${r.role}',
                  null => switch (c.verifiedCredits(p.id)) {
                    0 => p.city,
                    final n => '$n verified credits',
                  },
                },
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.4,
                  color: AppColors.selected,
                ),
              ),
            ),
          ),
          Pressable(
            semanticLabel: on ? 'Following ${p.name}' : 'Follow ${p.name}',
            onTap: () => ref.read(followingProvider.notifier).toggle(p.id),
            child: Container(
              height: 44,
              decoration: BoxDecoration(
                color: on ? AppColors.actionTint : AppColors.action,
                borderRadius: BorderRadius.circular(AppRadii.pill),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (on) ...[
                    Icon(LucideIcons.check, size: 16, color: AppColors.text),
                    const SizedBox(width: 6),
                  ],
                  Text(
                    on ? 'Following' : 'Follow',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: on ? AppColors.text : AppColors.onText,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// "See all" for one part of the house Home (`houseList`).
class HouseList extends ConsumerWidget {
  const HouseList({required this.orgId, required this.kind, super.key});

  final String orgId;
  final String kind;

  static String path(String orgId, String kind) => '/house/$orgId/all/$kind';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final desk = HouseDesk(ref, orgId);
    final (title, items) = switch (kind) {
      'attention' => (
        'Needs you',
        [for (final d in desk.decisions) _DecisionRow(d, orgId)],
      ),
      'roles' => (
        'Open roles',
        [for (final r in desk.roles) _RoleRow(r, desk)],
      ),
      'events' => (
        'Your events',
        [
          for (final e in desk.events)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: EventTicket(event: e),
            ),
        ],
      ),
      'releases' => (
        'Your released films',
        [
          for (final p in desk.projects)
            if (p.isReleased && p.shared)
              Padding(
                padding: const EdgeInsets.only(bottom: 20),
                child: _ProjectCard(
                  p,
                  desk: desk,
                  publicPage: true,
                  aspect: 4 / 3,
                ),
              ),
        ],
      ),
      _ => (
        'Your projects',
        [
          for (final p in desk.projects)
            Padding(
              padding: const EdgeInsets.only(bottom: 20),
              child: _ProjectCard(
                p,
                desk: desk,
                publicPage: false,
                aspect: 4 / 3,
              ),
            ),
        ],
      ),
    };
    final insets = MediaQuery.paddingOf(context);
    // `.dhouse-page`: the back button scrolls away; the house above the
    // title.
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: ListView(
        padding: EdgeInsets.only(top: insets.top, bottom: 48 + insets.bottom),
        children: [
          const NavBar(),
          _Pad(
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 10),
                Text(
                  desk.c.org(orgId).name,
                  style: TextStyle(fontSize: 15, color: AppColors.text2),
                ),
                const SizedBox(height: 4),
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 30,
                    height: 1.05,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 16),
                ...items,
                if (kind == 'projects')
                  AppButton(
                    'New project',
                    icon: LucideIcons.plus,
                    expand: true,
                    variant: ButtonVariant.outline,
                    onTap: () => showNewProjectSheet(context),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
