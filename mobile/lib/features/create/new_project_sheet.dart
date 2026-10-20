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
import '../../data/user_content.dart';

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
  String? _format;
  final Set<String> _langs = {};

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

  bool get _ready =>
      _title.text.trim().isNotEmpty && _format != null && _langs.isNotEmpty;

  void _create() {
    final user = ref.read(userContentProvider.notifier);
    final id = user.nextId('project');
    final format = _formatLabels[_format] ?? _format!;
    user.addProject(
      Project(
        id: id,
        title: _title.text.trim(),
        year: '${DateTime.now().year + 1}',
        format:
            '$format · ${[for (final l in _languages)
              if (_langs.contains(l)) l].join(', ')}',
        stage: 'Development',
        media: const Media('covers/salt-water'),
        ownerId: ref.read(catalogProvider).viewer.id,
      ),
    );
    Navigator.pop(context);
    widget.outer.push(Paths.project(id));
    showToast(widget.outer, 'Project created. Only you can see it for now.');
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(catalogProvider).viewer;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const FieldLabel('Working title'),
        AppField(controller: _title, autofocus: true),
        const SizedBox(height: 6),
        Text(
          'Only ${me.name} sees this. You choose a public title when you share.',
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
