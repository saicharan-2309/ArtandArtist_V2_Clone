import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/router/routes.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/dashed_box.dart';
import '../../core/widgets/group_list.dart';
import '../../core/widgets/nav_bar.dart';
import '../../core/widgets/party.dart';
import '../../data/catalog.dart';
import '../../data/house.dart';
import '../../data/models.dart';
import '../house/house_project_screen.dart' show ProjectRoleRow;
import '../house/people_sheets.dart';
import '../house/project_sheets.dart';
import '../house/role_sheets.dart';

/// An independent project as the person who started it runs it
/// (`hproject` for a personal project): private until shared, with its
/// details, roles and the people on it.
class IndependentProjectScreen extends ConsumerWidget {
  const IndependentProjectScreen(this.id, {super.key});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(catalogProvider);
    final p = c.project(id);
    final ownerId = p.ownerId ?? c.viewer.id;
    final owner = c.person(ownerId).name;
    final mine = ownerId == c.viewer.id;
    final private = ref.watch(privateRolesProvider);
    final closed = ref.watch(closedRolesProvider);
    final interests = ref.watch(houseInterestsProvider);
    bool onThis(Opportunity o) =>
        o.orgId == null &&
        (o.authorId == null || o.authorId == ownerId) &&
        {
          p.title,
          p.workingTitle,
        }.any((t) => o.project == t || o.project.startsWith('$t '));
    final roles = [
      for (final o in c.opportunities)
        if (onThis(o)) o,
    ];
    final people = ref
        .watch(associationsProvider)
        .where((a) => a.projectId == id)
        .toList();
    final publicTitle = p.title == p.workingTitle && !p.shared ? null : p.title;
    final parts = p.format.split(' · ');
    final format = [formatName(parts.first), ...parts.skip(1)];
    final meta = TextStyle(fontSize: 15, height: 1.35, color: AppColors.text2);

    Widget section(String t, {Widget? sub}) => Padding(
      padding: EdgeInsets.only(top: 28, bottom: sub == null ? 8 : 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t, style: AppText.sectionTitle),
          if (sub != null)
            Padding(padding: const EdgeInsets.only(top: 4), child: sub),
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

    final insets = MediaQuery.paddingOf(context);
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: ListView(
        padding: EdgeInsets.only(top: insets.top, bottom: 48 + insets.bottom),
        children: [
          NavBar(
            actions: [
              if (p.shared)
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
                const SizedBox(height: 8),
                Text(
                  [...format, p.stage].join(' · '),
                  style: TextStyle(fontSize: 15, color: AppColors.text2),
                ),
                const SizedBox(height: 4),
                Text(
                  p.workingTitle,
                  style: const TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w600,
                    height: 1.05,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(
                      p.shared ? LucideIcons.globe : LucideIcons.lock,
                      size: 14,
                      color: AppColors.text2,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        p.shared
                            ? 'Shared on Art and Artist as "${p.title}"'
                            : 'Only $owner can see this project',
                        style: TextStyle(fontSize: 15, color: AppColors.text2),
                      ),
                    ),
                  ],
                ),
                if (!mine) ...[
                  const SizedBox(height: 14),
                  Text(
                    "You're viewing as yourself. Only $owner can make changes.",
                    style: AppText.meta.copyWith(fontSize: 14),
                  ),
                ],
                if (!p.shared) ...[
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
                          "Add details and roles privately. Share when you're ready, and you'll see exactly what becomes public.",
                          style: meta,
                        ),
                        const SizedBox(height: 18),
                        AppButton(
                          'Share on Art and Artist',
                          onTap: mine
                              ? () => showShareProjectSheet(context, id)
                              : null,
                        ),
                      ],
                    ),
                  ),
                ],
                section('Details'),
                Group(
                  outlined: true,
                  note: p.shared
                      ? 'Changes to these show on the public page.'
                      : 'Private until you share.',
                  children: [
                    for (final (label, value) in [
                      ('Public title', publicTitle ?? 'Not set'),
                      ('Logline', p.logline.isEmpty ? 'Not set' : 'Added'),
                      ('Artwork', p.poster ? 'Added' : 'Not set'),
                      ('Stage', p.stage),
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
                if (!p.isReleased || roles.isNotEmpty) ...[
                  section('Roles'),
                  divided([
                    for (final o in roles)
                      ProjectRoleRow(
                        role: o,
                        house: owner,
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
                                orgId: ownerId,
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
                  if (roles.isEmpty) Text('No roles yet.', style: meta),
                  const SizedBox(height: 8),
                  AppButton(
                    'Add role',
                    icon: LucideIcons.plus,
                    expand: true,
                    variant: ButtonVariant.outline,
                    onTap: mine
                        ? () => showAddRoleSheet(
                            context,
                            project: p,
                            orgId: ownerId,
                          )
                        : null,
                  ),
                ],
                section(
                  'On this project',
                  sub: Text(
                    "Private to $owner and each person. Being added isn't a credit. Issue a credit when it's earned.",
                    style: meta,
                  ),
                ),
                divided([
                  for (final a in people)
                    InkWell(
                      onTap: mine
                          ? () => showAssociationSheet(
                              context,
                              ref,
                              a: a,
                              orgId: ownerId,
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
                                  style: const TextStyle(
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
                                  Text(a.workingRole, style: meta),
                                ],
                              ),
                            ),
                            StatusPill(
                              a.onApp ? 'Added' : 'Not on Art and Artist',
                            ),
                          ],
                        ),
                      ),
                    ),
                ]),
                if (people.isEmpty) Text('No one added yet.', style: meta),
                const SizedBox(height: 8),
                AppButton(
                  'Add person',
                  icon: LucideIcons.plus,
                  expand: true,
                  variant: ButtonVariant.outline,
                  onTap: mine
                      ? () => showAddPersonSheet(
                          context,
                          projectId: id,
                          orgId: ownerId,
                        )
                      : null,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
