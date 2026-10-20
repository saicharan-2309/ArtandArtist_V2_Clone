import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/app_photo.dart';
import '../../core/widgets/nav_bar.dart';
import '../../data/catalog.dart';
import '../../data/models.dart';
import '../../data/user_content.dart';
import '../profile/profile_data.dart';
import 'compose_frame.dart';

/// A text post with an optional still (`composePost`).
class ComposePostScreen extends ConsumerStatefulWidget {
  const ComposePostScreen({super.key});

  @override
  ConsumerState<ComposePostScreen> createState() => _ComposePostState();
}

class _ComposePostState extends ConsumerState<ComposePostScreen> {
  final _text = TextEditingController();
  Media? _still;
  String? _project;

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final m = await pickSampleStill(context);
    if (m != null) setState(() => _still = m);
  }

  void _publish() {
    final user = ref.read(userContentProvider.notifier);
    final id = user.nextId('post');
    user.addPost(
      Post(
        id: id,
        authorId: ref.read(catalogProvider).viewer.id,
        time: 'now',
        text: _text.text.trim(),
        project: _project,
        media: [?_still],
      ),
    );
    context.pop();
    showToast(context, 'Posted');
  }

  @override
  Widget build(BuildContext context) {
    final c = ref.watch(catalogProvider);
    final me = ref.watch(profilePersonProvider(c.viewer.id));
    final myProjects = [
      for (final p in c.projects)
        if (p.ownerId == me.id || p.credits.any((cr) => cr.personId == me.id))
          p.title,
    ];

    return ComposeFrame(
      title: 'New post',
      textActions: true,
      canPublish: _text.text.trim().isNotEmpty,
      onPublish: _publish,
      bottom: Container(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.line)),
        ),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: Row(
          children: [
            IconButton(
              tooltip: 'Add a photo',
              icon: const Icon(LucideIcons.imagePlus, size: 24),
              onPressed: _pick,
            ),
            const SizedBox(width: 8),
            TextButton.icon(
              onPressed: _pick,
              icon: Icon(LucideIcons.images, size: 20, color: AppColors.text),
              label: Text(
                'Samples',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.text,
                ),
              ),
            ),
            const Spacer(),
            Flexible(
              child: TextButton.icon(
                onPressed: () async {
                  final picked = await pickOne(
                    context,
                    title: 'Tag a project',
                    options: ['None', ...myProjects],
                    current: _project ?? 'None',
                  );
                  if (picked != null) {
                    setState(() => _project = picked == 'None' ? null : picked);
                  }
                },
                icon: Icon(
                  LucideIcons.clapperboard,
                  size: 18,
                  color: AppColors.text,
                ),
                label: Text(
                  _project ?? 'Project',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.text,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpace.gutter,
          8,
          AppSpace.gutter,
          24,
        ),
        children: [
          Row(
            children: [
              Avatar(me.photo, size: 40, initials: me.initials),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    me.name,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    'Posting as you',
                    style: TextStyle(fontSize: 15, color: AppColors.text2),
                  ),
                ],
              ),
            ],
          ),
          TextField(
            controller: _text,
            autofocus: true,
            maxLines: null,
            minLines: 4,
            maxLength: 1000,
            textCapitalization: TextCapitalization.sentences,
            style: const TextStyle(fontSize: 17, height: 1.5),
            decoration: InputDecoration(
              border: InputBorder.none,
              hintText: 'What are you working on?',
              hintStyle: TextStyle(color: AppColors.text3),
              counterText: '',
            ),
          ),
          if (_still != null)
            Stack(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadii.l),
                  child: AspectRatio(
                    aspectRatio: 4 / 5,
                    child: AppPhoto(_still),
                  ),
                ),
                Positioned(
                  top: 10,
                  right: 10,
                  child: IconButton.filled(
                    tooltip: 'Remove photo',
                    style: IconButton.styleFrom(
                      backgroundColor: const Color(0x99000000),
                    ),
                    icon: const Icon(
                      LucideIcons.x,
                      size: 18,
                      color: Colors.white,
                    ),
                    onPressed: () => setState(() => _still = null),
                  ),
                ),
              ],
            ),
          if (_project != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text('Project · $_project', style: AppText.meta),
            ),
        ],
      ),
    );
  }
}
