import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/format.dart';
import '../../core/router/routes.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/form_bits.dart';
import '../../core/widgets/group_list.dart';
import '../../core/widgets/nav_bar.dart';
import '../../data/catalog.dart';
import '../../data/house.dart';
import '../../data/models.dart';
import '../../data/user_content.dart';
import '../inbox/inbox_sheets.dart';

/// View, review interest, edit, change visibility or close a house role.
Future<void> showRoleMenu(
  BuildContext context,
  WidgetRef ref, {
  required Opportunity role,
  required String orgId,
}) {
  final private = ref.read(privateRolesProvider).contains(role.id);
  final closed = ref.read(closedRolesProvider).containsKey(role.id);
  final house = ref.read(catalogProvider).org(orgId).name;
  final interested = ref
      .read(houseInterestsProvider)
      .where((i) => i.opportunityId == role.id)
      .length;
  return showAppSheet<void>(
    context,
    title: role.role,
    builder: (sheet) => Group(
      children: [
        GroupRow(
          icon: LucideIcons.eye,
          label: 'View role',
          onTap: () {
            Navigator.pop(sheet);
            context.push(Paths.opportunity(role.id));
          },
        ),
        if (interested > 0)
          GroupRow(
            icon: LucideIcons.users,
            label: 'Review interest · $interested',
            onTap: () {
              Navigator.pop(sheet);
              showReviewInterestSheet(context, asId: orgId);
            },
          ),
        if (!closed) ...[
          GroupRow(
            icon: LucideIcons.pencil,
            label: 'Edit role',
            onTap: () {
              Navigator.pop(sheet);
              showEditRoleSheet(context, ref, role: role);
            },
          ),
          GroupRow(
            icon: private ? LucideIcons.globe : LucideIcons.lock,
            label: private ? 'Open on Art and Artist' : 'Only $house',
            detail: private
                ? 'Anyone can find it and show interest.'
                : 'Hide it from search; people already interested keep it.',
            onTap: () {
              ref.read(privateRolesProvider.notifier).toggle(role.id);
              Navigator.pop(sheet);
              showToast(
                context,
                private ? 'Role is open' : 'Role is private to $house',
              );
            },
          ),
          GroupRow(
            icon: LucideIcons.circleX,
            label: 'Close role',
            danger: true,
            onTap: () {
              Navigator.pop(sheet);
              showCloseRoleSheet(context, ref, role: role);
            },
          ),
        ] else
          GroupRow(
            icon: LucideIcons.rotateCcw,
            label: 'Reopen role',
            onTap: () {
              ref.read(closedRolesProvider.notifier).reopen(role.id);
              Navigator.pop(sheet);
              showToast(context, 'Role reopened');
            },
          ),
      ],
    ),
  );
}

Future<void> showCloseRoleSheet(
  BuildContext context,
  WidgetRef ref, {
  required Opportunity role,
}) {
  const reasons = [
    'Filled through Art and Artist',
    'Filled another way',
    'No longer needed',
    'Project paused',
  ];
  String? picked;
  final n = ref
      .read(houseInterestsProvider)
      .where((i) => i.opportunityId == role.id)
      .length;
  return showAppSheet<void>(
    context,
    title: 'Close role',
    builder: (sheet) => StatefulBuilder(
      builder: (sheet, setState) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Group(
            children: [
              for (final r in reasons)
                GroupRow(
                  label: r,
                  selected: picked == r,
                  onTap: () => setState(() => picked = r),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '${n == 0 ? 'No one has' : '$n ${n == 1 ? 'person who showed' : 'people who showed'}'} interest${n == 0 ? ' shown interest yet' : ' will be told the role is closed'}. The role stops appearing on Art and Artist.',
            style: TextStyle(fontSize: 14, height: 1.4, color: AppColors.text2),
          ),
          const SizedBox(height: 16),
          AppButton(
            'Close role',
            size: ButtonSize.l,
            variant: ButtonVariant.solidDanger,
            onTap: picked == null
                ? null
                : () {
                    ref
                        .read(closedRolesProvider.notifier)
                        .close(role.id, picked!);
                    Navigator.pop(sheet);
                    showToast(context, '${role.role} closed');
                  },
          ),
        ],
      ),
    ),
  );
}

Future<void> showEditRoleSheet(
  BuildContext context,
  WidgetRef ref, {
  required Opportunity role,
}) {
  final edit = ref.read(roleEditsProvider)[role.id];
  final city = TextEditingController(text: edit?.city ?? role.city);
  final dates = TextEditingController(text: edit?.dates ?? role.dates);
  final about = TextEditingController(text: edit?.about ?? role.about);
  return showAppSheet<void>(
    context,
    title: 'Edit role',
    tall: true,
    builder: (sheet) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Group(
          children: [
            GroupRow(label: 'Role', value: role.role),
            GroupRow(label: 'Project', value: role.project),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          "Role and project can't change once people have seen it. Close this role and open a new one instead.",
          style: AppText.small,
        ),
        const SizedBox(height: 20),
        const FieldLabel('Location'),
        AppField(controller: city),
        const SizedBox(height: 16),
        const FieldLabel('Dates'),
        AppField(controller: dates),
        const SizedBox(height: 16),
        const FieldLabel('About the role'),
        AppField(controller: about, maxLines: 6, minLines: 3, maxLength: 600),
        const SizedBox(height: 12),
        AppButton(
          'Save changes',
          size: ButtonSize.l,
          onTap: () {
            ref
                .read(roleEditsProvider.notifier)
                .set(
                  role.id,
                  RoleEdit(
                    city: _orNull(city.text),
                    dates: _orNull(dates.text),
                    about: _orNull(about.text),
                  ),
                );
            Navigator.pop(sheet);
            showToast(context, 'Role updated');
          },
        ),
      ],
    ),
  );
}

/// A new role on a house project (`Add role`).
Future<void> showAddRoleSheet(
  BuildContext context, {
  required Project project,
  required String orgId,
}) => showAppSheet<void>(
  context,
  title: 'Add role',
  tall: true,
  builder: (_) => _AddRole(project: project, orgId: orgId, outer: context),
);

class _AddRole extends ConsumerStatefulWidget {
  const _AddRole({
    required this.project,
    required this.orgId,
    required this.outer,
  });

  final Project project;
  final String orgId;
  final BuildContext outer;

  @override
  ConsumerState<_AddRole> createState() => _AddRoleState();
}

class _AddRoleState extends ConsumerState<_AddRole> {
  static const _suggest = [
    'Director of Photography',
    'Colourist',
    'Gaffer',
    'Editor',
    'Sound Recordist',
    'Production Designer',
    'Actor',
  ];

  final _role = TextEditingController();
  final _about = TextEditingController();
  late final _city = TextEditingController(
    text: ref.read(catalogProvider).org(widget.orgId).city,
  );
  final _amount = TextEditingController();
  final List<TextEditingController> _questions = [];
  DateTime? _start;
  DateTime? _end;
  bool _paid = true;
  String _unit = '/ day';
  bool _open = true;

  @override
  void initState() {
    super.initState();
    _role.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    for (final c in [_role, _about, _city, _amount, ..._questions]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<DateTime?> _pick(DateTime? initial) {
    final now = DateTime.now();
    return showDatePicker(
      context: context,
      initialDate: initial ?? now.add(const Duration(days: 14)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 730)),
    );
  }

  void _add() {
    final house = ref.read(catalogProvider).org(widget.orgId);
    final pendingHouse = ref.read(pendingHousesProvider).contains(widget.orgId);
    final user = ref.read(userContentProvider.notifier);
    final id = user.nextId('role');
    final amount = _amount.text.trim();
    user.addOpportunity(
      Opportunity(
        id: id,
        kind:
            _role.text.toLowerCase().contains('actor') ||
                _role.text.toLowerCase().contains('lead')
            ? OpportunityKind.casting
            : OpportunityKind.crew,
        role: _role.text.trim(),
        project: widget.project.title,
        projectType: widget.project.format,
        orgId: house.id,
        city: _city.text.trim().isEmpty ? house.city : _city.text.trim(),
        dates: _start == null
            ? 'Dates to be confirmed'
            : _end == null
            ? 'From ${Fmt.date(_start!)}'
            : '${Fmt.date(_start!)} – ${Fmt.date(_end!)}',
        compensation: !_paid
            ? 'Unpaid'
            : amount.isEmpty
            ? 'Paid'
            : '₹$amount${_unit == 'flat' ? '' : ' $_unit'}',
        paid: _paid,
        stage: widget.project.stage,
        about: _about.text.trim().isEmpty
            ? 'Details to follow.'
            : _about.text.trim(),
        media: widget.project.media,
        postedAgo: 'now',
        closesInDays: 14,
        questions: [
          for (final q in _questions)
            if (q.text.trim().isNotEmpty) q.text.trim(),
        ],
      ),
    );
    // Unverified houses can only keep roles to themselves.
    if (!_open || pendingHouse) {
      ref.read(privateRolesProvider.notifier).toggle(id);
    }
    Navigator.pop(context);
    showToast(
      widget.outer,
      pendingHouse
          ? 'Role added. It opens once ${house.name} is verified.'
          : _open
          ? 'Role is open on Art and Artist'
          : 'Role added, only ${house.name} can see it',
    );
  }

  @override
  Widget build(BuildContext context) {
    final house = ref.watch(catalogProvider).org(widget.orgId).name;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const FieldLabel('Role'),
        AppField(controller: _role, hint: 'e.g. Gaffer'),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final r in _suggest)
              PillChip(
                label: r,
                bold: true,
                on: _role.text == r,
                onTap: () => _role.text = r,
              ),
          ],
        ),
        const SizedBox(height: 20),
        const FieldLabel('What it involves'),
        AppField(controller: _about, maxLines: 5, minLines: 3, maxLength: 600),
        const SizedBox(height: 12),
        const FieldLabel('When'),
        Row(
          children: [
            Expanded(
              child: AppButton(
                _start == null ? 'Starts' : Fmt.date(_start!),
                icon: LucideIcons.calendar,
                variant: ButtonVariant.outline,
                onTap: () async {
                  final d = await _pick(_start);
                  if (d != null) setState(() => _start = d);
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AppButton(
                _end == null ? 'Ends (optional)' : Fmt.date(_end!),
                variant: ButtonVariant.outline,
                onTap: () async {
                  final d = await _pick(_end ?? _start);
                  if (d != null) setState(() => _end = d);
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        const FieldLabel('Where'),
        AppField(controller: _city),
        const SizedBox(height: 20),
        const FieldLabel('Pay'),
        Row(
          children: [
            PillChip(
              label: 'Paid',
              bold: true,
              on: _paid,
              onTap: () => setState(() => _paid = true),
            ),
            const SizedBox(width: 8),
            PillChip(
              label: 'Unpaid',
              bold: true,
              on: !_paid,
              onTap: () => setState(() => _paid = false),
            ),
          ],
        ),
        if (_paid) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: AppField(
                  controller: _amount,
                  keyboardType: TextInputType.number,
                  hint: '₹ amount',
                ),
              ),
              const SizedBox(width: 10),
              for (final u in const ['/ day', 'flat']) ...[
                PillChip(
                  label: u,
                  on: _unit == u,
                  onTap: () => setState(() => _unit = u),
                ),
                const SizedBox(width: 6),
              ],
            ],
          ),
        ],
        const SizedBox(height: 20),
        const FieldLabel('Questions', optional: true),
        for (final (i, q) in _questions.indexed) ...[
          AppField(controller: q, hint: 'Question ${i + 1}'),
          const SizedBox(height: 8),
        ],
        if (_questions.length < 3)
          AppButton(
            'Add a question',
            icon: LucideIcons.plus,
            size: ButtonSize.s,
            variant: ButtonVariant.outline,
            onTap: () =>
                setState(() => _questions.add(TextEditingController())),
          ),
        const SizedBox(height: 6),
        Text(
          'Answers are optional. Ask for a link to see their work.',
          style: AppText.small,
        ),
        const SizedBox(height: 20),
        const FieldLabel('Who can see it'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            PillChip(
              label: 'Only $house',
              bold: true,
              on: !_open,
              onTap: () => setState(() => _open = false),
            ),
            PillChip(
              label: 'Open on Art and Artist',
              bold: true,
              on: _open,
              onTap: () => setState(() => _open = true),
            ),
          ],
        ),
        const SizedBox(height: 24),
        AppButton(
          'Add role',
          size: ButtonSize.l,
          expand: true,
          onTap: _role.text.trim().isEmpty ? null : _add,
        ),
        if (_role.text.trim().isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Center(
              child: Text(
                'To add the role, add a role name.',
                style: AppText.meta,
              ),
            ),
          ),
      ],
    );
  }
}

/// Blank fields keep what the role already says.
String? _orNull(String s) => s.trim().isEmpty ? null : s.trim();
