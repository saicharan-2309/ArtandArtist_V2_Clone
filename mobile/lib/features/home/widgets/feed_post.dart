import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/router/routes.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/app_photo.dart';
import '../../../core/widgets/save_button.dart';
import '../../../data/catalog.dart';
import '../../../data/models.dart';
import '../../../data/personal.dart';
import '../../../data/saved.dart';
import '../../../shell/desktop.dart' show DeskCard;
import '../../detail/posts_screen.dart' show likedProvider;
import '../../discover/discover_data.dart';
import '../../../core/widgets/key_tap.dart';

/// A post in the website's Home feed: who posted it, what they said, the
/// picture, and like, comment and save.
class FeedPostCard extends ConsumerWidget {
  const FeedPostCard({required this.post, super.key});

  final Post post;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(catalogProvider);
    final author = c.person(post.authorId);
    final mine = author.id == c.viewer.id;
    final following = ref.watch(followingProvider).contains(author.id);
    final liked = ref.watch(likedProvider).contains(post.id);
    final saved = ref.watch(savedProvider).contains(post.id);
    // The loaded count includes the viewer's like if they had liked it.
    final counted =
        ref.watch(personalProvider)?.liked.contains(post.id) ?? false;
    final likes = post.likes - (counted ? 1 : 0) + (liked ? 1 : 0);
    void open() => context.push(Paths.post(post.id, by: post.authorId));
    final first = post.media.firstOrNull;

    return DeskCard(
      clip: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Who posted it.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 10),
            child: Row(
              children: [
                _Hover(
                  onTap: () => context.push(Paths.person(author.id)),
                  label: author.name,
                  child: Avatar(
                    author.photo,
                    size: 46,
                    initials: author.initials,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _Hover(
                        onTap: () => context.push(Paths.person(author.id)),
                        label: author.name,
                        underline: true,
                        child: Text(
                          author.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: AppColors.text,
                          ),
                        ),
                      ),
                      Text(
                        [
                          author.role,
                          if (post.project case final p? when p.isNotEmpty) p,
                        ].where((s) => s.isNotEmpty).join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, color: AppColors.text2),
                      ),
                      if (post.time.isNotEmpty)
                        Text(
                          post.time,
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.text3,
                          ),
                        ),
                    ],
                  ),
                ),
                if (!mine && !following)
                  _TextAction(
                    icon: LucideIcons.plus,
                    label: 'Follow',
                    semantic: 'Follow ${author.name}',
                    onTap: () =>
                        ref.read(followingProvider.notifier).toggle(author.id),
                  ),
              ],
            ),
          ),
          if (post.text.isNotEmpty)
            _Hover(
              onTap: open,
              label: 'Open post',
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Text(
                  post.text,
                  maxLines: first == null ? 8 : 4,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: first == null ? 17 : 15,
                    height: 1.45,
                    color: AppColors.text,
                  ),
                ),
              ),
            ),
          if (first != null)
            _Hover(
              onTap: open,
              label: post.isVideo
                  ? 'Play video'
                  : post.media.length > 1
                  ? 'Open ${post.media.length} photos'
                  : 'Open photo',
              child: LayoutBuilder(
                builder: (context, box) {
                  // As published, between a wide frame and a tall portrait,
                  // and never taller than most of the window.
                  final aspect = post.aspect.clamp(0.75, 1.91);
                  final h = (box.maxWidth / aspect).clamp(
                    0.0,
                    MediaQuery.sizeOf(context).height * 0.7,
                  );
                  return SizedBox(
                    height: h,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ColoredBox(
                          color: AppColors.photo,
                          child: AppPhoto(first),
                        ),
                        if (post.isVideo)
                          Center(
                            child: Container(
                              width: 64,
                              height: 64,
                              decoration: const BoxDecoration(
                                color: Color(0x99000000),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                LucideIcons.play,
                                size: 28,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        if (post.media.length > 1)
                          Positioned(
                            right: 12,
                            top: 12,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xB3000000),
                                borderRadius: BorderRadius.circular(
                                  AppRadii.pill,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    LucideIcons.images,
                                    size: 14,
                                    color: Colors.white,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    '${post.media.length}',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          // Counts, then what you can do.
          if (likes > 0 || post.comments > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: Row(
                children: [
                  if (likes > 0) ...[
                    Icon(Icons.favorite, size: 14, color: AppColors.danger),
                    const SizedBox(width: 4),
                    Text(
                      '$likes',
                      style: TextStyle(fontSize: 13, color: AppColors.text2),
                    ),
                  ],
                  const Spacer(),
                  if (post.comments > 0)
                    Text(
                      post.comments == 1
                          ? '1 comment'
                          : '${post.comments} comments',
                      style: TextStyle(fontSize: 13, color: AppColors.text2),
                    ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
            child: Column(
              children: [
                Divider(height: 1, color: AppColors.line),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: _Action(
                        icon: liked ? Icons.favorite : LucideIcons.heart,
                        color: liked ? AppColors.danger : null,
                        label: liked ? 'Liked' : 'Like',
                        semantic: liked
                            ? 'Unlike, $likes likes'
                            : 'Like, $likes likes',
                        onTap: () =>
                            ref.read(likedProvider.notifier).toggle(post.id),
                      ),
                    ),
                    Expanded(
                      child: _Action(
                        icon: LucideIcons.messageSquare,
                        label: 'Comment',
                        onTap: open,
                      ),
                    ),
                    Expanded(
                      child: _Action(
                        icon: saved ? Icons.bookmark : LucideIcons.bookmark,
                        label: saved ? 'Saved' : 'Save',
                        onTap: () => toggleSaved(context, ref, post.id),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Like, Comment, Save: an icon and a word, shaded while pointed at.
class _Action extends StatefulWidget {
  const _Action({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
    this.semantic,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;
  final String? semantic;

  @override
  State<_Action> createState() => _ActionState();
}

class _ActionState extends State<_Action> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: widget.semantic ?? widget.label,
      excludeSemantics: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: TapDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 100),
            height: 40,
            decoration: BoxDecoration(
              color: _hover ? AppColors.fill : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  widget.icon,
                  size: 18,
                  color: widget.color ?? AppColors.text2,
                ),
                const SizedBox(width: 6),
                Text(
                  widget.label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.text2,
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

/// "+ Follow" as a text button.
class _TextAction extends StatelessWidget {
  const _TextAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.semantic,
  });

  final IconData icon;
  final String label;
  final String? semantic;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _Hover(
      onTap: onTap,
      label: semantic ?? label,
      shade: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: AppColors.text),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.text,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Something clickable: the hand pointer, and a shade or an underline
/// while pointed at.
class _Hover extends StatefulWidget {
  const _Hover({
    required this.child,
    required this.onTap,
    required this.label,
    this.underline = false,
    this.shade = false,
  });

  final Widget child;
  final VoidCallback onTap;
  final String label;
  final bool underline;
  final bool shade;

  @override
  State<_Hover> createState() => _HoverState();
}

class _HoverState extends State<_Hover> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    Widget child = widget.child;
    if (widget.underline && _hover) {
      child = DefaultTextStyle.merge(
        style: const TextStyle(decoration: TextDecoration.underline),
        child: child,
      );
    }
    if (widget.shade) {
      child = AnimatedContainer(
        duration: const Duration(milliseconds: 100),
        decoration: BoxDecoration(
          color: _hover ? AppColors.fill : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: child,
      );
    }
    return Semantics(
      button: true,
      label: widget.label,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: TapDetector(
          onTap: widget.onTap,
          behavior: HitTestBehavior.opaque,
          child: child,
        ),
      ),
    );
  }
}
