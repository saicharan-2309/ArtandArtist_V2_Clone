import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/router/routes.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_photo.dart';
import '../../core/widgets/dashed_box.dart';
import '../../core/widgets/group_list.dart';
import '../../core/widgets/nav_bar.dart';
import '../../core/widgets/party.dart';
import '../../data/catalog.dart';
import '../../data/house.dart';
import '../../data/models.dart';
import 'identity_sheet.dart';
import 'people_sheets.dart';
import 'project_sheets.dart';
import 'role_sheets.dart';

/// A project as its house manages it (`hproject`): roles, people, credits
/// and the details that show on the public page.
class HouseProjectScreen extends ConsumerWidget {
  const HouseProjectScreen(this.id, {super.key});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(catalogProvider);
    final base = c.project(id);
    final edit = ref.watch(projectEditsProvider)[id];
    final title = edit?.title ?? base.title;
    final logline = edit?.logline ?? base.logline;
    final stage = edit?.stage ?? base.stage;
    final orgId = base.orgIds.first;
    final house = c.org(orgId);
    final acting = ref.watch(actingProvider);
    final mine = acting == orgId;

    final private = ref.watch(privateRolesProvider);
    final closed = ref.watch(closedRolesProvider);
    final interests = ref.watch(houseInterestsProvider);
    final roles = [
      for (final o in c.opportunities)
        if (o.orgId == orgId &&
            (o.project == base.title || o.project.startsWith('${base.title} ')))
          o,
    ];
    final people = ref
        .watch(associationsProvider)
        .where((a) => a.projectId == id)
        .toList();
    final credits = [
      for (final cr in base.credits)
        (
          c.person(cr.personId).name,
          cr.role,
          CreditState.accepted,
          null as String?,
        ),
      for (final a in people)
        if (a.credit != CreditState.none)
          (
            a.personId == null ? a.name! : c.person(a.personId!).name,
            a.creditLine ?? a.workingRole,
            a.credit,
            a.correction,
          ),
    ];
    final format = base.format.split(' · ');

    Widget section(String t, {Widget? sub, double top = 28}) => Padding(
      padding: EdgeInsets.only(top: top, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t, style: AppText.sectionTitle),
          if (sub != null)
            Padding(padding: const EdgeInsets.only(top: 3), child: sub),
        ],
      ),
    );

    Widget divided(List<Widget> rows) => Column(
      children: [
        for (final (i, r) in rows.indexed) ...[
          if (i > 0) Divider(height: 1, color: AppColors.line),
          r,
        ],
      ],
    );

    final pendingHouse = ref.watch(pendingHousesProvider).contains(orgId);
    final member = ref.watch(membershipsProvider).any((m) => m.orgId == orgId);
    final insets = MediaQuery.paddingOf(context);
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: ListView(
        padding: EdgeInsets.only(top: insets.top, bottom: 48 + insets.bottom),
        children: [
          NavBar(
            actions: [
              if (base.shared)
                TextButton(
                  onPressed: () => context.push(Paths.project(id)),
                  child: Text(
                    'View public page',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppColors.text,
                    ),
                  ),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (base.poster) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(22),
                    child: AspectRatio(
                      aspectRatio: 16 / 10,
                      child: AppPhoto(base.media),
                    ),
                  ),
                  const SizedBox(height: 18),
                ] else
                  const SizedBox(height: 24),
                Text(
                  [
                    ...format.map(
                      (f) => f
                          .replaceAll(' film', '')
                          .replaceAll('Web series', 'Series')
                          .replaceAll('Docuseries', 'Documentary'),
                    ),
                    stage,
                  ].join(' · '),
                  style: TextStyle(fontSize: 15, color: AppColors.text2),
                ),
                const SizedBox(height: 4),
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w600,
                    height: 1.05,
                  ),
                ),
                Row(
                  children: [
                    Icon(
                      base.shared ? LucideIcons.globe : LucideIcons.lock,
                      size: 14,
                      color: AppColors.text2,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      base.shared ? 'Public as $title' : 'Private project',
                      style: TextStyle(fontSize: 15, color: AppColors.text2),
                    ),
                  ],
                ),
                if (!mine) ...[
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          member
                              ? "You're viewing as yourself."
                              : "You're viewing as yourself. Only ${house.name} can make changes.",
                          style: AppText.meta.copyWith(fontSize: 14),
                        ),
                      ),
                      if (member)
                        AppButton(
                          'Switch to ${house.name}',
                          size: ButtonSize.s,
                          variant: ButtonVariant.plain,
                          onTap: () => switchActing(context, ref, orgId),
                        ),
                    ],
                  ),
                ],
                if (pendingHouse) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Verification pending. You can prepare this project privately; opening roles, sharing and credits unlock once Art and Artist verifies ${house.name}.',
                    style: AppText.meta.copyWith(fontSize: 14),
                  ),
                ],
                if (!base.shared) ...[
                  const SizedBox(height: 21),
                  DashedBox(
                    color: AppColors.text.withValues(alpha: 0.25),
                    fill: AppColors.tint,
                    padding: const EdgeInsets.all(17),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Not announced',
                          style: TextStyle(
                            fontSize: 17,
                            height: 1.3,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Share when you’re ready.',
                          style: TextStyle(
                            fontSize: 15,
                            height: 1.35,
                            color: AppColors.text2,
                          ),
                        ),
                        const SizedBox(height: 18),
                        AppButton(
                          'Share on Art and Artist',
                          onTap: mine && !pendingHouse
                              ? () => showShareProjectSheet(context, id)
                              : null,
                        ),
                      ],
                    ),
                  ),
                ],
                section(
                  'Trailers and teasers',
                  top: base.shared ? 44 : 28,
                  sub: Text(
                    base.shared
                        ? 'One version per language. Drafts stay here; published versions show on the public page.'
                        : 'One version per language. Drafts stay here; published versions show on the public page once the project is shared.',
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.4,
                      color: AppColors.text2,
                    ),
                  ),
                ),
                const SizedBox(height: 3),
                Align(
                  alignment: Alignment.centerLeft,
                  child: AppButton(
                    'Add trailer or teaser',
                    icon: LucideIcons.plus,
                    variant: ButtonVariant.outline,
                    onTap: mine
                        ? () => showToast(
                            context,
                            'Trailer upload arrives with media storage',
                          )
                        : null,
                  ),
                ),
                if (roles.isNotEmpty || mine) ...[
                  section('Roles'),
                  divided([
                    for (final o in roles)
                      ProjectRoleRow(
                        role: o,
                        house: house.name,
                        private: private.contains(o.id),
                        closed: closed[o.id],
                        interested: interests
                            .where((i) => i.opportunityId == o.id)
                            .length,
                        onTap: mine
                            ? () => showRoleMenu(
                                context,
                                ref,
                                role: o,
                                orgId: orgId,
                              )
                            : () => context.push(Paths.opportunity(o.id)),
                        onAction:
                            mine &&
                                private.contains(o.id) &&
                                closed[o.id] == null
                            ? () => confirmOpenRole(context, ref, o)
                            : () => context.push(Paths.opportunity(o.id)),
                      ),
                  ]),
                  if (roles.isEmpty)
                    Text(
                      'No roles yet.',
                      style: TextStyle(fontSize: 15, color: AppColors.text2),
                    ),
                  if (mine) ...[
                    AppButton(
                      'Add role',
                      icon: LucideIcons.plus,
                      expand: true,
                      variant: ButtonVariant.outline,
                      onTap: () => showAddRoleSheet(
                        context,
                        project: base,
                        orgId: orgId,
                      ),
                    ),
                  ],
                ],
                section(
                  'People on this project',
                  sub: privateNote('Private associations'),
                ),
                divided([
                  for (final a in people)
                    InkWell(
                      onTap: mine
                          ? () => showAssociationSheet(
                              context,
                              ref,
                              a: a,
                              orgId: orgId,
                            )
                          : null,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        child: Row(
                          children: [
                            if (a.personId != null)
                              PartyAvatar(a.personId!, size: 40)
                            else
                              Container(
                                width: 40,
                                height: 40,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: AppColors.surface2,
                                  shape: BoxShape.circle,
                                ),
                                child: Text(
                                  a.name![0],
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    a.personId == null
                                        ? a.name!
                                        : c.person(a.personId!).name,
                                    style: const TextStyle(
                                      fontSize: 17,
                                      height: 1.3,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    a.workingRole,
                                    style: TextStyle(
                                      fontSize: 15,
                                      height: 1.35,
                                      color: AppColors.text2,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            StatusPill(
                              a.onApp
                                  ? creditLabel(a.credit)
                                  : 'Not on Art and Artist',
                            ),
                          ],
                        ),
                      ),
                    ),
                ]),
                if (people.isEmpty)
                  Text(
                    'No one added yet.',
                    style: TextStyle(fontSize: 15, color: AppColors.text2),
                  ),
                if (mine) ...[
                  AppButton(
                    'Add person',
                    icon: LucideIcons.plus,
                    expand: true,
                    variant: ButtonVariant.outline,
                    onTap: () => showAddPersonSheet(
                      context,
                      projectId: id,
                      orgId: orgId,
                    ),
                  ),
                ],
                section('Credits'),
                if (credits.isEmpty)
                  Text(
                    'No credits issued yet.',
                    style: TextStyle(fontSize: 15, color: AppColors.text2),
                  )
                else
                  divided([
                    for (final (name, line, state, correction) in credits)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    name,
                                    style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    line,
                                    style: TextStyle(
                                      fontSize: 15,
                                      color: AppColors.text2,
                                    ),
                                  ),
                                  if (correction != null)
                                    Text(
                                      correction,
                                      style: TextStyle(
                                        fontSize: 14,
                                        color: AppColors.danger,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            StatusPill(
                              creditLabel(state),
                              strong: state == CreditState.accepted,
                            ),
                          ],
                        ),
                      ),
                  ]),
                section('Details'),
                Group(
                  outlined: true,
                  note: base.shared
                      ? 'Changes to these show on the public page.'
                      : 'Private until you share.',
                  children: [
                    for (final (label, value) in [
                      ('Public title', base.shared ? title : 'Not set'),
                      ('Logline', logline.isEmpty ? 'Not set' : 'Added'),
                      ('Artwork', base.poster ? 'Added' : 'Not set'),
                      ('Stage', stage),
                    ])
                      GroupRow(
                        label: label,
                        value: value,
                        onTap: mine
                            ? () => showProjectDetailsSheet(context, id)
                            : null,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A role on a project's workspace: who sees it, and open or view.
class ProjectRoleRow extends StatelessWidget {
  const ProjectRoleRow({
    required this.role,
    required this.house,
    required this.private,
    required this.closed,
    required this.interested,
    required this.onTap,
    required this.onAction,
    super.key,
  });

  final Opportunity role;
  final String house;
  final bool private;
  final String? closed;
  final int interested;
  final VoidCallback onTap;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final status = closed != null
        ? 'Closed · $closed'
        : private
        ? 'Only $house'
        : 'Open on Art and Artist${interested > 0 ? ' · $interested interested' : ''}';
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    role.role,
                    style: const TextStyle(
                      fontSize: 17,
                      height: 1.3,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Row(
                    children: [
                      Icon(
                        closed != null
                            ? LucideIcons.circleX
                            : private
                            ? LucideIcons.lock
                            : LucideIcons.globe,
                        size: 14,
                        color: AppColors.text2,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          status,
                          style: TextStyle(
                            fontSize: 15,
                            height: 1.35,
                            color: AppColors.text2,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            if (closed == null)
              AppButton(
                private ? 'Open on Art and Artist' : 'View',
                size: ButtonSize.s,
                variant: ButtonVariant.outline,
                onTap: onAction,
              ),
          ],
        ),
      ),
    );
  }
}
