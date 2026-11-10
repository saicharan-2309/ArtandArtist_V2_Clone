import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/format.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_photo.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/form_bits.dart';
import '../../core/widgets/media_pick.dart';
import '../../core/widgets/nav_bar.dart';
import '../../core/widgets/pressable.dart';
import '../../data/catalog.dart';
import '../../data/house.dart';
import '../../data/models.dart';

const projectStages = [
  'Development',
  'Pre-production',
  'Shooting',
  'Post-production',
  'Released',
];

/// The format as it was chosen ("Feature", not "Feature film").
String formatName(String f) => switch (f) {
  'Feature film' => 'Feature',
  'Web series' => 'Series',
  'Short film' => 'Short',
  'Docuseries' => 'Documentary',
  _ => f,
};

/// "Untitled Telugu feature" for projects announced without a title.
String untitledFor(Project p) {
  final parts = p.format.split(' · ');
  final lang = parts.length > 1 ? parts[1].split(', ').first : '';
  return 'Untitled ${[if (lang.isNotEmpty) lang, formatName(parts.first).toLowerCase()].join(' ')}';
}

/// Public title, logline, stage, image and release date (`oO`).
Future<void> showProjectDetailsSheet(BuildContext context, String projectId) =>
    showAppSheet<void>(
      context,
      title: 'Details',
      tall: true,
      builder: (_) => _Details(projectId: projectId, outer: context),
    );

class _Details extends ConsumerStatefulWidget {
  const _Details({required this.projectId, required this.outer});

  final String projectId;
  final BuildContext outer;

  @override
  ConsumerState<_Details> createState() => _DetailsState();
}

class _DetailsState extends ConsumerState<_Details> {
  late final _p = ref.read(catalogProvider).project(widget.projectId);
  late final _title = TextEditingController(
    text: _p.shared || _p.title != _p.workingTitle ? _p.title : '',
  );
  late final _logline = TextEditingController(text: _p.logline);
  late String _stage = _p.stage;
  late Media _image = _p.media;

  /// Artwork added: the project had some, or one was picked here.
  late bool _hasImage = _p.poster;
  bool _picked = false;
  late DateTime? _release = _p.releaseDate;

  @override
  void dispose() {
    _title.dispose();
    _logline.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final m = await pickPhoto(context, title: 'Add a project image');
    if (m != null && mounted) {
      setState(() {
        _image = m;
        _hasImage = _picked = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final house = _p.orgIds.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FieldLabel('Public title'),
        AppField(controller: _title, hint: 'Not announced'),
        const SizedBox(height: 16),
        const FieldLabel('Logline'),
        AppField(
          controller: _logline,
          maxLines: 3,
          minLines: 2,
          maxLength: 200,
          hint: 'One line about the story',
        ),
        const SizedBox(height: 16),
        const FieldLabel('Stage'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final s in projectStages)
              PillChip(
                label: s,
                on: _stage == s,
                onTap: () => setState(() => _stage = s),
              ),
          ],
        ),
        const SizedBox(height: 16),
        const FieldLabel('Project image'),
        if (_hasImage)
          Pressable(
            onTap: _pickImage,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadii.m),
              child: SizedBox(height: 160, child: AppPhoto(_image)),
            ),
          )
        else
          Align(
            alignment: Alignment.centerLeft,
            child: AppButton(
              'Add a project image',
              icon: LucideIcons.imagePlus,
              variant: ButtonVariant.outline,
              onTap: _pickImage,
            ),
          ),
        if (house) ...[
          const SizedBox(height: 16),
          const FieldLabel('Release date'),
          AppButton(
            _release == null ? 'Choose' : Fmt.dayDate(_release!),
            icon: LucideIcons.calendar,
            variant: ButtonVariant.outline,
            onTap: () async {
              final now = DateTime.now();
              final d = await showDatePicker(
                context: context,
                initialDate: _release ?? now,
                firstDate: DateTime(now.year - 5),
                lastDate: DateTime(now.year + 5),
              );
              if (d != null) setState(() => _release = d);
            },
          ),
        ],
        const SizedBox(height: 20),
        AppButton(
          'Save',
          size: ButtonSize.l,
          onTap: () {
            ref
                .read(projectEditsProvider.notifier)
                .apply(
                  _p.id,
                  ProjectEdit(
                    title: _title.text.trim().isEmpty
                        ? null
                        : _title.text.trim(),
                    logline: _logline.text.trim(),
                    stage: _stage,
                    media: _picked ? _image : null,
                    releaseDate: _release,
                  ),
                );
            Navigator.pop(context);
            showToast(widget.outer, 'Saved');
          },
        ),
      ],
    );
  }
}

/// What becomes public and what stays private, then share (`aO`).
Future<void> showShareProjectSheet(BuildContext context, String projectId) =>
    showAppSheet<void>(
      context,
      title: 'Share on Art and Artist',
      tall: true,
      builder: (_) => _Share(projectId: projectId, outer: context),
    );

class _Share extends ConsumerStatefulWidget {
  const _Share({required this.projectId, required this.outer});

  final String projectId;
  final BuildContext outer;

  @override
  ConsumerState<_Share> createState() => _ShareState();
}

class _ShareState extends ConsumerState<_Share> {
  late final _p = ref.read(catalogProvider).project(widget.projectId);
  // A public title set in Details is the one to share with.
  late final _title = TextEditingController(
    text: _p.title == _p.workingTitle ? '' : _p.title,
  );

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

  @override
  Widget build(BuildContext context) {
    final c = ref.watch(catalogProvider);
    final p = _p;
    final title = _title.text.trim().isEmpty
        ? untitledFor(p)
        : _title.text.trim();
    final owner = c.projectOwnerName(p);
    final closed = ref.watch(closedRolesProvider);
    final private = ref.watch(privateRolesProvider);
    final roles = c.opportunities.where(
      (o) => o.project == p.title && !closed.containsKey(o.id),
    );
    final open = roles.where((o) => !private.contains(o.id)).length;
    final hidden = roles.length - open;
    final people = ref
        .watch(associationsProvider)
        .where((a) => a.projectId == p.id)
        .toList();
    final accepted = people
        .where((a) => a.credit == CreditState.accepted)
        .length;
    final unaccepted = people
        .where(
          (a) =>
              a.credit != CreditState.accepted && a.credit != CreditState.none,
        )
        .length;

    Widget list(IconData icon, String label, List<String> items) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 13, color: AppColors.text2),
            const SizedBox(width: 6),
            Text(label, style: TextStyle(fontSize: 14, color: AppColors.text2)),
          ],
        ),
        const SizedBox(height: 6),
        for (final i in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              '•  $i',
              style: const TextStyle(fontSize: 15, height: 1.4),
            ),
          ),
        const SizedBox(height: 14),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FieldLabel('Public title'),
        AppField(controller: _title, hint: untitledFor(p)),
        const SizedBox(height: 6),
        Text('Leave empty to announce without a title.', style: AppText.small),
        const SizedBox(height: 18),
        list(LucideIcons.globe, 'Becomes public', [
          'Title: $title',
          '${[formatName(p.format.split(' · ').first), ...p.format.split(' · ').skip(1)].join(', ')}, ${p.stage.toLowerCase()}',
          '$owner as the production',
          if (p.logline.isNotEmpty) 'Logline',
          if (p.poster) 'Artwork',
          open > 0
              ? '$open open ${open == 1 ? 'role' : 'roles'}'
              : 'No open roles',
          accepted > 0
              ? '$accepted accepted ${accepted == 1 ? 'credit' : 'credits'}'
              : 'No credits yet',
        ]),
        list(LucideIcons.lock, 'Stays private', [
          if (_title.text.trim() != p.workingTitle)
            'Working title "${p.workingTitle}"',
          people.isNotEmpty
              ? '${people.length} ${people.length == 1 ? 'person' : 'people'} added to the project'
              : 'People you add later',
          if (hidden > 0) '$hidden private ${hidden == 1 ? 'role' : 'roles'}',
          unaccepted > 0
              ? '$unaccepted ${unaccepted == 1 ? 'credit' : 'credits'} not yet accepted'
              : 'Credits until each person accepts',
        ]),
        AppButton(
          'Share on Art and Artist',
          size: ButtonSize.l,
          onTap: () {
            ref
                .read(projectEditsProvider.notifier)
                .apply(
                  p.id,
                  ProjectEdit(
                    shared: true,
                    title: _title.text.trim().isEmpty
                        ? title
                        : _title.text.trim(),
                  ),
                );
            Navigator.pop(context);
            showToast(widget.outer, 'Shared on Art and Artist as "$title"');
          },
        ),
      ],
    );
  }
}
