import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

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
import '../../data/world.dart';
import '../inbox/inbox_sheets.dart' show SearchField;

/// The people at a house (`houseList`): the owner invites and removes
/// them; anyone else can leave.
class HouseMembersScreen extends ConsumerWidget {
  const HouseMembersScreen(this.orgId, {super.key});

  final String orgId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(catalogProvider);
    final house = c.org(orgId);
    final me = ref
        .watch(membershipsProvider)
        .where((m) => m.orgId == orgId)
        .firstOrNull;
    final team = ref.watch(houseTeamProvider(orgId));
    final members = team.value ?? const <TeamMember>[];
    final invited =
        ref.watch(houseInvitesProvider(orgId)).value ?? const <TeamMember>[];
    final owner =
        me?.owner == true ||
        members.any((t) => t.owner && t.personId == c.viewer.id);
    return PageScaffold(
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          AppSpace.gutter,
          0,
          AppSpace.gutter,
          32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 16, top: 4),
            child: Text(
              house.name,
              style: const TextStyle(
                fontSize: 34,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.34,
              ),
            ),
          ),
          if (team.isLoading && members.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator.adaptive()),
            )
          else
            Group(
              title: 'Team',
              note:
                  'Everyone here can act for ${house.name}. Only people marked '
                  '"Can issue credits" can credit others. Only the owner adds '
                  'or removes people; people join when they accept the '
                  'invitation.',
              children: [
                for (final t in members)
                  GroupRow(
                    leading: PartyAvatar(t.personId, size: 36),
                    label: t.personId == c.viewer.id
                        ? '${c.person(t.personId).name} (you)'
                        : c.person(t.personId).name,
                    detail: [
                      if (t.owner) 'Owner',
                      if (t.title.isNotEmpty && t.title != 'Owner') t.title,
                      if (t.canIssueCredits) 'Can issue credits',
                    ].join(' · '),
                    chevron: owner && !t.owner,
                    onTap: owner && !t.owner
                        ? () => _confirmRemove(context, ref, t, house.name)
                        : null,
                  ),
              ],
            ),
          if (invited.isNotEmpty) ...[
            const SizedBox(height: 16),
            Group(
              title: 'Invited',
              note: "They'll join when they accept.",
              children: [
                for (final t in invited)
                  GroupRow(
                    leading: PartyAvatar(t.personId, size: 36),
                    label: c.person(t.personId).name,
                    detail: [
                      'Invited',
                      if (t.title.isNotEmpty) t.title,
                    ].join(' · '),
                    chevron: owner,
                    onTap: owner
                        ? () => _confirmRemove(
                            context,
                            ref,
                            t,
                            house.name,
                            invite: true,
                          )
                        : null,
                  ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          if (owner)
            AppButton(
              'Invite someone',
              icon: LucideIcons.userPlus,
              variant: ButtonVariant.outline,
              onTap: () => showAppSheet<void>(
                context,
                title: 'Invite to ${house.name}',
                tall: true,
                scrolls: false,
                padding: EdgeInsets.zero,
                builder: (_) => _AddMember(
                  orgId: orgId,
                  outer: context,
                  already: {
                    for (final t in [...members, ...invited]) t.personId,
                  },
                ),
              ),
            ),
          const SizedBox(height: 28),
          if (me != null && !owner)
            AppButton(
              'Leave ${house.name}',
              variant: ButtonVariant.danger,
              onTap: () {
                ref.read(actingProvider.notifier).set('self');
                ref.read(membershipsProvider.notifier).leave(orgId);
                context.pop();
                showToast(context, 'You left ${house.name}');
              },
            )
          else if (owner)
            Text(
              "You own ${house.name}, so you can't leave it. To hand it "
              'over, contact Art and Artist support.',
              style: AppText.meta,
            ),
        ],
      ),
    );
  }

  void _confirmRemove(
    BuildContext context,
    WidgetRef ref,
    TeamMember t,
    String house, {
    bool invite = false,
  }) {
    final name = ref.read(catalogProvider).person(t.personId).name;
    showAppSheet<void>(
      context,
      title: invite
          ? 'Withdraw the invitation to $name?'
          : 'Remove $name from $house?',
      builder: (sheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            invite
                ? "They won't be able to join $house with it."
                : "They'll no longer act for $house. What they did for the "
                      'house stays with it.',
            style: AppText.meta,
          ),
          const SizedBox(height: 16),
          AppButton(
            invite ? 'Withdraw' : 'Remove',
            size: ButtonSize.l,
            variant: ButtonVariant.danger,
            onTap: () async {
              Navigator.pop(sheet);
              try {
                await changeTeam(ref, orgId, t.personId, add: false);
                if (context.mounted) {
                  showToast(
                    context,
                    invite ? 'Invitation withdrawn' : '$name removed',
                  );
                }
              } catch (_) {
                if (context.mounted) {
                  showToast(context, "Couldn't remove $name. Try again.");
                }
              }
            },
          ),
          AppButton(
            'Cancel',
            variant: ButtonVariant.plain,
            onTap: () => Navigator.pop(sheet),
          ),
        ],
      ),
    );
  }
}

/// Find someone on Art and Artist and invite them to the team.
class _AddMember extends ConsumerStatefulWidget {
  const _AddMember({
    required this.orgId,
    required this.outer,
    required this.already,
  });

  final String orgId;
  final BuildContext outer;
  final Set<String> already;

  @override
  ConsumerState<_AddMember> createState() => _AddMemberState();
}

class _AddMemberState extends ConsumerState<_AddMember> {
  String _q = '';
  String? _personId;
  final _title = TextEditingController();
  bool _canIssue = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _title.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final name = ref.read(catalogProvider).person(_personId!).name;
    setState(() => _busy = true);
    try {
      await changeTeam(
        ref,
        widget.orgId,
        _personId!,
        add: true,
        title: _title.text.trim(),
        canIssue: _canIssue,
      );
      if (!mounted) return;
      Navigator.pop(context);
      if (widget.outer.mounted) {
        showToast(
          widget.outer,
          'Invitation sent. $name joins when they accept.',
        );
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      if (widget.outer.mounted) {
        showToast(widget.outer, "Couldn't invite $name. Try again.");
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = ref.watch(catalogProvider);
    final bottom = MediaQuery.paddingOf(context).bottom;
    if (_personId case final id?) {
      final p = c.person(id);
      return ListView(
        padding: EdgeInsets.fromLTRB(
          AppSpace.gutter,
          0,
          AppSpace.gutter,
          24 + bottom,
        ),
        children: [
          Row(
            children: [
              PartyAvatar(id, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  p.name,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => setState(() => _personId = null),
                child: Text('Change', style: TextStyle(color: AppColors.text)),
              ),
            ],
          ),
          const SizedBox(height: 18),
          const FieldLabel('Their role at the house'),
          AppField(controller: _title, hint: 'e.g. Line Producer'),
          const SizedBox(height: 18),
          SwitchRow(
            label: 'Can issue credits',
            detail: "They can credit people on the house's projects.",
            value: _canIssue,
            onChanged: (v) => setState(() => _canIssue = v),
          ),
          const SizedBox(height: 10),
          Text(
            'They get an invitation, and can act for the house once they '
            'accept it.',
            style: AppText.small,
          ),
          const SizedBox(height: 24),
          AppButton(
            'Send invitation',
            size: ButtonSize.l,
            expand: true,
            onTap: _busy || _title.text.trim().isEmpty ? null : _add,
          ),
        ],
      );
    }
    final q = _q.trim().toLowerCase();
    final people = [
      for (final p in c.people)
        if (!widget.already.contains(p.id) &&
            p.id != c.viewer.id &&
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
            onChanged: (v) {
              setState(() => _q = v);
              ref.read(worldProvider.notifier).search(v);
            },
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
                  for (final p in people.take(20))
                    GroupRow(
                      leading: Avatar(p.photo, size: 36, initials: p.initials),
                      label: p.name,
                      detail: [
                        p.role,
                        p.city,
                      ].where((s) => s.isNotEmpty).join(' · '),
                      onTap: () => setState(() {
                        _personId = p.id;
                        _title.text = p.role;
                      }),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
