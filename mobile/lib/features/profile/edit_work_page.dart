import '../../core/config/env.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_photo.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/form_bits.dart';
import '../../core/widgets/group_list.dart';
import '../../core/widgets/media_pick.dart';
import '../../data/catalog.dart';
import '../../data/models.dart';
import '../../data/profiles.dart';
import 'edit_profile_screen.dart';
import 'profile_data.dart';
import 'profile_fields.dart';
import 'widgets/profile_widgets.dart';
import '../../core/widgets/key_tap.dart';

/// The cover a person chose, resolved to an image and framing.
(Media?, Alignment) resolveCover(
  CoverChoice c, {
  required Person person,
  required List<WorkImage> portfolio,
  required Reel? reel,
  required Catalog catalog,
}) {
  final media = switch (c.kind) {
    'showreel' => reel?.cover,
    'portfolio' =>
      c.index != null && c.index! < portfolio.length
          ? portfolio[c.index!].media
          : null,
    'project' =>
      c.projectId == null ? null : catalog.project(c.projectId!).media,
    _ => person.photo,
  };
  final align = c.kind == 'auto' ? const Alignment(0, -0.5) : c.alignment;
  return (media ?? person.photo, align);
}

/// Profile cover, showreel, portfolio and featured work (`$z`).
class EditWorkPage extends ConsumerStatefulWidget {
  const EditWorkPage({super.key});

  @override
  ConsumerState<EditWorkPage> createState() => _EditWorkPageState();
}

class _EditWorkPageState extends ConsumerState<EditWorkPage> {
  late final _id = ref.read(catalogProvider).viewer.id;
  late final _e = ref.read(viewerEditProfileProvider);
  late final _extra = ref.read(profileExtraProvider(_id));
  late final _startImages = ref.read(portfolioProvider(_id));
  late Reel? _reel = _extra.reel;
  late Reel? _draft = _e.reelDraft;
  late CoverChoice _cover = _e.cover;
  late List<WorkImage> _images = [..._startImages];
  late List<FeaturedWork> _featured = [..._e.featured];

  bool get _dirty =>
      _reel != _extra.reel ||
      _draft != _e.reelDraft ||
      _cover != _e.cover ||
      _images.length != _startImages.length ||
      [
        for (var i = 0; i < _images.length; i++) _images[i] != _startImages[i],
      ].contains(true) ||
      _featured.join() != _e.featured.join();

  void _move<T>(List<T> list, int i, int by) {
    final item = list.removeAt(i);
    list.insert((i + by).clamp(0, list.length), item);
  }

  void _save() {
    ref.read(viewerPortfolioProvider.notifier).set(_images);
    final next = _e.copyWith(
      cover: _cover,
      featured: _featured,
      reelDraft: () => _draft,
    );
    final base = ref.read(profileExtraProvider(_id));
    // A reel removed here has to clear what copyWith would keep.
    ref
        .read(viewerExtraProvider.notifier)
        .set(
          ProfileExtra(
            skills: base.skills,
            details: base.details,
            links: base.links,
            workLinks: base.workLinks,
            reel: _reel,
          ),
        );
    saveProfileEdit(context, ref, next, toast: 'Work saved');
  }

  @override
  Widget build(BuildContext context) {
    final c = ref.watch(catalogProvider);
    final person = ref.watch(profilePersonProvider(_id));
    final work = craftWork(_e.craft);
    // Shared projects the person owns or is credited on (`_p`).
    final credited = {
      for (final cr in ref.watch(profileCreditsProvider(_id))) cr.project.id,
    };
    final projects = [
      for (final p in c.projects)
        if (p.shared && (p.ownerId == _id || credited.contains(p.id))) p,
    ];

    final featured = _Section(
      title: 'Featured work',
      note:
          'Selected projects, credits or external work. Featuring a project never creates a credit.',
      children: [
        for (final (i, f) in _featured.indexed)
          _FeaturedRow(
            title: f.isProject ? c.project(f.projectId!).title : f.title,
            kind: f.isProject ? 'Art and Artist project' : 'External work',
            first: i == 0,
            last: i == _featured.length - 1,
            onEdit: f.isProject ? null : () => _external(f),
            onUp: () => setState(() => _move(_featured, i, -1)),
            onDown: () => setState(() => _move(_featured, i, 1)),
            onRemove: () => setState(() => _featured.removeAt(i)),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: AppButton(
            'Add featured work',
            icon: LucideIcons.plus,
            size: ButtonSize.s,
            variant: ButtonVariant.secondary,
            onTap: () => _addFeatured(projects),
          ),
        ),
      ],
    );

    final reelEditor = ReelField(
      reel: _reel,
      draft: _draft,
      onReel: (r) => setState(() => _reel = r),
      onDraft: (r) => setState(() => _draft = r),
    );

    return EditFrame(
      title: work.reel != null ? 'Portfolio & showreel' : 'Your work',
      dirty: _dirty,
      onSave: _save,
      children: [
        _CoverPicker(
          person: person,
          value: _cover,
          images: _images,
          reel: _reel,
          projects: projects,
          credits: ref.watch(profileCreditsProvider(_id)).length,
          onChanged: (v) => setState(() => _cover = v),
        ),
        if (work.reel == null && work.images == null) featured,
        if (work.reel != null)
          _Section(
            title: 'Showreel',
            note: 'One primary professional video. Optional.',
            children: [reelEditor],
          )
        else
          _Optional(label: 'Showreel (optional)', child: reelEditor),
        if (work.images != null)
          _Section(
            title: 'Portfolio',
            note:
                '${work.images == 'Portfolio' ? 'Images and visual work' : work.images} · first image is the cover',
            children: [
              GridView.count(
                crossAxisCount: 3,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                children: [
                  for (final (i, w) in _images.indexed)
                    _ImageTile(
                      image: w,
                      cover: i == 0,
                      label: 'Portfolio image ${i + 1}. Options',
                      onTap: () => _imageOptions(i),
                    ),
                  Semantics(
                    button: true,
                    label: 'Add portfolio images',
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: TapDetector(
                        onTap: () async {
                          final picked = await pickPhotos(context);
                          if (picked.isNotEmpty) {
                            setState(
                              () => _images = [
                                ..._images,
                                for (final m in picked) WorkImage(m, ''),
                              ],
                            );
                          }
                        },
                        child: Container(
                          decoration: BoxDecoration(
                            color: AppColors.fill,
                            borderRadius: BorderRadius.circular(AppRadii.m),
                          ),
                          child: const Icon(LucideIcons.plus, size: 20),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        if (work.reel != null || work.images != null) featured,
      ],
    );
  }

  void _imageOptions(int i) => showAppSheet<void>(
    context,
    title: 'Portfolio image',
    builder: (sheet) {
      void then(VoidCallback f) {
        Navigator.pop(sheet);
        setState(f);
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppButton(
            'Reposition',
            variant: ButtonVariant.secondary,
            onTap: () {
              Navigator.pop(sheet);
              _reposition(i);
            },
          ),
          const SizedBox(height: 12),
          Group(
            children: [
              if (i > 0) ...[
                GroupRow(
                  icon: LucideIcons.check,
                  label: 'Make cover',
                  onTap: () => then(() => _move(_images, i, -i)),
                ),
                GroupRow(
                  icon: LucideIcons.arrowUp,
                  label: 'Move earlier',
                  onTap: () => then(() => _move(_images, i, -1)),
                ),
              ],
              if (i < _images.length - 1)
                GroupRow(
                  icon: LucideIcons.arrowDown,
                  label: 'Move later',
                  onTap: () => then(() => _move(_images, i, 1)),
                ),
              GroupRow(
                icon: LucideIcons.trash2,
                label: 'Remove image',
                onTap: () => then(() => _images.removeAt(i)),
              ),
            ],
          ),
        ],
      );
    },
  );

  void _reposition(int i) => showAppSheet<void>(
    context,
    title: 'Reposition',
    tall: true,
    builder: (sheet) => StatefulBuilder(
      builder: (context, set) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Reposition(
            media: _images[i].media,
            value: _images[i].align,
            title: '',
            onChanged: (a) {
              final w = _images[i];
              setState(
                () => _images[i] = WorkImage(w.media, w.caption, align: a),
              );
              set(() {});
            },
          ),
          AppButton(
            'Done',
            size: ButtonSize.l,
            onTap: () => Navigator.pop(sheet),
          ),
        ],
      ),
    ),
  );

  void _addFeatured(List<Project> projects) => showAppSheet<void>(
    context,
    title: 'Add featured work',
    tall: true,
    builder: (sheet) {
      final available = [
        for (final p in projects)
          if (!_featured.any((f) => f.projectId == p.id)) p,
      ];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppButton(
            'Add external work link',
            variant: ButtonVariant.secondary,
            onTap: () {
              Navigator.pop(sheet);
              _external(null);
            },
          ),
          const SizedBox(height: 18),
          Text(
            'Your public projects and accepted credits',
            style: TextStyle(fontSize: 14, color: AppColors.text2),
          ),
          const SizedBox(height: 8),
          if (available.isNotEmpty)
            Group(
              children: [
                for (final p in available)
                  GroupRow(
                    label: p.title,
                    onTap: () {
                      Navigator.pop(sheet);
                      setState(
                        () => _featured = [
                          ..._featured,
                          FeaturedWork.project(
                            'f-${DateTime.now().microsecondsSinceEpoch}',
                            p.id,
                          ),
                        ],
                      );
                    },
                  ),
              ],
            )
          else
            Text(
              'Shared independent projects and credits accepted on public projects appear here.',
              style: AppText.meta,
            ),
        ],
      );
    },
  );

  void _external(FeaturedWork? editing) {
    final title = TextEditingController(text: editing?.title ?? '');
    final url = TextEditingController(text: editing?.url ?? '');
    final valid = RegExp(r'^https://[^\s]+\.[^\s]+');
    showAppSheet<void>(
      context,
      title: 'External work',
      builder: (sheet) => StatefulBuilder(
        builder: (context, set) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const FieldLabel('Work title'),
            AppField(controller: title, onChanged: (_) => set(() {})),
            const SizedBox(height: 14),
            const FieldLabel('Work link'),
            AppField(
              controller: url,
              keyboardType: TextInputType.url,
              onChanged: (_) => set(() {}),
            ),
            const SizedBox(height: 16),
            AppButton(
              'Done',
              size: ButtonSize.l,
              onTap:
                  title.text.trim().isEmpty || !valid.hasMatch(url.text.trim())
                  ? null
                  : () {
                      final item = FeaturedWork.external(
                        editing?.id ??
                            'f-${DateTime.now().microsecondsSinceEpoch}',
                        title.text.trim(),
                        url.text.trim(),
                      );
                      setState(() {
                        final i = _featured.indexWhere((f) => f.id == item.id);
                        _featured = i < 0
                            ? [..._featured, item]
                            : ([..._featured]..[i] = item);
                      });
                      Navigator.pop(sheet);
                    },
            ),
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.note,
    required this.children,
  });

  final String title;
  final String note;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: AppText.sectionTitle),
          const SizedBox(height: 4),
          Text(note, style: AppText.meta),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }
}

class _Optional extends StatefulWidget {
  const _Optional({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  State<_Optional> createState() => _OptionalState();
}

class _OptionalState extends State<_Optional> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: TapDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _open = !_open),
              child: SizedBox(
                height: 44,
                child: Row(
                  children: [
                    Icon(
                      _open
                          ? LucideIcons.chevronDown
                          : LucideIcons.chevronRight,
                      size: 18,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      widget.label,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_open) widget.child,
        ],
      ),
    );
  }
}

class _ImageTile extends StatelessWidget {
  const _ImageTile({
    required this.image,
    required this.cover,
    required this.label,
    required this.onTap,
  });

  final WorkImage image;
  final bool cover;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: TapDetector(
          onTap: onTap,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadii.m),
            child: Stack(
              fit: StackFit.expand,
              children: [
                AppPhoto(image.media, alignment: image.align),
                if (cover)
                  Positioned(
                    left: 6,
                    bottom: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xB3000000),
                        borderRadius: BorderRadius.circular(AppRadii.pill),
                      ),
                      child: const Text(
                        'Cover',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FeaturedRow extends StatelessWidget {
  const _FeaturedRow({
    required this.title,
    required this.kind,
    required this.first,
    required this.last,
    required this.onEdit,
    required this.onUp,
    required this.onDown,
    required this.onRemove,
  });

  final String title;
  final String kind;
  final bool first;
  final bool last;
  final VoidCallback? onEdit;
  final VoidCallback onUp;
  final VoidCallback onDown;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title.isEmpty ? 'Selected work' : title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(kind, style: AppText.meta),
              ],
            ),
          ),
          if (onEdit != null)
            AppButton(
              'Edit',
              size: ButtonSize.s,
              variant: ButtonVariant.plain,
              onTap: onEdit,
            ),
          IconButton(
            tooltip: 'Move $title earlier',
            icon: const Icon(LucideIcons.arrowUp, size: 16),
            onPressed: first ? null : onUp,
          ),
          IconButton(
            tooltip: 'Move $title later',
            icon: const Icon(LucideIcons.arrowDown, size: 16),
            onPressed: last ? null : onDown,
          ),
          IconButton(
            tooltip: 'Remove $title',
            icon: const Icon(LucideIcons.trash2, size: 16),
            onPressed: onRemove,
          ),
        ],
      ),
    );
  }
}

/// The image that introduces you, with a live preview of the profile
/// header (`Lz`).
class _CoverPicker extends StatelessWidget {
  const _CoverPicker({
    required this.person,
    required this.value,
    required this.images,
    required this.reel,
    required this.projects,
    required this.credits,
    required this.onChanged,
  });

  final Person person;
  final CoverChoice value;
  final List<WorkImage> images;
  final Reel? reel;
  final List<Project> projects;
  final int credits;
  final ValueChanged<CoverChoice> onChanged;

  @override
  Widget build(BuildContext context) {
    final options = <(CoverChoice, String, Media?)>[
      (const CoverChoice(), 'Automatic · portrait or selected work', null),
      if (person.photo != null)
        (const CoverChoice(kind: 'portrait'), 'Profile portrait', person.photo),
      if (reel != null)
        (const CoverChoice(kind: 'showreel'), 'Showreel poster', reel!.cover),
      for (final (i, w) in images.indexed)
        (
          CoverChoice(kind: 'portfolio', index: i),
          'Portfolio image ${i + 1}',
          w.media,
        ),
      for (final p in projects)
        (CoverChoice(kind: 'project', projectId: p.id), p.title, p.media),
    ];
    bool same(CoverChoice a) =>
        a.kind == value.kind &&
        a.index == value.index &&
        a.projectId == value.projectId;
    final media = switch (value.kind) {
      'showreel' => reel?.cover,
      'portfolio' =>
        value.index != null && value.index! < images.length
            ? images[value.index!].media
            : null,
      'project' =>
        projects.where((p) => p.id == value.projectId).firstOrNull?.media,
      _ => person.photo,
    };
    Widget slider(
      String label,
      double v,
      double min,
      double max,
      ValueChanged<double> set,
    ) => Row(
      children: [
        SizedBox(
          width: 120,
          child: Text(
            label,
            style: TextStyle(fontSize: 14, color: AppColors.text2),
          ),
        ),
        Expanded(
          child: Slider(
            value: v.clamp(min, max),
            min: min,
            max: max,
            activeColor: AppColors.action,
            onChanged: set,
          ),
        ),
      ],
    );

    return _Section(
      title: 'Profile cover',
      note:
          'Choose the image that introduces you. Mark the subject with the focus controls. Keep the eyes and mouth inside the protected subject region. Check the preview before saving. Showreels use a still poster.',
      children: [
        Center(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadii.l),
            child: SizedBox(
              width: 196,
              height: 196 * 852 / 393,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (media != null)
                    AppPhoto(
                      media,
                      alignment: value.kind == 'auto'
                          ? const Alignment(0, -0.5)
                          : value.alignment,
                    )
                  else
                    ColoredBox(
                      color: AppColors.tint,
                      child: const Center(
                        child: Text(
                          'Made of stories.\nDefined by your work.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: [0.45, 1],
                        colors: [Color(0x00000000), Color(0xCC000000)],
                      ),
                    ),
                  ),
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: value.higher ? 110 : 52,
                    child: DefaultTextStyle(
                      style: const TextStyle(color: Colors.white, fontSize: 9),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            person.name,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            person.role,
                            style: const TextStyle(fontSize: 11),
                          ),
                          Text(
                            '${person.city} · ${person.languages.join(', ')}',
                          ),
                          Text(
                            '$credits verified credits${person.years > 0 ? ' · ${person.years} years active' : ''}',
                          ),
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0x33FFFFFF),
                              borderRadius: BorderRadius.circular(
                                AppRadii.pill,
                              ),
                            ),
                            child: const Text('Edit profile'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Positioned(
                    bottom: 12,
                    left: 0,
                    right: 0,
                    child: Text(
                      'Explore work ↓',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white, fontSize: 9),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'Identity placement',
          style: TextStyle(fontSize: 14, color: AppColors.text2),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            PillChip(
              label: 'Lower-middle (recommended)',
              on: !value.higher,
              onTap: () => onChanged(value.copyWith(higher: false)),
            ),
            PillChip(
              label: 'Slightly higher',
              on: value.higher,
              onTap: () => onChanged(value.copyWith(higher: true)),
            ),
          ],
        ),
        if (media != null && value.kind != 'auto') ...[
          const SizedBox(height: 10),
          slider(
            'Horizontal focus',
            value.focusX,
            0,
            100,
            (v) => onChanged(value.copyWith(focusX: v)),
          ),
          slider(
            'Vertical focus',
            value.focusY,
            0,
            100,
            (v) => onChanged(value.copyWith(focusY: v)),
          ),
          slider(
            'Protected subject height',
            value.subject,
            8,
            50,
            (v) => onChanged(value.copyWith(subject: v)),
          ),
        ],
        const SizedBox(height: 10),
        for (final (choice, label, thumb) in options)
          InkWell(
            onTap: () => onChanged(
              CoverChoice(
                kind: choice.kind,
                index: choice.index,
                projectId: choice.projectId,
                higher: value.higher,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Icon(
                    same(choice)
                        ? Icons.radio_button_checked
                        : Icons.radio_button_off,
                    size: 20,
                    color: same(choice) ? AppColors.action : AppColors.text2,
                  ),
                  const SizedBox(width: 10),
                  if (thumb != null) ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: SizedBox.square(
                        dimension: 36,
                        child: AppPhoto(thumb),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: Text(label, style: const TextStyle(fontSize: 15)),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Showreel: play it, edit it, or add one by upload or link (`ep`).
/// The showreel, its private draft, and Add / Edit (`ep`).
class ReelField extends StatelessWidget {
  const ReelField({
    super.key,
    required this.reel,
    required this.draft,
    required this.onReel,
    required this.onDraft,
    this.fill = false,
  });

  /// Stretch "+ Add showreel" to the full width.
  final bool fill;

  final Reel? reel;
  final Reel? draft;
  final ValueChanged<Reel?> onReel;
  final ValueChanged<Reel?> onDraft;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: fill
          ? CrossAxisAlignment.stretch
          : CrossAxisAlignment.start,
      children: [
        if (reel != null) ...[
          ReelCard(reel!),
          const SizedBox(height: 10),
          AppButton(
            'Edit showreel',
            size: ButtonSize.s,
            variant: ButtonVariant.secondary,
            onTap: () => _edit(context, reel!, link: reel!.file == null),
          ),
        ],
        if (draft != null) ...[
          const SizedBox(height: 14),
          Text(
            'Replacement draft',
            style: TextStyle(fontSize: 14, color: AppColors.text2),
          ),
          const SizedBox(height: 8),
          ReelCard(draft!),
          Text(
            'Private device preview · not uploaded or published',
            style: AppText.meta,
          ),
          const SizedBox(height: 8),
          AppButton(
            'Edit draft',
            size: ButtonSize.s,
            variant: ButtonVariant.secondary,
            onTap: () => _edit(context, draft!, link: false),
          ),
        ],
        if (reel == null && draft == null)
          AppButton(
            '+ Add showreel',
            variant: ButtonVariant.secondary,
            expand: fill,
            onTap: () => _add(context),
          ),
      ],
    );
  }

  void _add(BuildContext context) {
    // Signed in, reels are links until video hosting exists.
    if (Env.clerkConfigured) {
      _edit(
        context,
        Reel('Showreel', const Media('covers/neela'), '', url: ''),
        link: true,
      );
      return;
    }
    _addFrom(context);
  }

  void _addFrom(BuildContext context) => showAppSheet<void>(
    context,
    title: 'Add showreel',
    builder: (sheet) => Group(
      children: [
        GroupRow(
          icon: LucideIcons.upload,
          label: 'Upload video',
          detail: 'Choose a video from your device',
          onTap: () {
            Navigator.pop(sheet);
            _edit(
              context,
              Reel('Showreel', const Media('covers/neela'), '', file: ''),
              link: false,
            );
          },
        ),
        GroupRow(
          icon: LucideIcons.link,
          label: 'Add video link',
          detail: 'YouTube or Vimeo',
          onTap: () {
            Navigator.pop(sheet);
            _edit(
              context,
              Reel('Showreel', const Media('covers/neela'), '', url: ''),
              link: true,
            );
          },
        ),
      ],
    ),
  );

  void _edit(BuildContext context, Reel start, {required bool link}) =>
      showAppSheet<void>(
        context,
        title: 'Showreel',
        tall: true,
        builder: (sheet) => _ReelEditor(
          start: start,
          link: link,
          existing: reel != null || draft != null,
          onDone: (r) {
            Navigator.pop(sheet);
            if (link) {
              onReel(r);
              onDraft(null);
            } else {
              onDraft(r);
            }
          },
          onRemove: () {
            Navigator.pop(sheet);
            link ? onReel(null) : onDraft(null);
          },
          onReplace: () {
            Navigator.pop(sheet);
            _add(context);
          },
        ),
      );
}

class _ReelEditor extends StatefulWidget {
  const _ReelEditor({
    required this.start,
    required this.link,
    required this.existing,
    required this.onDone,
    required this.onRemove,
    required this.onReplace,
  });

  final Reel start;
  final bool link;
  final bool existing;
  final ValueChanged<Reel> onDone;
  final VoidCallback onRemove;
  final VoidCallback onReplace;

  @override
  State<_ReelEditor> createState() => _ReelEditorState();
}

class _ReelEditorState extends State<_ReelEditor> {
  late final _url = TextEditingController(text: widget.start.url ?? '');
  late final _title = TextEditingController(text: widget.start.title);
  late Media _cover = widget.start.cover;
  late String? _file = widget.start.file;
  bool _preparing = false;

  static final _video = RegExp(
    r'^https://(www\.)?(youtube\.com/watch\?v=|youtu\.be/|vimeo\.com/\d+)',
  );

  @override
  void dispose() {
    _url.dispose();
    _title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final linkOk = _video.hasMatch(_url.text.trim());
    final ready =
        !_preparing &&
        _title.text.trim().isNotEmpty &&
        (widget.link ? linkOk : (_file ?? '').isNotEmpty);
    return StatefulBuilder(
      builder: (context, set) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!widget.link) ...[
            Text(
              'Choose an export up to 3 minutes, 200 MB and 1080p. MP4, MOV or WebM.',
              style: AppText.meta,
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.fill,
                borderRadius: BorderRadius.circular(AppRadii.m),
              ),
              child: const Text(
                'Uploads are not connected yet. You can keep a private device preview. It will not appear on your public profile.',
                style: TextStyle(fontSize: 14, height: 1.4),
              ),
            ),
            const SizedBox(height: 10),
            AppButton(
              (_file ?? '').isEmpty ? 'Choose video' : 'Replace video file',
              variant: ButtonVariant.secondary,
              onTap: _preparing
                  ? null
                  : () async {
                      setState(() => _preparing = true);
                      final path = await pickVideoFile(context);
                      setState(() {
                        _preparing = false;
                        if (path != null) _file = path;
                      });
                    },
            ),
            if (_preparing)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('Preparing device preview…', style: AppText.meta),
              ),
          ] else ...[
            const FieldLabel('Video link'),
            AppField(
              controller: _url,
              keyboardType: TextInputType.url,
              hint: 'YouTube or Vimeo',
              onChanged: (_) => setState(() {}),
              errorText: _url.text.isNotEmpty && !linkOk
                  ? 'Use a specific HTTPS YouTube or Vimeo video link.'
                  : null,
            ),
          ],
          const SizedBox(height: 14),
          const FieldLabel('Display title'),
          AppField(
            controller: _title,
            maxLength: 200,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadii.m),
            child: SizedBox(height: 140, child: AppPhoto(_cover)),
          ),
          const SizedBox(height: 10),
          AppButton(
            'Change cover',
            variant: ButtonVariant.secondary,
            onTap: () async {
              final m = await pickPhoto(context, title: 'Cover image');
              if (m != null) setState(() => _cover = m);
            },
          ),
          const SizedBox(height: 8),
          AppButton(
            'Replace showreel',
            variant: ButtonVariant.secondary,
            onTap: widget.onReplace,
          ),
          const SizedBox(height: 14),
          AppButton(
            widget.link ? 'Done' : 'Keep private draft',
            size: ButtonSize.l,
            onTap: ready
                ? () => widget.onDone(
                    Reel(
                      _title.text.trim(),
                      _cover,
                      widget.start.duration,
                      url: widget.link ? _url.text.trim() : null,
                      file: widget.link ? null : _file,
                    ),
                  )
                : null,
          ),
          if (widget.existing) ...[
            const SizedBox(height: 10),
            AppButton(
              widget.link ? 'Remove showreel' : 'Remove draft',
              size: ButtonSize.l,
              variant: ButtonVariant.danger,
              onTap: widget.onRemove,
            ),
          ],
        ],
      ),
    );
  }
}
