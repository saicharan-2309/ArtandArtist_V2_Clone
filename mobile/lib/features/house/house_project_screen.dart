import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/router/routes.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_photo.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/form_bits.dart';
import '../../core/widgets/group_list.dart';
import '../../core/widgets/nav_bar.dart';
import '../../core/widgets/party.dart';
import '../../data/catalog.dart';
import '../../data/house.dart';
import '../../data/models.dart';
import 'people_sheets.dart';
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

    Widget section(String t, {Widget? sub}) => Padding(
      padding: const EdgeInsets.only(top: 32, bottom: 10),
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

    return PageScaffold(
      actions: [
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
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          AppSpace.gutter,
          4,
          AppSpace.gutter,
          32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadii.l),
            child: SizedBox(height: 220, child: AppPhoto(base.media)),
          ),
          const SizedBox(height: 14),
          Text(
            [
              ...format.map((f) => f.replaceAll(' film', '')),
              stage,
            ].join(' · '),
            style: TextStyle(fontSize: 15, color: AppColors.text2),
          ),
          const SizedBox(height: 2),
          Text(
            title,
            style: const TextStyle(
              fontSize: 30,
              fontWeight: FontWeight.w600,
              height: 1.15,
            ),
          ),
          const SizedBox(height: 2),
          Row(
            children: [
              Icon(LucideIcons.globe, size: 14, color: AppColors.text2),
              const SizedBox(width: 6),
              Text(
                'Public as $title',
                style: TextStyle(fontSize: 15, color: AppColors.text2),
              ),
            ],
          ),
          if (!mine) ...[
            const SizedBox(height: 14),
            Text(
              "You're viewing as yourself. Only ${house.name} can make changes.",
              style: AppText.meta.copyWith(fontSize: 14),
            ),
          ],
          section(
            'Trailers and teasers',
            sub: Text(
              'One version per language. Drafts stay here; published versions show on the public page.',
              style: TextStyle(
                fontSize: 15,
                height: 1.4,
                color: AppColors.text2,
              ),
            ),
          ),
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
                _RoleRow(
                  role: o,
                  house: house.name,
                  private: private.contains(o.id),
                  closed: closed[o.id],
                  interested: interests
                      .where((i) => i.opportunityId == o.id)
                      .length,
                  onTap: mine
                      ? () => showRoleMenu(context, ref, role: o, orgId: orgId)
                      : () => context.push(Paths.opportunity(o.id)),
                  onAction:
                      mine && private.contains(o.id) && closed[o.id] == null
                      ? () {
                          ref.read(privateRolesProvider.notifier).toggle(o.id);
                          showToast(
                            context,
                            '${o.role} is open on Art and Artist',
                          );
                        }
                      : () => context.push(Paths.opportunity(o.id)),
                ),
            ]),
            if (mine) ...[
              const SizedBox(height: 12),
              AppButton(
                'Add role',
                icon: LucideIcons.plus,
                expand: true,
                variant: ButtonVariant.outline,
                onTap: () =>
                    showAddRoleSheet(context, project: base, orgId: orgId),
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
                    ? () =>
                          showAssociationSheet(context, ref, a: a, orgId: orgId)
                    : null,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    children: [
                      if (a.personId != null)
                        PartyAvatar(a.personId!, size: 44)
                      else
                        Container(
                          width: 44,
                          height: 44,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: AppColors.fill,
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            a.name![0],
                            style: TextStyle(
                              fontSize: 16,
                              color: AppColors.text2,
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
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              a.workingRole,
                              style: TextStyle(
                                fontSize: 15,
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
            const SizedBox(height: 12),
            AppButton(
              'Add person',
              icon: LucideIcons.plus,
              expand: true,
              variant: ButtonVariant.outline,
              onTap: () =>
                  showAddPersonSheet(context, projectId: id, orgId: orgId),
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
            note: 'Changes to these show on the public page.',
            children: [
              GroupRow(
                label: 'Public title',
                value: title,
                onTap: mine
                    ? () => _editText(
                        context,
                        ref,
                        label: 'Public title',
                        initial: title,
                        save: (v) => ProjectEdit(title: v),
                      )
                    : null,
              ),
              GroupRow(
                label: 'Logline',
                value: logline.isEmpty ? 'Not added' : 'Added',
                onTap: mine
                    ? () => _editText(
                        context,
                        ref,
                        label: 'Logline',
                        initial: logline,
                        maxLines: 4,
                        save: (v) => ProjectEdit(logline: v),
                      )
                    : null,
              ),
              GroupRow(
                label: 'Artwork',
                value: 'Added',
                onTap: mine
                    ? () => showToast(
                        context,
                        'Artwork upload arrives with media storage',
                      )
                    : null,
              ),
              GroupRow(
                label: 'Stage',
                value: stage,
                onTap: mine ? () => _pickStage(context, ref, stage) : null,
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _editText(
    BuildContext context,
    WidgetRef ref, {
    required String label,
    required String initial,
    required ProjectEdit Function(String) save,
    int maxLines = 1,
  }) {
    final ctl = TextEditingController(text: initial);
    showAppSheet<void>(
      context,
      title: label,
      builder: (sheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppField(
            controller: ctl,
            autofocus: true,
            maxLines: maxLines,
            minLines: 1,
          ),
          const SizedBox(height: 16),
          AppButton(
            'Save',
            size: ButtonSize.l,
            onTap: () {
              if (ctl.text.trim().isNotEmpty) {
                ref
                    .read(projectEditsProvider.notifier)
                    .apply(id, save(ctl.text.trim()));
              }
              Navigator.pop(sheet);
              showToast(context, '$label updated');
            },
          ),
        ],
      ),
    );
  }

  void _pickStage(BuildContext context, WidgetRef ref, String current) {
    const stages = [
      'Development',
      'Pre-production',
      'Shooting',
      'Post-production',
      'Released',
    ];
    showAppSheet<void>(
      context,
      title: 'Stage',
      builder: (sheet) => Group(
        children: [
          for (final s in stages)
            GroupRow(
              label: s,
              selected: s == current,
              onTap: () {
                ref
                    .read(projectEditsProvider.notifier)
                    .apply(id, ProjectEdit(stage: s));
                Navigator.pop(sheet);
              },
            ),
        ],
      ),
    );
  }
}

class _RoleRow extends StatelessWidget {
  const _RoleRow({
    required this.role,
    required this.house,
    required this.private,
    required this.closed,
    required this.interested,
    required this.onTap,
    required this.onAction,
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
        padding: const EdgeInsets.symmetric(vertical: 12),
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
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Icon(
                        closed != null
                            ? LucideIcons.circleX
                            : private
                            ? LucideIcons.lock
                            : LucideIcons.globe,
                        size: 13,
                        color: AppColors.text2,
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          status,
                          style: TextStyle(
                            fontSize: 14,
                            color: AppColors.text2,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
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
