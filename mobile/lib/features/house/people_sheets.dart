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
import '../inbox/inbox_sheets.dart';

const departments = [
  'Direction',
  'Production',
  'Camera',
  'Lighting',
  'Sound',
  'Art',
  'Costume',
  'Hair and make-up',
  'Editing',
  'Colour',
  'Cast',
];

String creditLabel(CreditState s) => switch (s) {
  CreditState.none => 'Added',
  CreditState.proposed => 'Credit sent',
  CreditState.accepted => 'Public credit',
  CreditState.correction => 'Correction asked',
};

/// Pick someone on Art and Artist, or add them privately (`Add person`).
/// [orgId] is the house, or for an independent project its owner: people
/// never issue credits, so an independent project only adds people.
Future<void> showAddPersonSheet(
  BuildContext context, {
  required String projectId,
  required String orgId,
}) => showAppSheet<void>(
  context,
  title: 'Add person',
  tall: true,
  scrolls: false,
  padding: EdgeInsets.zero,
  builder: (_) =>
      _AddPerson(projectId: projectId, orgId: orgId, outer: context),
);

class _AddPerson extends ConsumerStatefulWidget {
  const _AddPerson({
    required this.projectId,
    required this.orgId,
    required this.outer,
  });

  final String projectId;
  final String orgId;
  final BuildContext outer;

  @override
  ConsumerState<_AddPerson> createState() => _AddPersonState();
}

class _AddPersonState extends ConsumerState<_AddPerson> {
  String _q = '';
  String? _personId;
  bool _private = false;
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _role = TextEditingController();
  final _line = TextEditingController();
  String _dept = 'Camera';
  bool _issue = false;

  @override
  void initState() {
    super.initState();
    for (final c in [_name, _role]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _phone, _role, _line]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = ref.watch(catalogProvider);
    final already = {
      for (final a in ref.watch(associationsProvider))
        if (a.projectId == widget.projectId) a.personId,
    };
    final bottom = MediaQuery.paddingOf(context).bottom;

    final own = !c.isOrg(widget.orgId);

    // Step 2: role details for the chosen person.
    if (_personId != null || _private) {
      final verified =
          !own &&
          c.org(widget.orgId).verified &&
          !ref.watch(pendingHousesProvider).contains(widget.orgId);
      final who = _personId == null
          ? _name.text.trim()
          : c.person(_personId!).name;
      final ready =
          _role.text.trim().isNotEmpty &&
          (_personId != null || _name.text.trim().isNotEmpty);
      return ListView(
        padding: EdgeInsets.fromLTRB(
          AppSpace.gutter,
          0,
          AppSpace.gutter,
          24 + bottom,
        ),
        children: [
          if (_personId != null)
            Row(
              children: [
                PartyAvatar(_personId!, size: 44),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    who,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() => _personId = null),
                  child: Text(
                    'Change',
                    style: TextStyle(color: AppColors.text),
                  ),
                ),
              ],
            )
          else ...[
            Text(
              own
                  ? "This stays inside your project. It doesn't create an Art and Artist profile, can't be found in search and can't be credited until they join."
                  : 'Private record. No public profile or credit until they join.',
              style: AppText.meta.copyWith(fontSize: 14),
            ),
            const SizedBox(height: 14),
            const FieldLabel('Name'),
            AppField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
            ),
            const SizedBox(height: 14),
            const FieldLabel(
              'Phone (optional, to invite them to Art and Artist)',
            ),
            AppField(controller: _phone, keyboardType: TextInputType.phone),
          ],
          const SizedBox(height: 18),
          const FieldLabel('Working role'),
          AppField(controller: _role, hint: 'e.g. 1st AC'),
          const SizedBox(height: 6),
          Text(
            "You can change this any time. It isn't their credit.",
            style: AppText.small,
          ),
          const SizedBox(height: 18),
          const FieldLabel('Department'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final d in departments)
                PillChip(
                  label: d,
                  on: _dept == d,
                  onTap: () => setState(() => _dept = d),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            _personId == null
                ? 'Only your ${own ? 'project' : 'house'} sees this.'
                : '${who.split(' ').first} is told privately that ${own ? 'you' : c.org(widget.orgId).name} added them. Nothing becomes public.',
            style: AppText.small,
          ),
          if (_personId != null && !own) ...[
            const SizedBox(height: 18),
            SwitchRow(
              label: 'Issue a credit now',
              detail: verified
                  ? '$who accepts it before it shows anywhere.'
                  : 'Available once the house is verified.',
              value: _issue && verified,
              onChanged: verified ? (v) => setState(() => _issue = v) : (_) {},
            ),
            if (_issue && verified) ...[
              const SizedBox(height: 12),
              const FieldLabel('Credit line'),
              AppField(controller: _line, hint: 'Exactly as it should read'),
            ],
          ],
          const SizedBox(height: 24),
          AppButton(
            _issue && verified ? 'Add and issue credit' : 'Add to project',
            size: ButtonSize.l,
            expand: true,
            onTap: !ready
                ? null
                : () {
                    final line = _line.text.trim().isEmpty
                        ? _role.text.trim()
                        : _line.text.trim();
                    ref
                        .read(associationsProvider.notifier)
                        .add(
                          projectId: widget.projectId,
                          personId: _personId,
                          name: _personId == null ? _name.text.trim() : null,
                          phone: _personId == null
                              ? switch (_phone.text.replaceAll(
                                  RegExp(r'\D'),
                                  '',
                                )) {
                                  '' => null,
                                  final d =>
                                    d.length > 10
                                        ? d.substring(d.length - 10)
                                        : d,
                                }
                              : null,
                          workingRole: _role.text.trim(),
                          department: _dept,
                          creditLine: _issue && verified ? line : null,
                        );
                    Navigator.pop(context);
                    showToast(
                      widget.outer,
                      _issue && verified
                          ? 'Added. $who has a credit to accept.'
                          : own
                          ? _personId == null
                                ? '$who added privately'
                                : "$who added. They've been told privately."
                          : '$who added to the project',
                    );
                  },
          ),
        ],
      );
    }

    // Step 1: search.
    final q = _q.trim().toLowerCase();
    final people = [
      for (final p in c.people)
        if (!already.contains(p.id) &&
            (q.isEmpty ||
                p.name.toLowerCase().contains(q) ||
                p.role.toLowerCase().contains(q)))
          p,
    ];
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.gutter,
            0,
            AppSpace.gutter,
            12,
          ),
          child: SearchField(
            hint: 'Search people on Art and Artist',
            onChanged: (v) => setState(() => _q = v),
          ),
        ),
        Expanded(
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              AppSpace.gutter,
              0,
              AppSpace.gutter,
              16 + bottom,
            ),
            children: [
              Group(
                children: [
                  for (final p in people.take(6))
                    GroupRow(
                      leading: Avatar(p.photo, size: 36, initials: p.initials),
                      label: p.name,
                      detail: [
                        p.role,
                        p.city,
                      ].where((s) => s.isNotEmpty).join(' · '),
                      onTap: () => setState(() {
                        _personId = p.id;
                        _role.text = p.role;
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              AppButton(
                'Not on Art and Artist? Add them privately',
                variant: ButtonVariant.plain,
                onTap: () => setState(() => _private = true),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// What the house can do with someone on a project: credit, message, remove.
Future<void> showAssociationSheet(
  BuildContext context,
  WidgetRef ref, {
  required Association a,
  required String orgId,
}) {
  final c = ref.read(catalogProvider);
  final who = a.personId == null ? a.name! : c.person(a.personId!).name;
  final own = !c.isOrg(orgId);
  final house = c.org(orgId);
  final verified =
      house.verified && !ref.read(pendingHousesProvider).contains(orgId);
  final line = TextEditingController(text: a.creditLine ?? a.workingRole);
  return showAppSheet<void>(
    context,
    title: who,
    builder: (sheet) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Group(
          children: [
            GroupRow(label: 'Working role', value: a.workingRole),
            GroupRow(label: 'Department', value: a.department),
            GroupRow(label: 'Credit', value: creditLabel(a.credit)),
          ],
        ),
        if (a.correction != null) ...[
          const SizedBox(height: 10),
          Text(
            '$who asked: ${a.correction}',
            style: TextStyle(fontSize: 14, height: 1.4, color: AppColors.text2),
          ),
        ],
        const SizedBox(height: 18),
        if (own)
          Text(
            a.onApp
                ? "Credits for independent projects aren't available yet"
                : 'Can be credited once they join Art and Artist',
            style: TextStyle(fontSize: 14, height: 1.4, color: AppColors.text2),
          )
        else if (!a.onApp)
          Text(
            'Can be credited once they join Art and Artist',
            style: TextStyle(fontSize: 14, height: 1.4, color: AppColors.text2),
          )
        else if (a.credit == CreditState.accepted)
          Text(
            "Credit accepted. It's part of ${who.split(' ').first}'s record: it can't be removed or edited, only amended at their request.",
            style: TextStyle(fontSize: 14, height: 1.4, color: AppColors.text2),
          )
        else if (!verified)
          Text(
            'Credits unlock once Art and Artist verifies ${house.name}',
            style: TextStyle(fontSize: 14, height: 1.4, color: AppColors.text2),
          )
        else ...[
          FieldLabel(
            a.credit == CreditState.correction
                ? 'Corrected credit line'
                : 'Credit line',
          ),
          AppField(controller: line, hint: 'Exactly as it should read'),
          const SizedBox(height: 12),
          AppButton(
            a.credit == CreditState.none
                ? 'Issue credit'
                : 'Issue corrected credit',
            size: ButtonSize.l,
            onTap: () {
              ref
                  .read(associationsProvider.notifier)
                  .issueCredit(
                    a.id,
                    line.text.trim().isEmpty ? a.workingRole : line.text.trim(),
                  );
              Navigator.pop(sheet);
              showToast(
                context,
                'Credit sent. $who accepts it before it shows.',
              );
            },
          ),
        ],
        const SizedBox(height: 10),
        if (a.onApp)
          AppButton(
            'View profile',
            variant: ButtonVariant.outline,
            onTap: () {
              Navigator.pop(sheet);
              context.push(Paths.person(a.personId!));
            },
          ),
        const SizedBox(height: 6),
        AppButton(
          'Remove from project',
          variant: ButtonVariant.plain,
          onTap: a.credit == CreditState.accepted
              ? null
              : () {
                  Navigator.pop(sheet);
                  final project = c.project(a.projectId).title;
                  showAppSheet<void>(
                    context,
                    title: 'Remove $who from $project?',
                    builder: (confirm) => Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Their working role${a.credit == CreditState.none ? '' : ' and the pending credit'} on this project go with them. You can add them again later.',
                          style: AppText.meta,
                        ),
                        const SizedBox(height: 16),
                        AppButton(
                          'Keep ${who.split(' ').first}',
                          size: ButtonSize.l,
                          variant: ButtonVariant.secondary,
                          onTap: () => Navigator.pop(confirm),
                        ),
                        const SizedBox(height: 10),
                        AppButton(
                          'Remove',
                          size: ButtonSize.l,
                          variant: ButtonVariant.danger,
                          onTap: () {
                            ref
                                .read(associationsProvider.notifier)
                                .remove(a.id);
                            Navigator.pop(confirm);
                            showToast(context, '$who removed from the project');
                          },
                        ),
                      ],
                    ),
                  );
                },
        ),
      ],
    ),
  );
}

/// Credit status pill (`Added`, `Not on Ana`).
class StatusPill extends StatelessWidget {
  const StatusPill(this.text, {this.strong = false, super.key});

  final String text;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: strong ? AppColors.actionTint : AppColors.fill,
        borderRadius: BorderRadius.circular(AppRadii.pill),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: strong ? AppColors.text : AppColors.text2,
        ),
      ),
    );
  }
}

/// Lock icon used for private house data.
Widget privateNote(String text) => Row(
  children: [
    Icon(LucideIcons.lock, size: 13, color: AppColors.text2),
    const SizedBox(width: 5),
    Text(text, style: TextStyle(fontSize: 14, color: AppColors.text2)),
  ],
);
