import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/routes.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_photo.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/form_bits.dart';
import '../../core/widgets/nav_bar.dart';
import '../../data/catalog.dart';
import '../../data/models.dart';
import '../../data/house.dart';
import '../../data/user_content.dart';
import '../house/house_routes.dart';

/// Start an independent project: private until shared (`newProject`).
Future<void> showNewProjectSheet(BuildContext context) => showAppSheet<void>(
  context,
  title: 'New project',
  tall: true,
  builder: (_) => _Body(outer: context),
);

class _Body extends ConsumerStatefulWidget {
  const _Body({required this.outer});

  final BuildContext outer;

  @override
  ConsumerState<_Body> createState() => _BodyState();
}

class _BodyState extends ConsumerState<_Body> {
  static const _formats = [
    'Feature',
    'Series',
    'Short',
    'Documentary',
    'Music video',
    'Ad film',
  ];
  static const _formatLabels = {
    'Feature': 'Feature film',
    'Series': 'Web series',
    'Short': 'Short film',
  };
  static const _languages = [
    'Telugu',
    'Hindi',
    'Tamil',
    'Malayalam',
    'Kannada',
    'Marathi',
    'Bengali',
    'English',
  ];

  final _title = TextEditingController();
  String? _format = 'Feature';
  final Set<String> _langs = {'Telugu'};

  /// "Untitled Telugu feature", used when no working title is typed.
  String get _untitled =>
      'Untitled ${[for (final l in _languages)
                if (_langs.contains(l)) l].firstOrNull ?? ''} ${(_format ?? '').toLowerCase()}'
          .replaceAll(RegExp(r'\s+'), ' ');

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

  bool get _ready => _format != null && _langs.isNotEmpty;

  void _create() {
    final user = ref.read(userContentProvider.notifier);
    final acting = ref.read(actingProvider);
    final id = user.nextId('project');
    final format = _formatLabels[_format] ?? _format!;
    user.addProject(
      Project(
        id: id,
        title: _title.text.trim().isEmpty ? _untitled : _title.text.trim(),
        year: '${DateTime.now().year + 1}',
        format:
            '$format · ${[for (final l in _languages)
              if (_langs.contains(l)) l].join(', ')}',
        stage: 'Development',
        // No artwork until they add it in Details.
        media: const Media(''),
        poster: false,
        ownerId: acting == 'self' ? ref.read(catalogProvider).viewer.id : null,
        orgIds: acting == 'self' ? const [] : [acting],
        shared: false,
      ),
    );
    Navigator.pop(context);
    widget.outer.push(
      acting == 'self' ? Paths.myProject(id) : HousePaths.project(id),
    );
    showToast(
      widget.outer,
      acting == 'self'
          ? 'Project created. Only ${ref.read(catalogProvider).viewer.name} can see it.'
          : 'Project created. Add roles and people to it here.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final acting = ref.watch(actingProvider);
    final c = ref.watch(catalogProvider);
    final who = acting == 'self' ? c.viewer.name : c.org(acting).name;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const FieldLabel('Working title'),
        AppField(controller: _title, autofocus: true, hint: _untitled),
        const SizedBox(height: 6),
        Text(
          'Only $who sees this. You choose a public title when you share.',
          style: AppText.small,
        ),
        const SizedBox(height: 22),
        const FieldLabel('Format'),
        ChoicePills<String>(
          options: _formats,
          value: _format,
          label: (f) => f,
          onChanged: (f) => setState(() => _format = f),
        ),
        const SizedBox(height: 22),
        const FieldLabel('Language'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final l in _languages)
              PillChip(
                label: l,
                bold: true,
                on: _langs.contains(l),
                onTap: () => setState(
                  () => _langs.contains(l) ? _langs.remove(l) : _langs.add(l),
                ),
              ),
          ],
        ),
        const SizedBox(height: 28),
        AppButton(
          'Create project',
          size: ButtonSize.l,
          expand: true,
          onTap: _ready ? _create : null,
        ),
      ],
    );
  }
}
