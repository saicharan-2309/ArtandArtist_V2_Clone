import 'package:clerk_auth/clerk_auth.dart' show ClerkError, IdentifierType;
import 'package:clerk_flutter/clerk_flutter.dart' show ClerkAuthState;
import 'package:flutter/material.dart' hide Visibility;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/auth/account.dart';
import '../../core/auth/clerk_session.dart';
import '../../core/config/env.dart';
import '../../core/format.dart';
import '../../core/router/routes.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_photo.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/form_bits.dart';
import '../../core/widgets/group_list.dart';
import '../../core/widgets/photo_crop.dart';
import '../../core/widgets/nav_bar.dart';
import '../../data/catalog.dart';
import '../../data/house.dart';
import '../../data/models.dart';
import '../create/compose_frame.dart' show confirmDiscard;
import '../settings/account_live.dart' show phoneTexts, syncContact;
import 'edit_work_page.dart';
import 'profile_data.dart';
import 'profile_fields.dart';
import 'profile_sheets.dart';
import '../../core/widgets/key_tap.dart';

/// Craft labels in the order onboarding offers them.
final crafts = [for (final c in craftCatalog) c.label];

const languages = workLanguagesAll;

class _Crafts extends Notifier<List<String>> {
  @override
  List<String> build() {
    // The viewer's main craft, as the craft tiles label it.
    final craft = ref.read(catalogProvider).viewer.craft;
    final label = craftCatalog.where((c) => c.id == craft).firstOrNull?.label;
    return [?label];
  }

  void set(List<String> v) => state = v;
}

/// The viewer's craft labels, main first (onboarding writes these).
final viewerCraftsProvider = NotifierProvider<_Crafts, List<String>>(
  _Crafts.new,
);

/// Writes an edit back to the public profile, then closes with "Saved".
void saveProfileEdit(
  BuildContext context,
  WidgetRef ref,
  ProfileEdit next, {
  Person? person,
  String? bio,
  String toast = 'Saved',
}) {
  final id = ref.read(catalogProvider).viewer.id;
  final base = ref.read(profileExtraProvider(id));
  ref.read(viewerEditProfileProvider.notifier).set(next);
  ref
      .read(viewerExtraProvider.notifier)
      .set(
        base.copyWith(
          skills: skillsFrom(next),
          details: detailsFrom(next),
          links: [for (final l in next.links) l.label],
          workLinks: [
            for (final f in next.featured)
              f.isProject
                  ? ref.read(catalogProvider).project(f.projectId!).title
                  : f.title,
          ],
        ),
      );
  ref.read(viewerCraftsProvider.notifier).set([
    for (final c in next.crafts) craftDef(c).label,
  ]);
  if (person != null || bio != null) {
    ref
        .read(viewerProfileProvider.notifier)
        .save(
          person: person ?? ref.read(profilePersonProvider(id)),
          bio: bio ?? ref.read(bioProvider(id)) ?? '',
        );
  }
  Navigator.pop(context);
  showToast(context, toast);
}

/// Opens one edit page directly (`editProfile` with a section).
void openEditSection(BuildContext context, String section) {
  final Widget page = switch (section) {
    'contact' => const _ContactPage(),
    'identity' => const _NamePage(),
    'portfolio' => const EditWorkPage(),
    'languages' => const _LanguagesPage(),
    'skills' => const _SkillsPage(),
    final s when s.startsWith('details:') => _DetailsPage(s.substring(8)),
    _ => const EditProfileScreen(),
  };
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
}

/// The list of things a person can edit (`editProfile`).
class EditProfileScreen extends ConsumerWidget {
  const EditProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = ref.watch(catalogProvider).viewer.id;
    final p = ref.watch(profilePersonProvider(id));
    final extra = ref.watch(profileExtraProvider(id));
    final portfolio = ref.watch(portfolioProvider(id));
    final bio = ref.watch(bioProvider(id));
    final avail = ref.watch(availabilityProvider);
    final e = ref.watch(viewerEditProfileProvider);
    final work = craftWork(e.craft);

    void open(Widget page) => Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => page));

    GroupRow row(
      String label,
      String value,
      Widget page, {
      String add = 'Add',
    }) => GroupRow(
      label: label,
      detail: value.isEmpty ? add : value,
      onTap: () => open(page),
    );

    final skillWords = [
      for (final s in e.skills) skillDef(s.id)?.label ?? s.id,
      ...e.suggested,
    ];
    final images = portfolio.length;
    final links = e.featured.length;
    final workSummary = [
      if (extra.reel != null) 'Reel',
      if (images > 0) '$images image${images == 1 ? '' : 's'}',
      if (links > 0) '$links link${links == 1 ? '' : 's'}',
    ].join(' · ');

    return PageScaffold(
      title: 'Edit profile',
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          AppSpace.gutter,
          8,
          AppSpace.gutter,
          32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          Group(
            children: [
              row('Photo & name', p.name, const _NamePage()),
              row(
                'Crafts',
                summary([for (final c in e.crafts) craftDef(c).label]),
                const _CraftsPage(),
              ),
              for (final set in setsFor(e.crafts))
                row(
                  set.label,
                  summary([
                    for (final f in set.fields)
                      if (!f.sensitive) ...fieldWords(f, e.details[f.id]),
                  ], 2),
                  _DetailsPage(set.id),
                ),
              if (skillFamiliesFor(e.crafts).isNotEmpty)
                row('Skills', summary(skillWords, 2), const _SkillsPage()),
              row('Languages', summary(p.languages), const _LanguagesPage()),
            ],
          ),
          const SizedBox(height: 18),
          Group(
            children: [
              row(
                'Profile image & crop',
                e.cover.kind == 'auto' ? 'Automatic' : 'Image selected',
                const EditWorkPage(),
              ),
              row(
                work.reel != null ? 'Portfolio & showreel' : 'Your work',
                workSummary,
                const EditWorkPage(),
              ),
              row('Work', 'Credits and projects', const _WorkPage()),
              row(
                'About',
                bio == null || bio.isEmpty ? '' : 'Bio added',
                const _AboutPage(),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Group(
            children: [
              row(
                'Availability & travel',
                avail.open
                    ? avail.from == null
                          ? 'Open to work'
                          : 'Open to work from ${Fmt.date(avail.from!)}'
                    : 'Not taking work',
                const _AvailabilityPage(),
              ),
              row(
                'Contact & privacy',
                e.phone != null ? 'Mobile verified' : '',
                const _ContactPage(),
                add: 'Verify mobile',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// An edit page: Cancel, title, Save (enabled once something changed),
/// and "Discard changes?" when leaving with edits (`qr`).
class EditFrame extends StatelessWidget {
  const EditFrame({
    required this.title,
    required this.dirty,
    required this.onSave,
    required this.children,
    this.saveLabel = 'Save',
    super.key,
  });

  final String title;
  final bool dirty;
  final VoidCallback onSave;
  final List<Widget> children;
  final String saveLabel;

  Future<void> _cancel(BuildContext context) async {
    if (!dirty || await confirmDiscard(context)) {
      if (context.mounted) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !dirty,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _cancel(context);
      },
      child: Scaffold(
        backgroundColor: AppColors.bg,
        body: SafeArea(
          child: Column(
            children: [
              SizedBox(
                height: 56,
                child: Row(
                  children: [
                    const SizedBox(width: 4),
                    TextButton(
                      onPressed: () => _cancel(context),
                      child: Text(
                        'Cancel',
                        style: TextStyle(fontSize: 17, color: AppColors.text2),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        title,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    AppButton(
                      saveLabel,
                      size: ButtonSize.s,
                      onTap: dirty ? onSave : null,
                    ),
                    const SizedBox(width: 12),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.fromLTRB(
                    AppSpace.gutter,
                    8,
                    AppSpace.gutter,
                    32 + MediaQuery.paddingOf(context).bottom,
                  ),
                  children: children,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A labelled field block with an optional control at the right (`_t`).
class EditField extends StatelessWidget {
  const EditField({
    required this.label,
    required this.child,
    this.aside,
    super.key,
  });

  final String label;
  final Widget child;
  final Widget? aside;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(fontSize: 14, color: AppColors.text2),
                ),
              ),
              ?aside,
            ],
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}

/// Toggle chips for picking several (`Bp`); [max] caps the picks.
class MultiChips extends StatelessWidget {
  const MultiChips({
    required this.options,
    required this.value,
    required this.onChanged,
    this.max,
    super.key,
  });

  final List<String> options;
  final List<String> value;
  final ValueChanged<List<String>> onChanged;
  final int? max;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final o in options)
          PillChip(
            label: o,
            on: value.contains(o),
            onTap: () {
              if (value.contains(o)) {
                onChanged([...value]..remove(o));
              } else if (max == null || value.length < max!) {
                onChanged([...value, o]);
              }
            },
          ),
      ],
    );
  }
}

/// Framing controls for a photo: where the subject sits (`Dd`).
class Reposition extends StatelessWidget {
  const Reposition({
    required this.media,
    required this.value,
    required this.onChanged,
    this.round = false,
    this.title = 'Reposition photo',
    super.key,
  });

  final Media? media;
  final Alignment value;
  final ValueChanged<Alignment> onChanged;
  final bool round;
  final String title;

  @override
  Widget build(BuildContext context) {
    final preview = SizedBox.square(
      dimension: 160,
      child: round
          ? ClipOval(child: AppPhoto(media, alignment: value))
          : ClipRRect(
              borderRadius: BorderRadius.circular(AppRadii.m),
              child: AppPhoto(media, alignment: value),
            ),
    );
    Widget slider(String label, double v, ValueChanged<double> set) => Row(
      children: [
        SizedBox(
          width: 92,
          child: Text(
            label,
            style: TextStyle(fontSize: 14, color: AppColors.text2),
          ),
        ),
        Expanded(
          child: Slider(
            value: v,
            min: -1,
            max: 1,
            activeColor: AppColors.action,
            onChanged: set,
          ),
        ),
      ],
    );
    return EditField(
      label: title,
      child: Column(
        children: [
          // Drag the photo itself to move the subject.
          GestureDetector(
            onPanUpdate: (d) => onChanged(
              Alignment(
                (value.x - d.delta.dx / 80).clamp(-1, 1),
                (value.y - d.delta.dy / 80).clamp(-1, 1),
              ),
            ),
            child: preview,
          ),
          const SizedBox(height: 8),
          slider(
            'Horizontal',
            value.x,
            (v) => onChanged(Alignment(v, value.y)),
          ),
          slider('Vertical', value.y, (v) => onChanged(Alignment(value.x, v))),
        ],
      ),
    );
  }
}

class _NamePage extends ConsumerStatefulWidget {
  const _NamePage();

  @override
  ConsumerState<_NamePage> createState() => _NamePageState();
}

class _NamePageState extends ConsumerState<_NamePage> {
  late final _id = ref.read(catalogProvider).viewer.id;
  late final _p = ref.read(profilePersonProvider(_id));
  late final _e = ref.read(viewerEditProfileProvider);
  late final _name = TextEditingController(text: _p.name);
  late final _role = TextEditingController(text: _p.role);
  late Media? _photo = _p.photo;
  late Alignment _align = _e.avatarAlign;

  @override
  void initState() {
    super.initState();
    _name.addListener(() => setState(() {}));
    _role.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _name.dispose();
    _role.dispose();
    super.dispose();
  }

  bool get _dirty =>
      (_name.text != _p.name ||
          _role.text != _p.role ||
          _photo != _p.photo ||
          _align != _e.avatarAlign) &&
      _name.text.trim().isNotEmpty &&
      _role.text.trim().isNotEmpty;

  @override
  Widget build(BuildContext context) {
    return EditFrame(
      title: 'Photo & name',
      dirty: _dirty,
      onSave: () {
        if (_photo != _p.photo && _photo != null) {
          ref.read(viewerProfileProvider.notifier).setPhoto(_photo!);
        }
        saveProfileEdit(
          context,
          ref,
          _e.copyWith(avatarAlign: _align),
          person: ref
              .read(profilePersonProvider(_id))
              .copyWith(name: _name.text.trim(), role: _role.text.trim()),
        );
      },
      children: [
        Center(
          child: Column(
            children: [
              Avatar(
                _photo,
                size: 96,
                initials: _p.initials,
                alignment: _align,
              ),
              AppButton(
                _photo == null ? 'Add photo' : 'Change photo',
                icon: LucideIcons.camera,
                variant: ButtonVariant.plain,
                onTap: () async {
                  final m = await pickProfilePhoto(context);
                  if (m != null) {
                    setState(() {
                      _photo = m;
                      _align = Alignment.center;
                    });
                  }
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        EditField(
          label: 'Name as credited',
          child: AppField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
          ),
        ),
        EditField(
          label: 'Headline',
          child: AppField(
            controller: _role,
            hint: 'e.g. Director of Photography',
          ),
        ),
      ],
    );
  }
}

class _CraftsPage extends ConsumerStatefulWidget {
  const _CraftsPage();

  @override
  ConsumerState<_CraftsPage> createState() => _CraftsPageState();
}

class _CraftsPageState extends ConsumerState<_CraftsPage> {
  late final _e = ref.read(viewerEditProfileProvider);
  late String _main = _e.craft;
  late List<String> _others = [..._e.otherCrafts];
  late final _special = TextEditingController(text: _e.specialisation)
    ..addListener(() => setState(() {}));

  @override
  void dispose() {
    _special.dispose();
    super.dispose();
  }

  bool get _dirty =>
      _main != _e.craft ||
      _others.join() != _e.otherCrafts.join() ||
      _special.text != _e.specialisation;

  /// "Cinematographer" or "Cinematographer · Anamorphic".
  static String _headline(String craft, String special) => special.isEmpty
      ? craftDef(craft).person
      : '${craftDef(craft).person} · $special';

  @override
  Widget build(BuildContext context) {
    final label = {for (final c in craftCatalog) c.id: c.label};
    return EditFrame(
      title: 'Crafts',
      dirty: _dirty,
      onSave: () {
        final id = ref.read(catalogProvider).viewer.id;
        final p = ref.read(profilePersonProvider(id));
        final special = _special.text.trim();
        // A headline still at the craft's default follows the new craft.
        final role = p.role == _headline(_e.craft, _e.specialisation)
            ? _headline(_main, special)
            : p.role;
        saveProfileEdit(
          context,
          ref,
          _e.copyWith(
            craft: _main,
            otherCrafts: _others.where((c) => c != _main).toList(),
            specialisation: special,
          ),
          person: p.copyWith(craft: _main, role: role),
        );
      },
      children: [
        EditField(
          label: 'Main craft',
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in craftCatalog)
                PillChip(
                  label: c.label,
                  on: _main == c.id,
                  onTap: () => setState(() {
                    _main = c.id;
                    _others.remove(c.id);
                  }),
                ),
            ],
          ),
        ),
        EditField(
          label: 'Other crafts (up to 4)',
          child: MultiChips(
            options: [
              for (final c in craftCatalog)
                if (c.id != _main) c.label,
            ],
            value: [for (final c in _others) label[c]!],
            max: 4,
            onChanged: (v) => setState(
              () => _others = [
                for (final l in v)
                  craftCatalog.firstWhere((c) => c.label == l).id,
              ],
            ),
          ),
        ),
        EditField(
          label: 'Specialisation',
          child: AppField(
            controller: _special,
            maxLength: 60,
            hint: 'e.g. Anamorphic, night exteriors',
          ),
        ),
      ],
    );
  }
}

/// One craft's details with who sees each (`a7`).
class _DetailsPage extends ConsumerStatefulWidget {
  const _DetailsPage(this.setId);

  final String setId;

  @override
  ConsumerState<_DetailsPage> createState() => _DetailsPageState();
}

class _DetailsPageState extends ConsumerState<_DetailsPage> {
  late final _e = ref.read(viewerEditProfileProvider);
  late final Map<String, Object> _values = {..._e.details};
  late final Map<String, Visibility> _vis = {..._e.visibility};
  final Map<String, TextEditingController> _text = {};

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _set(String id, Object? v) => setState(() {
    if (v == null || v == '' || (v is List && v.isEmpty)) {
      _values.remove(id);
    } else {
      _values[id] = v;
    }
  });

  bool get _dirty =>
      _values.toString() != _e.details.toString() ||
      _vis.toString() != _e.visibility.toString();

  TextEditingController _ctl(String key, String initial) =>
      _text.putIfAbsent(key, () => TextEditingController(text: initial));

  Widget _visibility(FieldDef f) {
    final v = _vis[f.id] ?? f.visibility;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: TapDetector(
        onTap: () => showAppSheet<void>(
          context,
          title: 'Who sees your ${f.label.toLowerCase()}',
          builder: (sheet) => Group(
            children: [
              for (final o in Visibility.values)
                GroupRow(
                  label: o.label,
                  detail: o.detail,
                  selected: o == v,
                  onTap: () {
                    setState(() => _vis[f.id] = o);
                    Navigator.pop(sheet);
                  },
                ),
            ],
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.eye, size: 13, color: AppColors.text2),
            const SizedBox(width: 4),
            Text(
              v.label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.text2,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final set = detailSets[widget.setId]!;
    return EditFrame(
      title: set.label,
      dirty: _dirty,
      onSave: () => saveProfileEdit(
        context,
        ref,
        _e.copyWith(details: {..._values}, visibility: {..._vis}),
      ),
      children: [
        for (final f in set.fields)
          EditField(
            label: f.type == FieldType.number
                ? '${f.label} (${f.unit})'
                : f.label,
            aside: f.choosable ? _visibility(f) : null,
            child: switch (f.type) {
              FieldType.multi => MultiChips(
                options: f.options,
                value: [...?(_values[f.id] as List<String>?)],
                onChanged: (v) => _set(f.id, v),
              ),
              FieldType.choice => Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final o in f.options)
                    PillChip(
                      label: o,
                      on: _values[f.id] == o,
                      onTap: () => _set(f.id, _values[f.id] == o ? null : o),
                    ),
                ],
              ),
              FieldType.number => AppField(
                controller: _ctl(f.id, '${_values[f.id] ?? ''}'),
                keyboardType: TextInputType.number,
                onChanged: (v) => _set(f.id, int.tryParse(v)),
              ),
              FieldType.range => Row(
                children: [
                  for (final (i, part) in ['from', 'to'].indexed) ...[
                    if (i > 0)
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 10),
                        child: Text('to'),
                      ),
                    Expanded(
                      child: AppField(
                        controller: _ctl(
                          '${f.id}.$part',
                          '${(_values[f.id] as List<int>?)?[i] ?? ''}',
                        ),
                        keyboardType: TextInputType.number,
                        onChanged: (_) {
                          final a = int.tryParse(_ctl('${f.id}.from', '').text);
                          final b = int.tryParse(_ctl('${f.id}.to', '').text);
                          _set(
                            f.id,
                            a == null && b == null
                                ? null
                                : [a ?? f.min, b ?? a ?? f.max],
                          );
                        },
                      ),
                    ),
                  ],
                  const SizedBox(width: 10),
                  Text(f.unit, style: AppText.meta),
                ],
              ),
            },
          ),
      ],
    );
  }
}

/// Skills with levels and certifications, up to 20 (`o7`).
class _SkillsPage extends ConsumerStatefulWidget {
  const _SkillsPage();

  @override
  ConsumerState<_SkillsPage> createState() => _SkillsPageState();
}

class _SkillsPageState extends ConsumerState<_SkillsPage> {
  late final _e = ref.read(viewerEditProfileProvider);
  late List<PickedSkill> _skills = [..._e.skills];
  late List<String> _suggested = [..._e.suggested];
  final _q = TextEditingController();
  final Map<String, TextEditingController> _certs = {};

  @override
  void initState() {
    super.initState();
    _q.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _q.dispose();
    for (final c in _certs.values) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _dirty =>
      [for (final s in _skills) '${s.id}|${s.level}|${s.cert}'].join() !=
          [for (final s in _e.skills) '${s.id}|${s.level}|${s.cert}'].join() ||
      _suggested.join() != _e.suggested.join();

  void _update(String id, PickedSkill Function(PickedSkill) f) => setState(
    () => _skills = [for (final s in _skills) s.id == id ? f(s) : s],
  );

  @override
  Widget build(BuildContext context) {
    final families = skillFamiliesFor(_e.crafts);
    final q = _q.text;
    final count = _skills.length + _suggested.length;
    final full = count >= maxSkills;
    final options = searchSkills(q, families)
        .where(
          (s) =>
              !_skills.any((p) => p.id == s.id) &&
              (q.isNotEmpty || families.contains(s.family)),
        )
        .take(q.isEmpty ? 18 : 12)
        .toList();
    final exact = searchSkills(
      q,
    ).any((s) => s.label.toLowerCase() == q.trim().toLowerCase());
    Widget head(String title, VoidCallback remove, {String? note}) => Row(
      children: [
        Expanded(
          child: Text.rich(
            TextSpan(
              text: title,
              style: const TextStyle(fontWeight: FontWeight.w600),
              children: [
                if (note != null)
                  TextSpan(
                    text: '  $note',
                    style: TextStyle(
                      fontWeight: FontWeight.w400,
                      fontSize: 13,
                      color: AppColors.text2,
                    ),
                  ),
              ],
            ),
            style: const TextStyle(fontSize: 16),
          ),
        ),
        IconButton(
          tooltip: 'Remove $title',
          icon: const Icon(LucideIcons.x, size: 16),
          onPressed: remove,
        ),
      ],
    );
    return EditFrame(
      title: 'Skills',
      dirty: _dirty,
      onSave: () => saveProfileEdit(
        context,
        ref,
        _e.copyWith(skills: _skills, suggested: _suggested),
      ),
      children: [
        Text('$count of $maxSkills', style: AppText.meta),
        const SizedBox(height: 10),
        for (final s in _skills)
          _SkillCard(
            children: [
              head(
                skillDef(s.id)?.label ?? s.id,
                () => setState(() => _skills.remove(s)),
              ),
              if (familyOf(skillDef(s.id)?.family ?? '')?.levels
                  case final levels? when levels.isNotEmpty)
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final l in levels)
                      PillChip(
                        label: l,
                        on: s.level == l,
                        onTap: () => _update(
                          s.id,
                          (p) =>
                              p.copyWith(level: () => p.level == l ? null : l),
                        ),
                      ),
                  ],
                ),
              if (familyOf(skillDef(s.id)?.family ?? '')?.cert ?? false) ...[
                const SizedBox(height: 8),
                AppField(
                  controller: _certs.putIfAbsent(
                    s.id,
                    () => TextEditingController(text: s.cert ?? ''),
                  ),
                  hint: 'Certification, if any',
                  onChanged: (v) => _update(
                    s.id,
                    (p) => p.copyWith(cert: () => v.isEmpty ? null : v),
                  ),
                ),
              ],
            ],
          ),
        for (final s in _suggested)
          _SkillCard(
            children: [
              head(
                s,
                () => setState(() => _suggested.remove(s)),
                note: 'Suggested · shown on your profile',
              ),
            ],
          ),
        const SizedBox(height: 10),
        EditField(
          label: 'Add skills',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppField(
                controller: _q,
                hint: 'Search, e.g. horse riding',
                readOnly: full,
              ),
              if (!full) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final s in options)
                      PillChip(
                        label: '+ ${s.label}',
                        on: false,
                        onTap: () => setState(() {
                          _skills = [..._skills, PickedSkill(s.id)];
                          _q.clear();
                        }),
                      ),
                    if (q.trim().length > 2 &&
                        !exact &&
                        !_suggested.contains(q.trim()))
                      PillChip(
                        label: '+ Add “${q.trim()}”',
                        on: false,
                        onTap: () => setState(() {
                          _suggested = [..._suggested, q.trim()];
                          _q.clear();
                        }),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _SkillCard extends StatelessWidget {
  const _SkillCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 4, 4, 12),
      decoration: AppDecor.card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }
}

class _LanguagesPage extends ConsumerStatefulWidget {
  const _LanguagesPage();

  @override
  ConsumerState<_LanguagesPage> createState() => _LanguagesPageState();
}

class _LanguagesPageState extends ConsumerState<_LanguagesPage> {
  late final _id = ref.read(catalogProvider).viewer.id;
  late final _start = ref.read(profilePersonProvider(_id)).languages;
  late List<String> _on = [..._start];

  @override
  Widget build(BuildContext context) {
    return EditFrame(
      title: 'Languages',
      dirty: _on.join() != _start.join(),
      onSave: () => saveProfileEdit(
        context,
        ref,
        ref.read(viewerEditProfileProvider),
        person: ref.read(profilePersonProvider(_id)).copyWith(languages: _on),
      ),
      children: [
        EditField(
          label: 'Languages you work in',
          child: MultiChips(
            options: workLanguagesAll,
            value: _on,
            onChanged: (v) => setState(() => _on = v),
          ),
        ),
      ],
    );
  }
}

/// Where credits and independent projects live (`d7`).
class _WorkPage extends ConsumerWidget {
  const _WorkPage();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = ref.watch(catalogProvider).viewer.id;
    return PageScaffold(
      title: 'Work',
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpace.gutter,
          8,
          AppSpace.gutter,
          24,
        ),
        children: [
          Group(
            children: [
              GroupRow(
                label: 'Credits',
                detail: 'Issued by productions',
                onTap: () => context.push(Paths.person(id)),
              ),
              GroupRow(
                label: 'Independent projects',
                detail: 'On your profile',
                onTap: () => context.push(Paths.person(id)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'To correct a credit, open it on your profile and tap Something wrong.',
            style: AppText.meta,
          ),
        ],
      ),
    );
  }
}

/// Bio, experience and links (`u7`).
class _AboutPage extends ConsumerStatefulWidget {
  const _AboutPage();

  @override
  ConsumerState<_AboutPage> createState() => _AboutPageState();
}

class _AboutPageState extends ConsumerState<_AboutPage> {
  static const _max = 400;
  late final _id = ref.read(catalogProvider).viewer.id;
  late final _e = ref.read(viewerEditProfileProvider);
  late final _startBio = ref.read(bioProvider(_id)) ?? '';
  late final _bio = TextEditingController(text: _startBio)
    ..addListener(() => setState(() {}));
  late String? _exp = _e.experience;
  late final List<(TextEditingController, TextEditingController)> _links = [
    for (final l in _e.links)
      (
        TextEditingController(text: l.label),
        TextEditingController(text: l.url),
      ),
  ];

  @override
  void dispose() {
    _bio.dispose();
    for (final (a, b) in _links) {
      a.dispose();
      b.dispose();
    }
    super.dispose();
  }

  List<ProfileLink> get _current => [
    for (final (a, b) in _links) ProfileLink(a.text, b.text),
  ];

  bool get _dirty =>
      _bio.text != _startBio ||
      _exp != _e.experience ||
      [for (final l in _current) '${l.label}|${l.url}'].join() !=
          [for (final l in _e.links) '${l.label}|${l.url}'].join();

  @override
  Widget build(BuildContext context) {
    final valid = RegExp(r'^https?://\S+\.\S+');
    return EditFrame(
      title: 'About',
      dirty: _dirty,
      onSave: () => saveProfileEdit(
        context,
        ref,
        _e.copyWith(
          experience: () => _exp,
          links: [
            for (final l in _current)
              if (valid.hasMatch(l.url.trim()))
                ProfileLink(l.label.trim(), l.url.trim()),
          ],
        ),
        bio: _bio.text.trim(),
      ),
      children: [
        EditField(
          label: 'Bio',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              AppField(
                controller: _bio,
                maxLines: 8,
                minLines: 5,
                maxLength: _max,
                hint: 'The work you do and the work you want',
              ),
              const SizedBox(height: 4),
              Text('${_bio.text.length}/$_max', style: AppText.small),
            ],
          ),
        ),
        EditField(
          label: 'Experience',
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final e in experienceOptions.entries)
                PillChip(
                  label: e.value,
                  on: _exp == e.key,
                  onTap: () =>
                      setState(() => _exp = _exp == e.key ? null : e.key),
                ),
            ],
          ),
        ),
        EditField(
          label: 'Links',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (i, (label, url)) in _links.indexed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: AppField(
                          controller: label,
                          hint: 'IMDb, Instagram…',
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 3,
                        child: AppField(
                          controller: url,
                          hint: 'https://',
                          keyboardType: TextInputType.url,
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Remove link ${i + 1}',
                        icon: const Icon(LucideIcons.trash2, size: 16),
                        onPressed: () => setState(() => _links.removeAt(i)),
                      ),
                    ],
                  ),
                ),
              AppButton(
                'Add a link',
                icon: LucideIcons.plus,
                size: ButtonSize.s,
                variant: ButtonVariant.secondary,
                onTap: () => setState(
                  () => _links.add((
                    TextEditingController(),
                    TextEditingController(),
                  )),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Availability, travel and the kinds of work wanted (`h7`).
class _AvailabilityPage extends ConsumerStatefulWidget {
  const _AvailabilityPage();

  @override
  ConsumerState<_AvailabilityPage> createState() => _AvailabilityPageState();
}

class _AvailabilityPageState extends ConsumerState<_AvailabilityPage> {
  late final _e = ref.read(viewerEditProfileProvider);
  late bool _travel = _e.openToTravel;
  late List<String> _types = [..._e.workTypes];

  @override
  Widget build(BuildContext context) {
    final avail = ref.watch(availabilityProvider);
    return EditFrame(
      title: 'Availability & travel',
      dirty: _travel != _e.openToTravel || _types.join() != _e.workTypes.join(),
      onSave: () => saveProfileEdit(
        context,
        ref,
        _e.copyWith(openToTravel: _travel, workTypes: _types),
      ),
      children: [
        Group(
          children: [
            GroupRow(
              label: 'Availability',
              detail: avail.open
                  ? avail.from == null
                        ? 'Open to work'
                        : 'Open to work from ${Fmt.date(avail.from!)}'
                  : 'Not taking work',
              onTap: () => showAvailabilitySheet(context),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SwitchRow(
          label: 'Open to travel for work',
          value: _travel,
          onChanged: (v) => setState(() => _travel = v),
        ),
        const SizedBox(height: 18),
        EditField(
          label: 'Types of work you want',
          child: MultiChips(
            options: workTypes,
            value: _types,
            onChanged: (v) => setState(() => _types = v),
          ),
        ),
      ],
    );
  }
}

/// Mobile number, email and who sees each detail (`p7`).
class _ContactPage extends ConsumerWidget {
  const _ContactPage();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final e = ref.watch(viewerEditProfileProvider);
    final fields = [
      for (final set in setsFor(e.crafts))
        for (final f in set.fields)
          if (f.choosable) (f, set),
    ];
    return PageScaffold(
      title: 'Contact & privacy',
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpace.gutter,
          8,
          AppSpace.gutter,
          24,
        ),
        children: [
          Text(
            'Mobile number · only you',
            style: TextStyle(fontSize: 14, color: AppColors.text2),
          ),
          const SizedBox(height: 8),
          if (phoneTexts || !Env.clerkConfigured)
            const PhoneVerify()
          else
            Text(
              "Adding a phone number isn't available yet. You'll be able to add one here soon.",
              style: AppText.body,
            ),
          if (e.phone != null) ...[
            const SizedBox(height: 10),
            Text(
              'Productions never see it. To give someone your number, share it in a conversation with them.',
              style: AppText.meta,
            ),
            for (final a
                in ref
                    .watch(associationsProvider.notifier)
                    .waitingFor(e.phone!))
              _IsThisYou(a, phone: e.phone!),
          ],
          const SizedBox(height: 20),
          const Group(
            children: [GroupRow(label: 'Email', detail: 'Only you')],
          ),
          if (fields.isNotEmpty) ...[
            const SizedBox(height: 18),
            Group(
              children: [
                for (final (f, set) in fields)
                  GroupRow(
                    label: f.label,
                    detail: e.visibilityOf(f).label,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => _DetailsPage(set.id),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// "A production added 98480 22334 to Neela Akasham as Assistant
/// Director. Is this you?" (`p7`).
class _IsThisYou extends ConsumerWidget {
  const _IsThisYou(this.a, {required this.phone});

  final Association a;
  final String phone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(associationsProvider);
    final c = ref.watch(catalogProvider);
    final project = c.project(a.projectId);
    final by = project.orgIds.isEmpty
        ? 'A production'
        : c.org(project.orgIds.first).name;
    final pretty = phone.length == 10
        ? '${phone.substring(0, 5)} ${phone.substring(5)}'
        : phone;
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.fill,
        borderRadius: BorderRadius.circular(AppRadii.l),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$by added $pretty to ${project.title} as ${a.workingRole}',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text('Is this you?', style: AppText.meta),
          const SizedBox(height: 12),
          Row(
            children: [
              AppButton(
                "Yes, it's me",
                size: ButtonSize.s,
                onTap: () {
                  ref
                      .read(associationsProvider.notifier)
                      .claim(a.id, c.viewer.id);
                  showToast(
                    context,
                    "You're on ${project.title}. It's under Projects you're on.",
                  );
                },
              ),
              const SizedBox(width: 8),
              AppButton(
                'Not me',
                size: ButtonSize.s,
                variant: ButtonVariant.secondary,
                onTap: () =>
                    ref.read(associationsProvider.notifier).notMe(a.id),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// "+91" number, a code by text message, then verified with Change (`Zz`).
///
/// Signed in for real, Clerk sends the text and checks the code; the number
/// then reaches the database through the session token. With sample data a
/// test code stands in.
class PhoneVerify extends ConsumerStatefulWidget {
  const PhoneVerify({super.key});

  @override
  ConsumerState<PhoneVerify> createState() => _PhoneVerifyState();
}

class _PhoneVerifyState extends ConsumerState<PhoneVerify> {
  static const _testCode = '246810';

  /// Clerk's test numbers (+1 ... 555 0100–0199) take this code.
  static const _clerkTestCode = '424242';
  final _number = TextEditingController();
  final _code = TextEditingController();
  bool _sent = false;
  bool _busy = false;
  String? _error;

  ClerkAuthState? get _clerk {
    final c = ClerkSession.state;
    return c?.user == null ? null : c;
  }

  @override
  void initState() {
    super.initState();
    _number.addListener(() => setState(() {}));
    _code.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _number.dispose();
    _code.dispose();
    super.dispose();
  }

  String get _digits => _number.text.replaceAll(RegExp(r'\D'), '');

  /// A full international number when they type "+", otherwise India.
  String get _e164 =>
      _number.text.trim().startsWith('+') ? '+$_digits' : '+91$_digits';

  bool get _valid => _number.text.trim().startsWith('+')
      ? _digits.length >= 8
      : _digits.length == 10;

  bool get _clerkTestNumber => RegExp(r'^\+1\d{3}55501\d{2}$').hasMatch(_e164);

  static String _pretty(String n) {
    final d = n.replaceAll(RegExp(r'\D'), '');
    final local = n.startsWith('+91') && d.length == 12 ? d.substring(2) : null;
    if (local != null) {
      return '+91 ${local.substring(0, 5)} ${local.substring(5)}';
    }
    if (d.length == 10) return '${d.substring(0, 5)} ${d.substring(5)}';
    return n;
  }

  static String _clerkMessage(Object e) => e is ClerkError
      ? (e.errors?.errors?.firstOrNull?.fullMessage ??
            "Couldn't send the code. Try again.")
      : "Couldn't reach Art and Artist. Check your connection and try again.";

  Future<void> _send() async {
    final clerk = _clerk;
    if (clerk == null) {
      setState(() => _sent = true);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final existing = clerk.user?.identifierFrom(_e164);
      if (existing == null) {
        await clerk
            .addIdentifyingData(_e164, IdentifierType.phoneNumber)
            .timeout(const Duration(seconds: 20));
      } else if (!existing.isVerified) {
        // Added before but never confirmed: start again.
        await clerk.deleteIdentifyingData(existing);
        await clerk
            .addIdentifyingData(_e164, IdentifierType.phoneNumber)
            .timeout(const Duration(seconds: 20));
      }
      if (mounted) setState(() => _sent = true);
    } catch (e) {
      if (mounted) setState(() => _error = _clerkMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verify(ProfileEdit e) async {
    final notifier = ref.read(viewerEditProfileProvider.notifier);
    final clerk = _clerk;
    if (clerk == null) {
      if (_code.text != _testCode) {
        setState(() => _error = "That code didn't match. Try again.");
        return;
      }
      notifier.set(e.copyWith(phone: () => _digits));
      showToast(context, 'Phone number updated');
      return;
    }
    final ident = clerk.user?.identifierFrom(_e164);
    if (ident == null) return setState(() => _sent = false);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await clerk
          .verifyIdentifyingData(ident, _code.text)
          .timeout(const Duration(seconds: 20));
      final now = clerk.user?.identifierFrom(_e164);
      if (now?.isVerified != true) {
        setState(() => _error = "That code didn't match. Try again.");
        return;
      }
      // It becomes the number the session token carries.
      if (clerk.user?.primaryPhoneNumberId != now!.id) {
        await clerk.updateUser(primaryPhoneNumberId: now.id);
      }
      notifier.set(e.copyWith(phone: () => _e164));
      if (mounted) showToast(context, 'Phone number verified');
      _recordWhenTokenUpdates();
    } catch (err) {
      if (mounted) {
        setState(
          () => _error =
              err is ClerkError &&
                  (err.errors?.errors?.any(
                        (x) =>
                            x.code == 'form_code_incorrect' ||
                            x.code == 'verification_failed',
                      ) ??
                      false)
              ? "That code didn't match. Try again."
              : _clerkMessage(err),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// The session token picks up the new number within a minute; record it
  /// in the database then (it's also recorded at every sign-in).
  void _recordWhenTokenUpdates() {
    // Saved at once from Clerk itself; the token route stays as a fallback.
    syncContact(ref);
    final account = ref.read(accountRepositoryProvider);
    for (final wait in const [5, 30, 65]) {
      Future.delayed(Duration(seconds: wait), account.syncPhone);
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = ref.watch(viewerEditProfileProvider);
    final notifier = ref.read(viewerEditProfileProvider.notifier);
    // Signed in for real: what Clerk has verified is the truth.
    final clerkPhone = _clerk?.user?.phoneNumbers
        ?.where((p) => p.isVerified)
        .map((p) => p.identifier)
        .firstOrNull;
    final verified = _clerk == null ? e.phone : clerkPhone;
    if (verified != null) {
      return Row(
        children: [
          Icon(LucideIcons.check, size: 18, color: AppColors.accent),
          const SizedBox(width: 8),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: _pretty(verified),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const TextSpan(text: ' verified'),
                ],
              ),
              style: const TextStyle(fontSize: 16),
            ),
          ),
          AppButton(
            'Change',
            size: ButtonSize.s,
            variant: ButtonVariant.plain,
            onTap: () async {
              final clerk = _clerk;
              if (clerk?.user?.identifierFrom(verified) case final id?) {
                try {
                  await clerk!.deleteIdentifyingData(id);
                } catch (_) {}
              }
              notifier.set(e.copyWith(phone: () => null));
              if (mounted) {
                setState(() {
                  _sent = false;
                  _code.clear();
                });
              }
            },
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Helps us match production credits and keep your professional record connected to you. Never shown on your profile.',
          style: AppText.meta,
        ),
        const SizedBox(height: 12),
        const FieldLabel('Mobile number'),
        Row(
          // Level with the field, not the field and its error together.
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!_number.text.trim().startsWith('+')) ...[
              Padding(
                padding: const EdgeInsets.only(top: 17),
                child: Text(
                  '+91',
                  style: TextStyle(fontSize: 17, color: AppColors.text2),
                ),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: AppField(
                controller: _number,
                keyboardType: TextInputType.phone,
                hint: '98480 12345',
                errorText: _sent ? null : _error,
                onChanged: (_) => setState(() {
                  _sent = false;
                  _error = null;
                }),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (!_sent)
          AppButton(
            'Send code',
            size: ButtonSize.l,
            variant: ButtonVariant.secondary,
            busy: _busy,
            onTap: _valid && !_busy ? _send : null,
          )
        else ...[
          if (_clerk == null)
            TestCodeNote(
              what: 'text message',
              code: _testCode,
              onUse: () => _code.text = _testCode,
            )
          else if (_clerkTestNumber)
            TestCodeNote(
              what: 'text message',
              code: _clerkTestCode,
              onUse: () => _code.text = _clerkTestCode,
            )
          else
            Text(
              'We sent a 6-digit code to ${_pretty(_e164)}.',
              style: AppText.meta,
            ),
          const SizedBox(height: 10),
          AppField(
            controller: _code,
            keyboardType: TextInputType.number,
            maxLength: 6,
            hint: '••••••',
            errorText: _error,
          ),
          const SizedBox(height: 10),
          AppButton(
            'Verify',
            size: ButtonSize.l,
            variant: ButtonVariant.secondary,
            busy: _busy,
            onTap: _code.text.length == 6 && !_busy ? () => _verify(e) : null,
          ),
        ],
      ],
    );
  }
}
