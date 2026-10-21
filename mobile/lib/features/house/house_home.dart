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
import '../../data/catalog.dart';
import '../../data/house.dart';
import '../../data/models.dart';
import '../../shell/glass_tab_bar.dart';
import '../create/new_project_sheet.dart';
import '../discover/discover_data.dart';
import '../discover/widgets/discover_tiles.dart';
import '../inbox/inbox_data.dart';
import '../inbox/inbox_sheets.dart';
import '../notifications/notifications_sheet.dart';
import 'house_routes.dart';
import 'identity_sheet.dart';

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
    final following = ref.watch(followingProvider);
    final ranked = rankForRoles(
      c,
      ref.watch(discoverDataProvider).allPeople,
      roles,
      house.city,
    ).take(6).toList();
    final people = [for (final (p, _) in ranked) p];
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
          top: insets.top + 8,
          bottom: GlassTabBar.clearance + insets.bottom,
        ),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    button: true,
                    label: 'Acting for ${house.name}. Switch identity',
                    excludeSemantics: true,
                    child: GestureDetector(
                      onTap: () => showIdentitySheet(context),
                      child: Row(
                        children: [
                          OrgMark(house.initials, size: 36),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Column(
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
                                          fontSize: 17,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    const Icon(
                                      LucideIcons.chevronDown,
                                      size: 14,
                                    ),
                                  ],
                                ),
                                Text(
                                  'Acting for the house',
                                  style: AppText.meta,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Notifications',
                  icon: const Icon(LucideIcons.bell, size: 21),
                  onPressed: () => showNotificationsSheet(context),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.gutter,
              12,
              AppSpace.gutter,
              0,
            ),
            child: Row(
              children: [
                Expanded(child: Text(house.city, style: AppText.meta)),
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
                Column(
                  children: [
                    for (final d in decisions.take(3)) _DecisionRow(d, orgId),
                  ],
                ),
              ),
              onSeeAll: decisions.length > 3 ? () => seeAll('attention') : null,
            ),
          if (making.isNotEmpty)
            section(
              'Your projects',
              _Pad(
                Column(
                  children: [
                    for (final p in making.take(3))
                      _ProjectCard(p, desk: desk, publicPage: false),
                  ],
                ),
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
              SizedBox(
                height: 236,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpace.gutter,
                  ),
                  itemCount: people.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 12),
                  itemBuilder: (_, i) {
                    final p = people[i];
                    final on = following.contains(p.id);
                    return SizedBox(
                      width: 150,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Pressable(
                            onTap: () => context.push(Paths.person(p.id)),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(
                                    AppRadii.m,
                                  ),
                                  child: SizedBox(
                                    width: 150,
                                    height: 100,
                                    child: AppPhoto(p.photo),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  p.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  '${p.role} · ${p.city}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppText.meta,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 4),
                          if (ranked[i].$2 case final r?)
                            Pressable(
                              onTap: () {
                                ref
                                    .read(discoverViewProvider.notifier)
                                    .set(DiscoverView.people);
                                ref
                                    .read(discoverFacetsProvider.notifier)
                                    .set('people.role', r.id);
                                context.go('/discover');
                              },
                              child: Text(
                                'For ${r.role}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.selected,
                                ),
                              ),
                            )
                          else
                            Text(switch (c.verifiedCredits(p.id)) {
                              0 => p.city,
                              final n => '$n verified credits',
                            }, style: AppText.meta),
                          const Spacer(),
                          AppButton(
                            on ? 'Following' : 'Follow',
                            size: ButtonSize.s,
                            expand: true,
                            variant: on
                                ? ButtonVariant.secondary
                                : ButtonVariant.primary,
                            onTap: () => ref
                                .read(followingProvider.notifier)
                                .toggle(p.id),
                          ),
                        ],
                      ),
                    );
                  },
                ),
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
              _Pad(
                Column(
                  children: [
                    for (final p in released.take(3))
                      _ProjectCard(p, desk: desk, publicPage: true),
                  ],
                ),
              ),
              onSeeAll: released.length > 3 ? () => seeAll('releases') : null,
            ),
          Padding(
            padding: const EdgeInsets.only(top: 40),
            child: Column(
              children: [
                Text("You're up to date.", style: AppText.meta),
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

class _Pad extends StatelessWidget {
  const _Pad(this.child);

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
    child: child,
  );
}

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
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(14),
        decoration: AppDecor.card(),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    d.title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: d.fact,
                          style: TextStyle(
                            color: d.kind == 'closing'
                                ? AppColors.danger
                                : AppColors.text,
                          ),
                        ),
                        TextSpan(text: ' · ${project.title}'),
                      ],
                    ),
                    style: AppText.meta,
                  ),
                ],
              ),
            ),
            Icon(LucideIcons.chevronRight, size: 18, color: AppColors.text2),
          ],
        ),
      ),
    );
  }
}

class _ProjectCard extends ConsumerWidget {
  const _ProjectCard(this.p, {required this.desk, required this.publicPage});

  final Project p;
  final HouseDesk desk;
  final bool publicPage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final open = desk.roles.where((r) => r.project == p.title).length;
    final waiting = ref
        .watch(associationsProvider)
        .where((a) => a.projectId == p.id && a.credit == CreditState.proposed)
        .length;
    final fact = p.isReleased
        ? '★ ${desk.c.rating(p.id).toStringAsFixed(1)}'
        : open > 0
        ? '$open open ${open == 1 ? 'role' : 'roles'}'
        : waiting > 0
        ? '$waiting ${waiting == 1 ? 'credit' : 'credits'} waiting for acceptance'
        : 'View project';
    return Pressable(
      scale: 0.99,
      semanticLabel: 'Open ${p.title}',
      onTap: () => context.push(
        publicPage ? Paths.project(p.id) : HousePaths.project(p.id),
      ),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: AppDecor.card(),
        clipBehavior: Clip.antiAlias,
        child: Row(
          children: [
            SizedBox(
              width: 104,
              height: 120,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  AppPhoto(p.media),
                  Positioned(
                    left: 6,
                    top: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xB3000000),
                        borderRadius: BorderRadius.circular(AppRadii.pill),
                      ),
                      child: Text(
                        p.stage,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(p.format, style: AppText.meta),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            fact,
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                        if (!publicPage) ...[
                          Icon(
                            p.shared ? LucideIcons.globe : LucideIcons.lock,
                            size: 14,
                            color: AppColors.text2,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            p.shared ? 'Public' : 'Private',
                            style: AppText.small,
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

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
    return Pressable(
      scale: 0.99,
      semanticLabel: 'Manage ${r.role}, ${r.project}',
      onTap: () => context.push(Paths.opportunity(r.id)),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadii.s),
              child: SizedBox.square(dimension: 56, child: AppPhoto(r.media)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    r.role,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(r.project, style: AppText.meta),
                  Text(
                    [
                      n > 0 ? '$n interested' : 'No interest yet',
                      ?closes,
                    ].join(' · '),
                    style: const TextStyle(fontSize: 13),
                  ),
                ],
              ),
            ),
            Icon(LucideIcons.chevronRight, size: 17, color: AppColors.text2),
          ],
        ),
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
              _ProjectCard(p, desk: desk, publicPage: true),
        ],
      ),
      _ => (
        'Your projects',
        [
          for (final p in desk.projects)
            _ProjectCard(p, desk: desk, publicPage: false),
        ],
      ),
    };
    return PageScaffold(
      body: ListView(
        padding: EdgeInsets.only(
          bottom: 32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          LargeTitle(title),
          _Pad(Column(children: items)),
        ],
      ),
    );
  }
}
