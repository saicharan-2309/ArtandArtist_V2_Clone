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
import '../inbox/inbox_data.dart';
import '../inbox/inbox_sheets.dart';
import 'project_sheets.dart' show formatName, untitledFor;
import '../../core/widgets/key_tap.dart';

/// View, review interest, edit, change visibility or close a house role.
Future<void> showRoleMenu(
  BuildContext context,
  WidgetRef ref, {
  required Opportunity role,
  required String orgId,
}) {
  final private = ref.read(privateRolesProvider).contains(role.id);
  final closed = ref.read(closedRolesProvider).containsKey(role.id);
  final house = ref.read(catalogProvider).ownerName(orgId);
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
              Navigator.pop(sheet);
              if (private) return confirmOpenRole(context, ref, role);
              ref.read(privateRolesProvider.notifier).toggle(role.id);
              showToast(context, 'Role is private to $house');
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

/// "Open on Art and Artist?" with what becomes public (`ab`).
void confirmOpenRole(BuildContext context, WidgetRef ref, Opportunity role) {
  final c = ref.read(catalogProvider);
  final project = c.projects.where((p) => p.title == role.project).firstOrNull;
  showAppSheet<void>(
    context,
    title: 'Open on Art and Artist?',
    builder: (sheet) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (project != null) RolePrivacyNote(project),
        const SizedBox(height: 16),
        AppButton(
          'Open on Art and Artist',
          size: ButtonSize.l,
          onTap: () {
            ref.read(privateRolesProvider.notifier).toggle(role.id);
            Navigator.pop(sheet);
            showToast(
              context,
              project == null
                  ? '${role.role} is open on Art and Artist'
                  : '${role.role} is open on Art and Artist as part of "${project.shared ? project.title : untitledFor(project)}"',
            );
          },
        ),
      ],
    ),
  );
}

/// What a public role reveals about a project that isn't shared (`b4`).
class RolePrivacyNote extends ConsumerStatefulWidget {
  const RolePrivacyNote(this.project, {super.key});

  final Project project;

  @override
  ConsumerState<RolePrivacyNote> createState() => _RolePrivacyNoteState();
}

class _RolePrivacyNoteState extends ConsumerState<RolePrivacyNote> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.project;
    final c = ref.watch(catalogProvider);
    Widget line(IconData icon, InlineSpan text) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Icon(icon, size: 12, color: AppColors.text2),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text.rich(
              text,
              style: TextStyle(fontSize: 14, color: AppColors.text2),
            ),
          ),
        ],
      ),
    );
    final box = BoxDecoration(
      color: AppColors.fill,
      borderRadius: BorderRadius.circular(AppRadii.m),
    );
    // An independent project spells out what shows and what doesn't.
    if (p.orgIds.isEmpty) {
      final parts = p.format.split(' · ');
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: box,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            line(
              LucideIcons.globe,
              TextSpan(
                children: [
                  const TextSpan(text: 'People on Art and Artist will see: '),
                  TextSpan(
                    text: p.shared ? p.title : untitledFor(p),
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: AppColors.text,
                    ),
                  ),
                  TextSpan(
                    text:
                        " by ${c.projectOwnerName(p)}, ${[formatName(parts.first).toLowerCase(), ...parts.skip(1)].join(', ')}, ${p.stage.toLowerCase()}, and this role's details.",
                  ),
                ],
              ),
            ),
            line(
              LucideIcons.lock,
              const TextSpan(
                text:
                    "They won't see: the working title, artwork, people on the project, other roles or any credits. Keep the title out of the description.",
              ),
            ),
          ],
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: box,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          line(
            LucideIcons.globe,
            TextSpan(
              children: [
                const TextSpan(text: 'Public as '),
                TextSpan(
                  text: p.shared ? p.title : untitledFor(p),
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: AppColors.text,
                  ),
                ),
                TextSpan(text: ' · ${c.projectOwnerName(p)}'),
              ],
            ),
          ),
          line(
            LucideIcons.lock,
            const TextSpan(
              text: 'Keep the working title out of the role description.',
            ),
          ),
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: TapDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _open = !_open),
              child: Row(
                children: [
                  Text(
                    'What people can see',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.text,
                    ),
                  ),
                  Icon(
                    _open ? LucideIcons.chevronUp : LucideIcons.chevronDown,
                    size: 15,
                  ),
                ],
              ),
            ),
          ),
          if (_open)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'The production, format, languages, stage and this role’s details are public. The working title, artwork, people added, other roles and credits stay private.',
                style: TextStyle(fontSize: 14, color: AppColors.text2),
              ),
            ),
        ],
      ),
    );
  }
}

Future<void> showCloseRoleSheet(
  BuildContext context,
  WidgetRef ref, {
  required Opportunity role,
}) {
  // Reason, whether it fills the role, and what interested people are told.
  const reasons = [
    ('Filled through Art and Artist', true, 'filled'),
    ('Filled another way', true, 'filled'),
    ('No longer needed', false, 'no longer needed'),
    ('Project paused', false, 'project paused'),
  ];
  final interested = [
    ...ref.read(houseInterestsProvider),
    ...ref.read(interestsReceivedProvider),
  ].where((i) => i.opportunityId == role.id).toList();
  final n = interested.length;
  int? picked;
  var choosing = false;
  void close(BuildContext sheet, int i) {
    ref.read(closedRolesProvider.notifier).close(role.id, reasons[i].$1);
    Navigator.pop(sheet);
    showToast(context, reasons[i].$2 ? 'Role marked as filled' : 'Role closed');
  }

  return showAppSheet<void>(
    context,
    title: 'Close role',
    builder: (sheet) => StatefulBuilder(
      builder: (sheet, setState) {
        if (choosing) {
          final c = ref.read(catalogProvider);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Who did you choose? Everyone else who showed interest is told the role is filled.',
                style: AppText.meta,
              ),
              const SizedBox(height: 12),
              Group(
                children: [
                  for (final i in interested)
                    GroupRow(
                      label: c.person(i.personId).name,
                      detail: c.person(i.personId).role,
                      onTap: () => close(sheet, 0),
                    ),
                ],
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: AppButton(
                  'Skip',
                  variant: ButtonVariant.plain,
                  onTap: () => close(sheet, 0),
                ),
              ),
            ],
          );
        }
        final tells = picked == null ? 'closed' : reasons[picked!].$3;
        final choose = picked == 0 && n > 0;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Group(
              children: [
                for (final (i, r) in reasons.indexed)
                  GroupRow(
                    label: r.$1,
                    selected: picked == i,
                    onTap: () => setState(() => picked = i),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              '${n > 0 ? '$n ${n == 1 ? 'person' : 'people'} who showed interest will be told the role is $tells. ' : ''}The role stops appearing on Art and Artist.',
              style: TextStyle(
                fontSize: 14,
                height: 1.4,
                color: AppColors.text2,
              ),
            ),
            const SizedBox(height: 16),
            AppButton(
              choose ? 'Continue' : 'Close role',
              size: ButtonSize.l,
              onTap: picked == null
                  ? null
                  : () => choose
                        ? setState(() => choosing = true)
                        : close(sheet, picked!),
            ),
          ],
        );
      },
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
  // "18 Oct – 30 Nov" as two date fields (`.date-field`).
  final span = (edit?.dates ?? role.dates).split(' – ');
  final from = TextEditingController(text: span.first);
  final upTo = TextEditingController(text: span.length > 1 ? span[1] : '');
  Future<void> pick(BuildContext c, TextEditingController field) async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: c,
      initialDate: now.add(const Duration(days: 14)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 730)),
    );
    if (d != null) field.text = Fmt.date(d);
  }

  Widget dateField(BuildContext c, TextEditingController field) => AppField(
    controller: field,
    readOnly: true,
    onTap: () => pick(c, field),
    suffix: Icon(LucideIcons.calendarDays, size: 20, color: AppColors.text2),
  );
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
        Row(
          children: [
            Expanded(child: dateField(sheet, from)),
            const SizedBox(width: 10),
            Expanded(child: dateField(sheet, upTo)),
          ],
        ),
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
                    dates: _orNull(
                      [
                        from.text.trim(),
                        upTo.text.trim(),
                      ].where((t) => t.isNotEmpty).join(' – '),
                    ),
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

/// A new role on a project (`Add role`). [orgId] is the house, or for an
/// independent project the person who started it.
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

  /// An independent project: run by a person, not a house.
  late final bool _own = !ref.read(catalogProvider).isOrg(widget.orgId);
  late final _city = TextEditingController(
    text: _own ? '' : ref.read(catalogProvider).org(widget.orgId).city,
  );
  final _from = TextEditingController();
  final _upTo = TextEditingController();
  final List<TextEditingController> _questions = [];
  DateTime? _start;
  DateTime? _end;
  bool _paid = true;
  String _unit = '/ day';
  late bool _open = !_pending;

  /// A house waiting for verification keeps its roles to itself.
  bool get _pending =>
      !_own && ref.read(pendingHousesProvider).contains(widget.orgId);

  /// Pay units (`Tx`).
  static const _units = ['/ day', 'flat', '/ week', '/ month'];

  /// "₹22,000–28,000 / day" (`XI`).
  String get _pay {
    String inr(String v) {
      final n = int.tryParse(v.replaceAll(RegExp(r'\D'), ''));
      if (n == null) return '';
      final s = n.toString();
      if (s.length <= 3) return s;
      final head = s.substring(0, s.length - 3);
      final grouped = head.replaceAllMapped(
        RegExp(r'(\d)(?=(\d{2})+$)'),
        (m) => '${m[1]},',
      );
      return '$grouped,${s.substring(s.length - 3)}';
    }

    final a = _from.text.trim();
    final b = _upTo.text.trim();
    if (a.isEmpty && b.isEmpty) return '';
    final first = a.isNotEmpty ? a : b;
    final second =
        a.isNotEmpty &&
            b.isNotEmpty &&
            (int.tryParse(b) ?? 0) > (int.tryParse(a) ?? 0)
        ? b
        : '';
    final unit = _unit == 'flat' ? 'flat' : _unit;
    return '₹${inr(first)}${second.isEmpty ? '' : '–${inr(second)}'} $unit'
        .trim();
  }

  @override
  void initState() {
    super.initState();
    _role.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    for (final c in [_role, _about, _city, _from, _upTo, ..._questions]) {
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
    final c = ref.read(catalogProvider);
    final house = c.org(widget.orgId);
    final pendingHouse = _pending;
    final home = _own ? c.person(widget.orgId).city : house.city;
    final user = ref.read(userContentProvider.notifier);
    final id = user.nextId('role');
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
        orgId: _own ? null : house.id,
        authorId: _own ? widget.orgId : null,
        city: _city.text.trim().isEmpty ? home : _city.text.trim(),
        dates: _start == null
            ? 'Dates to be confirmed'
            : _end == null
            ? 'From ${Fmt.date(_start!)}'
            : '${Fmt.date(_start!)} – ${Fmt.date(_end!)}',
        compensation: !_paid ? '' : (_pay.isEmpty ? 'Paid' : _pay),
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
      projectId: widget.project.id,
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
          ? '${_role.text.trim()} is open on Art and Artist'
          : '${_role.text.trim()} added. Only ${_own ? 'you' : 'your house'} can see it.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final house = _own
        ? 'you'
        : ref.watch(catalogProvider).org(widget.orgId).name;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const FieldLabel('Role'),
        AppField(controller: _role, hint: 'e.g. Colourist'),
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
        AppField(
          controller: _about,
          maxLines: 5,
          minLines: 3,
          maxLength: 400,
          hint: 'A few lines are enough',
        ),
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
        AppField(controller: _city, hint: 'City'),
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
                  controller: _from,
                  keyboardType: TextInputType.number,
                  hint: 'From',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AppField(
                  controller: _upTo,
                  keyboardType: TextInputType.number,
                  hint: 'Up to',
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final u in _units)
                PillChip(
                  label: u,
                  on: _unit == u,
                  onTap: () => setState(() => _unit = u),
                ),
            ],
          ),
        ],
        const SizedBox(height: 20),
        const FieldLabel('Questions (optional, up to 3)'),
        for (final (i, q) in _questions.indexed) ...[
          AppField(
            controller: q,
            hint: i == 0
                ? 'e.g. Which features have you worked on?'
                : 'Question ${i + 1}',
          ),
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
          _own
              ? 'Answers are optional for people showing interest. To see work, ask for a link (for example "A link to a scene you lit"): nothing can be uploaded when showing interest.'
              : 'Answers are optional. Ask for a link to see their work.',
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
              onTap: _pending ? () {} : () => setState(() => _open = true),
            ),
          ],
        ),
        if (_open && !widget.project.shared) ...[
          const SizedBox(height: 12),
          RolePrivacyNote(widget.project),
        ],
        if (_pending) ...[
          const SizedBox(height: 8),
          Text(
            'Public roles unlock once Art and Artist verifies $house.',
            style: AppText.small,
          ),
        ],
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

/// "Open a new role": a fresh copy of a filled role, so the filled one
/// stays on record. Returns the new role's id.
String openRoleAgain(WidgetRef ref, Opportunity o) {
  final user = ref.read(userContentProvider.notifier);
  final id = user.nextId('role');
  user.addOpportunity(
    Opportunity(
      id: id,
      kind: o.kind,
      role: o.role,
      project: o.project,
      projectType: o.projectType,
      city: o.city,
      dates: o.dates,
      compensation: o.compensation,
      paid: o.paid,
      stage: o.stage,
      about: o.about,
      media: o.media,
      postedAgo: 'now',
      orgId: o.orgId,
      authorId: o.authorId,
      distance: o.distance,
      closesInDays: o.closesInDays,
      language: o.language,
      lookingFor: o.lookingFor,
      questions: o.questions,
      forCrafts: o.forCrafts,
    ),
  );
  return id;
}
