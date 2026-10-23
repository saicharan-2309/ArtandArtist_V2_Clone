import '../../data/personal.dart';
import '../../data/sync.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/router/routes.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/app_photo.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/group_list.dart';
import '../../core/widgets/media_viewer.dart';
import '../../core/widgets/nav_bar.dart';
import '../../core/widgets/pressable.dart';
import '../../core/widgets/save_button.dart';
import '../../core/widgets/video_screen.dart';
import '../../data/catalog.dart';
import '../../data/models.dart';
import '../../data/saved.dart';
import '../shared/report_sheet.dart';

/// Posts the viewer has liked.
class _Liked extends Notifier<Set<String>> {
  @override
  Set<String> build() => ref.watch(personalProvider)?.liked ?? const {};
  void toggle(String id) {
    final on = !state.contains(id);
    state = on ? {...state, id} : ({...state}..remove(id));
    ref.read(dbSyncProvider).like(id, on);
  }
}

final likedProvider = NotifierProvider<_Liked, Set<String>>(_Liked.new);

/// A vertical feed opened at one post (`posts`). The rest of the feed
/// follows so people can keep reading.
class PostsScreen extends ConsumerStatefulWidget {
  const PostsScreen(this.id, {super.key});

  final String id;

  @override
  ConsumerState<PostsScreen> createState() => _PostsScreenState();
}

class _PostsScreenState extends ConsumerState<PostsScreen> {
  @override
  Widget build(BuildContext context) {
    final all = ref.watch(catalogProvider).posts;
    final start = all.indexWhere((p) => p.id == widget.id);
    final posts = start < 0
        ? all
        : [...all.sublist(start), ...all.sublist(0, start)];

    return PageScaffold(
      title: 'Posts',
      divider: true,
      body: ListView.builder(
        padding: EdgeInsets.only(
          bottom: 24 + MediaQuery.paddingOf(context).bottom,
        ),
        itemCount: posts.length + 1,
        itemBuilder: (_, i) => i == posts.length
            ? Padding(
                padding: EdgeInsets.symmetric(vertical: 28),
                child: Center(
                  child: Text(
                    "You've seen the latest posts",
                    style: AppText.meta,
                  ),
                ),
              )
            : PostItem(posts[i]),
      ),
    );
  }
}

class PostItem extends ConsumerWidget {
  const PostItem(this.p, {super.key});

  final Post p;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(catalogProvider);
    final author = c.person(p.authorId);
    final liked = ref.watch(likedProvider).contains(p.id);
    final saved = ref.watch(savedProvider).contains(p.id);
    final likes = p.likes + (liked ? 1 : 0);

    final actions = Row(
      children: [
        _Pill(
          icon: liked ? Icons.favorite : LucideIcons.heart,
          iconColor: liked ? AppColors.danger : AppColors.text,
          label: '$likes',
          semantic: liked ? 'Unlike, $likes likes' : 'Like, $likes likes',
          onTap: () => ref.read(likedProvider.notifier).toggle(p.id),
        ),
        const Spacer(),
        _Pill(
          icon: LucideIcons.send,
          semantic: 'Share',
          onTap: () => showShareSheet(
            context,
            ref,
            label: '${author.name}: ${p.text}',
            path: Paths.post(p.id),
          ),
        ),
        const SizedBox(width: 8),
        _Pill(
          icon: saved ? Icons.bookmark : LucideIcons.bookmark,
          semantic: saved ? 'Saved' : 'Save',
          onTap: () {
            toggleSaved(context, ref, p.id);
          },
        ),
      ],
    );

    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 8, 10),
            child: Row(
              children: [
                Pressable(
                  scale: 0.97,
                  onTap: () => context.openParty(ref, author.id),
                  child: Row(
                    children: [
                      Avatar(author.photo, size: 32, initials: author.initials),
                      const SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            author.name,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            '${author.role} · ${p.time}',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.text2,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Post options',
                  icon: const Icon(LucideIcons.ellipsis, size: 20),
                  onPressed: () => showAppSheet<void>(
                    context,
                    title: '',
                    builder: (sheet) => Group(
                      children: [
                        GroupRow(
                          icon: LucideIcons.flag,
                          label: 'Report post',
                          onTap: () {
                            Navigator.pop(sheet);
                            showReportSheet(
                              context,
                              subject: 'this post',
                              partyId: p.authorId,
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (!p.isText) ...[
            _Media(p),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: actions,
            ),
          ],
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Text(
              p.text,
              style: const TextStyle(fontSize: 15, height: 1.6),
            ),
          ),
          if (p.project != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Project',
                    style: TextStyle(fontSize: 12, color: AppColors.text2),
                  ),
                  _ProjectLink(p.project!),
                ],
              ),
            ),
          if (p.isText)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: actions,
            ),
        ],
      ),
    );
  }
}

class _ProjectLink extends ConsumerWidget {
  const _ProjectLink(this.title);

  final String title;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final match = ref
        .watch(catalogProvider)
        .projects
        .where((p) => p.title == title)
        .firstOrNull;
    final text = Text(
      title,
      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
    );
    if (match == null) return text;
    return GestureDetector(
      onTap: () => context.push(Paths.project(match.id)),
      child: text,
    );
  }
}

class _Media extends StatefulWidget {
  const _Media(this.p);

  final Post p;

  @override
  State<_Media> createState() => _MediaState();
}

class _MediaState extends State<_Media> {
  int _i = 0;

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    final w = MediaQuery.sizeOf(context).width;
    final h = (w / p.aspect).clamp(220.0, w * 1.25);
    return SizedBox(
      height: h,
      child: Stack(
        children: [
          PageView.builder(
            itemCount: p.media.length,
            onPageChanged: (i) => setState(() => _i = i),
            itemBuilder: (_, i) => GestureDetector(
              onTap: () => p.isVideo
                  ? openVideo(context, title: p.text, poster: p.media.first)
                  : openMediaViewer(context, items: p.media, index: i),
              child: AppPhoto(p.media[i]),
            ),
          ),
          if (p.isVideo)
            Center(
              child: Container(
                width: 56,
                height: 56,
                padding: const EdgeInsets.only(left: 3),
                decoration: const BoxDecoration(
                  color: Color(0xF2F3F3F5),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.play_arrow_rounded,
                  size: 30,
                  color: AppColors.ink,
                ),
              ),
            ),
          if (p.isVideo)
            Positioned(right: 12, bottom: 12, child: _Badge(p.videoDuration!)),
          if (p.isSet)
            Positioned(
              right: 12,
              top: 12,
              child: _Badge('${_i + 1} / ${p.media.length}'),
            ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0x99000000),
        borderRadius: BorderRadius.circular(AppRadii.pill),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: Colors.white,
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.icon,
    required this.semantic,
    required this.onTap,
    this.label,
    this.iconColor,
  });

  final IconData icon;
  final String? label;
  final String semantic;
  final VoidCallback onTap;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      semanticLabel: semantic,
      scale: 0.92,
      onTap: onTap,
      child: Container(
        height: 40,
        constraints: const BoxConstraints(minWidth: 40),
        padding: EdgeInsets.symmetric(horizontal: label == null ? 0 : 14),
        decoration: BoxDecoration(
          color: AppColors.bg,
          borderRadius: BorderRadius.circular(AppRadii.pill),
          border: Border.all(color: AppColors.fillStrong),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 18, color: iconColor ?? AppColors.text),
            if (label != null) ...[
              const SizedBox(width: 8),
              Text(
                label!,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
