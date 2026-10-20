import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/format.dart';
import '../../core/router/routes.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_photo.dart';
import '../../core/widgets/form_bits.dart';
import '../../core/widgets/group_list.dart';
import '../../core/widgets/media_pick.dart';
import '../../core/widgets/nav_bar.dart';
import '../../data/catalog.dart';
import '../../data/profiles.dart';
import 'profile_data.dart';
import 'profile_sheets.dart';

const crafts = [
  'Cinematography',
  'Camera crew',
  'Lighting',
  'Direction',
  'Writing',
  'Production',
  'Editing',
  'Colour',
  'Sound',
  'Music',
  'Production design',
  'Costume',
  'Hair and make-up',
  'Acting',
  'VFX',
];

const languages = [
  'Telugu',
  'Hindi',
  'English',
  'Tamil',
  'Malayalam',
  'Kannada',
  'Marathi',
  'Bengali',
  'Gujarati',
  'Punjabi',
  'Odia',
  'Urdu',
];

class _Crafts extends Notifier<List<String>> {
  @override
  List<String> build() => const ['Cinematography'];
  void set(List<String> v) => state = v;
}

final viewerCraftsProvider = NotifierProvider<_Crafts, List<String>>(
  _Crafts.new,
);

class _Crop extends Notifier<String> {
  @override
  String build() => 'Automatic';
  void set(String v) => state = v;
}

final heroCropProvider = NotifierProvider<_Crop, String>(_Crop.new);

String _more(List<String> items, int show) => items.isEmpty
    ? 'None yet'
    : items.length <= show
    ? items.join(', ')
    : '${items.take(show).join(', ')} +${items.length - show}';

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
    final crafts = ref.watch(viewerCraftsProvider);
    final crop = ref.watch(heroCropProvider);
    // Every craft detail counts towards "+N", as in the prototype.
    final cameraItems = [
      for (final d in extra.details)
        if (d.label != 'Experience' && d.label != 'Work')
          ...d.value.split(', '),
    ];

    void open(Widget page) => Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => page));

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
              GroupRow(
                label: 'Photo & name',
                detail: p.name,
                onTap: () => open(const _NamePage()),
              ),
              GroupRow(
                label: 'Crafts',
                detail: _more(crafts, 2),
                onTap: () => open(const _CraftsPage()),
              ),
              GroupRow(
                label: 'Camera details',
                detail: _more(cameraItems, 2),
                onTap: () => open(const _DetailsPage()),
              ),
              GroupRow(
                label: 'Skills',
                detail: _more([for (final s in extra.skills) s.label], 2),
                onTap: () => open(const _SkillsPage()),
              ),
              GroupRow(
                label: 'Languages',
                detail: _more(p.languages, 3),
                onTap: () => open(const _LanguagesPage()),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Group(
            children: [
              GroupRow(
                label: 'Profile image & crop',
                detail: crop,
                onTap: () => open(const _CropPage()),
              ),
              GroupRow(
                label: 'Portfolio & showreel',
                detail: [
                  if (extra.reel != null) 'Reel',
                  '${portfolio.length} images',
                  '${extra.workLinks.length} link${extra.workLinks.length == 1 ? '' : 's'}',
                ].join(' · '),
                onTap: () => open(const _PortfolioPage()),
              ),
              GroupRow(
                label: 'Work',
                detail: 'Credits and projects',
                onTap: () => context.push(Paths.credits(id)),
              ),
              GroupRow(
                label: 'About',
                detail: bio == null || bio.isEmpty ? 'No bio yet' : 'Bio added',
                onTap: () => open(const _AboutPage()),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Group(
            children: [
              GroupRow(
                label: 'Availability & travel',
                detail: !avail.open
                    ? 'Not open to work'
                    : avail.from == null
                    ? 'Open to work'
                    : 'Open to work from ${Fmt.date(avail.from!)}',
                onTap: () => showAvailabilitySheet(context),
              ),
              GroupRow(
                label: 'Contact & privacy',
                detail: 'Mobile verified',
                onTap: () => context.push(Paths.settings('privacy')),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Shared frame for an edit page: title, body, Save at the bottom.
class _EditPage extends StatelessWidget {
  const _EditPage({
    required this.title,
    required this.children,
    required this.onSave,
  });

  final String title;
  final List<Widget> children;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    return PageScaffold(
      title: title,
      bottom: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpace.gutter,
          8,
          AppSpace.gutter,
          12 + MediaQuery.paddingOf(context).bottom,
        ),
        child: AppButton(
          'Save',
          size: ButtonSize.l,
          expand: true,
          onTap: () {
            onSave();
            Navigator.pop(context);
            showToast(context, 'Profile updated');
          },
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpace.gutter,
          8,
          AppSpace.gutter,
          24,
        ),
        children: children,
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
  late final _name = TextEditingController(text: _p.name);
  late final _role = TextEditingController(text: _p.role);
  late final _city = TextEditingController(text: _p.city);

  @override
  void dispose() {
    _name.dispose();
    _role.dispose();
    _city.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _EditPage(
      title: 'Photo & name',
      onSave: () {
        final bio = ref.read(bioProvider(_id)) ?? '';
        ref
            .read(viewerProfileProvider.notifier)
            .save(
              person: ref
                  .read(profilePersonProvider(_id))
                  .copyWith(
                    name: _name.text.trim().isEmpty
                        ? _p.name
                        : _name.text.trim(),
                    role: _role.text.trim(),
                    city: _city.text.trim(),
                  ),
              bio: bio,
            );
      },
      children: [
        Center(
          child: Column(
            children: [
              Avatar(
                ref.watch(profilePersonProvider(_id)).photo,
                size: 96,
                initials: _p.initials,
              ),
              AppButton(
                'Change photo',
                variant: ButtonVariant.plain,
                onTap: () async {
                  final m = await pickPhoto(context, title: 'Profile photo');
                  if (m != null) {
                    ref.read(viewerProfileProvider.notifier).setPhoto(m);
                  }
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const FieldLabel('Name'),
        AppField(
          controller: _name,
          textCapitalization: TextCapitalization.words,
        ),
        const SizedBox(height: 16),
        const FieldLabel('Headline'),
        AppField(controller: _role, hint: 'Director of Photography'),
        const SizedBox(height: 16),
        const FieldLabel('City'),
        AppField(
          controller: _city,
          textCapitalization: TextCapitalization.words,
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
  late final Set<String> _on = {...ref.read(viewerCraftsProvider)};

  @override
  Widget build(BuildContext context) {
    return _EditPage(
      title: 'Crafts',
      onSave: () => ref.read(viewerCraftsProvider.notifier).set([
        for (final c in crafts)
          if (_on.contains(c)) c,
      ]),
      children: [
        Text(
          'Pick up to three. Your first craft decides which details your profile asks for.',
          style: AppText.meta.copyWith(fontSize: 15),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final c in crafts)
              PillChip(
                label: c,
                on: _on.contains(c),
                onTap: () => setState(() {
                  if (_on.contains(c)) {
                    _on.remove(c);
                  } else if (_on.length < 3) {
                    _on.add(c);
                  }
                }),
              ),
          ],
        ),
      ],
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
  late final Set<String> _on = {
    ...ref.read(profilePersonProvider(_id)).languages,
  };

  @override
  Widget build(BuildContext context) {
    return _EditPage(
      title: 'Languages',
      onSave: () {
        final p = ref.read(profilePersonProvider(_id));
        ref
            .read(viewerProfileProvider.notifier)
            .save(
              person: p.copyWith(
                languages: [
                  for (final l in languages)
                    if (_on.contains(l)) l,
                ],
              ),
              bio: ref.read(bioProvider(_id)) ?? '',
            );
      },
      children: [
        Text(
          'Languages you can work in.',
          style: AppText.meta.copyWith(fontSize: 15),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final l in languages)
              PillChip(
                label: l,
                on: _on.contains(l),
                onTap: () => setState(
                  () => _on.contains(l) ? _on.remove(l) : _on.add(l),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _AboutPage extends ConsumerStatefulWidget {
  const _AboutPage();

  @override
  ConsumerState<_AboutPage> createState() => _AboutPageState();
}

class _AboutPageState extends ConsumerState<_AboutPage> {
  late final _id = ref.read(catalogProvider).viewer.id;
  late final _bio = TextEditingController(
    text: ref.read(bioProvider(_id)) ?? '',
  );

  @override
  void dispose() {
    _bio.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _EditPage(
      title: 'About',
      onSave: () => ref
          .read(viewerProfileProvider.notifier)
          .save(
            person: ref.read(profilePersonProvider(_id)),
            bio: _bio.text.trim(),
          ),
      children: [
        Text(
          'A few lines about the work you do and how you like to work.',
          style: AppText.meta.copyWith(fontSize: 15),
        ),
        const SizedBox(height: 12),
        AppField(controller: _bio, maxLines: 8, minLines: 5, maxLength: 600),
      ],
    );
  }
}

class _SkillsPage extends ConsumerStatefulWidget {
  const _SkillsPage();

  @override
  ConsumerState<_SkillsPage> createState() => _SkillsPageState();
}

class _SkillsPageState extends ConsumerState<_SkillsPage> {
  late final _id = ref.read(catalogProvider).viewer.id;
  late final List<Skill> _skills = [
    ...ref.read(profileExtraProvider(_id)).skills,
  ];
  final _add = TextEditingController();

  @override
  void dispose() {
    _add.dispose();
    super.dispose();
  }

  void _commit() {
    final t = _add.text.trim();
    if (t.isEmpty ||
        _skills.any((s) => s.label.toLowerCase() == t.toLowerCase())) {
      return;
    }
    setState(() => _skills.add(Skill(t)));
    _add.clear();
  }

  @override
  Widget build(BuildContext context) {
    return _EditPage(
      title: 'Skills',
      onSave: () => ref
          .read(viewerExtraProvider.notifier)
          .set(ref.read(profileExtraProvider(_id)).copyWith(skills: _skills)),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final s in _skills)
              InputChip(
                label: Text(
                  s.note == null ? s.label : '${s.label} · ${s.note}',
                ),
                onDeleted: () => setState(() => _skills.remove(s)),
                deleteIcon: const Icon(LucideIcons.x, size: 16),
                backgroundColor: AppColors.fill,
                side: BorderSide.none,
                shape: const StadiumBorder(),
              ),
          ],
        ),
        const SizedBox(height: 16),
        const FieldLabel('Add a skill'),
        AppField(
          controller: _add,
          hint: 'Underwater, Crane, Motion control…',
          suffix: IconButton(
            icon: const Icon(LucideIcons.plus),
            onPressed: _commit,
          ),
        ),
      ],
    );
  }
}

class _DetailsPage extends ConsumerStatefulWidget {
  const _DetailsPage();

  @override
  ConsumerState<_DetailsPage> createState() => _DetailsPageState();
}

class _DetailsPageState extends ConsumerState<_DetailsPage> {
  late final _id = ref.read(catalogProvider).viewer.id;
  late final List<Detail> _details = [
    ...ref.read(profileExtraProvider(_id)).details,
  ];
  late final _controllers = [
    for (final d in _details) TextEditingController(text: d.value),
  ];

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _EditPage(
      title: 'Camera details',
      onSave: () => ref
          .read(viewerExtraProvider.notifier)
          .set(
            ref
                .read(profileExtraProvider(_id))
                .copyWith(
                  details: [
                    for (final (i, d) in _details.indexed)
                      if (_controllers[i].text.trim().isNotEmpty)
                        Detail(d.icon, d.label, _controllers[i].text.trim()),
                  ],
                ),
          ),
      children: [
        for (final (i, d) in _details.indexed) ...[
          FieldLabel(d.label),
          AppField(controller: _controllers[i], maxLines: 2, minLines: 1),
          const SizedBox(height: 16),
        ],
      ],
    );
  }
}

class _CropPage extends ConsumerStatefulWidget {
  const _CropPage();

  @override
  ConsumerState<_CropPage> createState() => _CropPageState();
}

class _CropPageState extends ConsumerState<_CropPage> {
  late String _v = ref.read(heroCropProvider);

  @override
  Widget build(BuildContext context) {
    final p = ref.read(
      profilePersonProvider(ref.read(catalogProvider).viewer.id),
    );
    final align = switch (_v) {
      'Face high' => const Alignment(0, -0.9),
      'Face low' => const Alignment(0, 0.2),
      _ => const Alignment(0, -0.5),
    };
    return _EditPage(
      title: 'Profile image & crop',
      onSave: () => ref.read(heroCropProvider.notifier).set(_v),
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadii.l),
          child: SizedBox(
            height: 320,
            child: AppPhoto(p.photo, alignment: align),
          ),
        ),
        const SizedBox(height: 16),
        Group(
          children: [
            for (final o in ['Automatic', 'Face high', 'Face low'])
              GroupRow(
                label: o,
                selected: o == _v,
                onTap: () => setState(() => _v = o),
              ),
          ],
        ),
      ],
    );
  }
}

class _PortfolioPage extends ConsumerStatefulWidget {
  const _PortfolioPage();

  @override
  ConsumerState<_PortfolioPage> createState() => _PortfolioPageState();
}

class _PortfolioPageState extends ConsumerState<_PortfolioPage> {
  late final _id = ref.read(catalogProvider).viewer.id;
  late final List<WorkImage> _items = [...ref.read(portfolioProvider(_id))];

  @override
  Widget build(BuildContext context) {
    final reel = ref.read(profileExtraProvider(_id)).reel;
    return _EditPage(
      title: 'Portfolio & showreel',
      onSave: () => ref.read(viewerPortfolioProvider.notifier).set(_items),
      children: [
        if (reel != null) ...[
          const FieldLabel('Showreel'),
          Group(
            children: [
              GroupRow(
                icon: LucideIcons.film,
                label: reel.title,
                detail: '${reel.duration} · Vimeo link',
              ),
            ],
          ),
          const SizedBox(height: 20),
        ],
        FieldLabel('Selected work · ${_items.length}'),
        Text(
          'Long-press and drag to reorder. The first image leads your profile.',
          style: AppText.meta,
        ),
        const SizedBox(height: 10),
        ReorderableListView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: true,
          onReorderItem: (a, b) => setState(() {
            final item = _items.removeAt(a);
            _items.insert(b, item);
          }),
          children: [
            for (final w in _items)
              Padding(
                key: ObjectKey(w),
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadii.s),
                      child: SizedBox(
                        width: 72,
                        height: 54,
                        child: AppPhoto(w.media),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        w.caption.isEmpty ? 'Untitled' : w.caption,
                        style: const TextStyle(fontSize: 15),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Remove',
                      icon: const Icon(LucideIcons.trash2, size: 18),
                      onPressed: () => setState(() => _items.remove(w)),
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        AppButton(
          'Add images',
          icon: LucideIcons.plus,
          variant: ButtonVariant.outline,
          onTap: () async {
            final picked = await pickPhotos(context);
            if (picked.isNotEmpty) {
              setState(
                () => _items.addAll([for (final m in picked) WorkImage(m, '')]),
              );
            }
          },
        ),
      ],
    );
  }
}
