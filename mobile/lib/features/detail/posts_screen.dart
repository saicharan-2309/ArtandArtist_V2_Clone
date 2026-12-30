import '../../core/widgets/link_text.dart';
import '../../data/personal.dart';
import '../../data/sync.dart';
import 'package:flutter/material.dart';
import '../../shell/desktop.dart' show Desktop;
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
import '../../core/widgets/app_button.dart';
import '../../data/catalog.dart';
import '../../data/house.dart';
import '../../data/user_content.dart';
import '../../data/world.dart';
import '../../data/models.dart';
import '../../data/saved.dart';
import '../shared/report_sheet.dart';
import '../../core/widgets/key_tap.dart';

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
/// follows so people can keep reading; opened from a profile, only that
/// person's (or house's) posts follow, newest first.
class PostsScreen extends ConsumerStatefulWidget {
  const PostsScreen(this.id, {this.authorId, super.key});

  final String id;

  /// Only this author's posts.
  final String? authorId;

  @override
  ConsumerState<PostsScreen> createState() => _PostsScreenState();
}

class _PostsScreenState extends ConsumerState<PostsScreen> {
  @override
  Widget build(BuildContext context) {
    final author = widget.authorId;
    final all = [
      for (final p in ref.watch(catalogProvider).posts)
        if (author == null || p.authorId == author) p,
    ];
    // From a profile: their posts in order, scrolled to the one tapped.
    // From a feed: the tapped one first, then the rest.
    final start = all.indexWhere((p) => p.id == widget.id);
    final posts = author != null || start < 0
        ? all
        : [...all.sublist(start), ...all.sublist(0, start)];

    if (posts.isEmpty) {
      return const PageScaffold(
        title: 'Posts',
        body: Center(child: Text('This post was deleted.')),
      );
    }
    return PageScaffold(
      title: 'Posts',
      divider: true,
      body: _ScrollTo(
        index: author == null ? 0 : start.clamp(0, posts.length - 1),
        builder: (controller, keyFor) => ListView.builder(
          controller: controller,
          padding: EdgeInsets.only(
            bottom: 24 + MediaQuery.paddingOf(context).bottom,
          ),
          itemCount: posts.length + 1,
          itemBuilder: (_, i) => i == posts.length
              ? Padding(
                  padding: EdgeInsets.symmetric(vertical: 28),
                  child: Center(
                    child: Text(
                      author == null
                          ? "You've seen the latest posts"
                          : "That's all of ${ref.read(catalogProvider).ownerName(author).split(' ').first}'s posts",
                      style: AppText.meta,
                    ),
                  ),
                )
              : KeyedSubtree(key: keyFor(i), child: PostItem(posts[i])),
        ),
      ),
    );
  }
}

/// Opens a list at item [index] once it's laid out.
class _ScrollTo extends StatefulWidget {
  const _ScrollTo({required this.index, required this.builder});

  final int index;
  final Widget Function(ScrollController, GlobalKey Function(int)) builder;

  @override
  State<_ScrollTo> createState() => _ScrollToState();
}

class _ScrollToState extends State<_ScrollTo> {
  final _controller = ScrollController();
  final _keys = <int, GlobalKey>{};
  GlobalKey _keyFor(int i) => _keys[i] ??= GlobalKey();

  @override
  void initState() {
    super.initState();
    if (widget.index > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _jump());
    }
  }

  /// Items further down aren't built yet: step down until it is.
  Future<void> _jump() async {
    for (var tries = 0; tries < 40 && mounted; tries++) {
      final target = _keys[widget.index]?.currentContext;
      if (target != null && target.mounted) {
        await Scrollable.ensureVisible(target);
        return;
      }
      if (!_controller.hasClients) return;
      _controller.jumpTo(_controller.offset + 600);
      await WidgetsBinding.instance.endOfFrame;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(_controller, _keyFor);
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
    // The loaded count includes the viewer's like if they had liked it.
    final counted = ref.watch(personalProvider)?.liked.contains(p.id) ?? false;
    final likes = p.likes - (counted ? 1 : 0) + (liked ? 1 : 0);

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
                  child: ConstrainedBox(
                    // Tall enough to tap comfortably (44, Apple's minimum).
                    constraints: const BoxConstraints(minHeight: 44),
                    child: Row(
                      children: [
                        Avatar(
                          author.photo,
                          size: 32,
                          initials: author.initials,
                        ),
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
                              [
                                author.role,
                                p.time,
                              ].where((s) => s.isNotEmpty).join(' · '),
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
                        if (_canDelete(ref, p))
                          GroupRow(
                            icon: LucideIcons.trash2,
                            label: 'Delete post',
                            danger: true,
                            onTap: () {
                              Navigator.pop(sheet);
                              _confirmDelete(context, ref, p);
                            },
                          )
                        else
                          GroupRow(
                            icon: LucideIcons.flag,
                            label: 'Report post',
                            onTap: () {
                              Navigator.pop(sheet);
                              showReportSheet(
                                context,
                                subject: 'this post',
                                partyId: p.authorId,
                                itemType: 'post',
                                itemId: p.id,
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
            child: LinkedText(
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
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: TapDetector(
        onTap: () => context.push(Paths.project(match.id)),
        child: text,
      ),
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
  final _pages = PageController();

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _go(int to) => _pages.animateToPage(
    to,
    duration: const Duration(milliseconds: 260),
    curve: Curves.easeOut,
  );

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    final screen = MediaQuery.sizeOf(context);
    final w = screen.width;
    var h = (w / p.aspect).clamp(220.0, w * 1.25);
    // On a computer the column is wide: a tall photo would run far below
    // the window, so it keeps to most of the window's height.
    final desk = Desktop.of(context);
    if (desk) h = h.clamp(220.0, screen.height * 0.72);
    final many = p.media.length > 1;
    return SizedBox(
      height: h,
      child: Stack(
        children: [
          PageView.builder(
            controller: _pages,
            itemCount: p.media.length,
            onPageChanged: (i) => setState(() => _i = i),
            itemBuilder: (_, i) => MouseRegion(
              cursor: SystemMouseCursors.click,
              child: Semantics(
                button: true,
                label: p.isVideo
                    ? 'Play video'
                    : p.media.length > 1
                    ? 'Open photo ${i + 1} of ${p.media.length}'
                    : 'Open photo',
                child: TapDetector(
                  onTap: () => p.isVideo
                      ? openVideo(context, title: p.text, poster: p.media.first)
                      : openMediaViewer(context, items: p.media, index: i),
                  child: AppPhoto(p.media[i]),
                ),
              ),
            ),
          ),
          // A mouse can't swipe: arrows to the other photos.
          if (desk && many && _i > 0)
            Positioned(
              left: 10,
              top: 0,
              bottom: 0,
              child: Center(
                child: IconBtn(
                  LucideIcons.chevronLeft,
                  label: 'Previous photo',
                  background: const Color(0xCCFFFFFF),
                  color: Colors.black,
                  onTap: () => _go(_i - 1),
                ),
              ),
            ),
          if (desk && many && _i < p.media.length - 1)
            Positioned(
              right: 10,
              top: 0,
              bottom: 0,
              child: Center(
                child: IconBtn(
                  LucideIcons.chevronRight,
                  label: 'Next photo',
                  background: const Color(0xCCFFFFFF),
                  color: Colors.black,
                  onTap: () => _go(_i + 1),
                ),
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
      // A 48-point target around the 40-point pill.
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        child: Center(widthFactor: 1, heightFactor: 1, child: _pill()),
      ),
    );
  }

  Widget _pill() => Container(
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
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ],
      ],
    ),
  );
}

/// The viewer wrote it, or it's from a house they act for.
bool _canDelete(WidgetRef ref, Post p) =>
    p.authorId == ref.read(catalogProvider).viewer.id ||
    ref.read(membershipsProvider).any((m) => m.orgId == p.authorId);

Future<void> _confirmDelete(BuildContext context, WidgetRef ref, Post p) async {
  // Everything the delete needs, taken now: the post's card (and its ref)
  // may be gone by the time the person confirms.
  final mine = ref.read(userContentProvider.notifier);
  final world = ref.read(worldProvider.notifier);
  final sync = ref.read(dbSyncProvider);
  final messenger = ScaffoldMessenger.of(context);
  final sure = await showAppSheet<bool>(
    context,
    title: 'Delete this post?',
    builder: (sheet) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          "It's removed from your profile and everyone's feeds, with its likes and comments. This can't be undone.",
          style: AppText.body,
        ),
        const SizedBox(height: 18),
        AppButton(
          'Delete post',
          size: ButtonSize.l,
          variant: ButtonVariant.solidDanger,
          onTap: () => Navigator.pop(sheet, true),
        ),
        const SizedBox(height: 8),
        AppButton(
          'Cancel',
          size: ButtonSize.l,
          variant: ButtonVariant.plain,
          onTap: () => Navigator.pop(sheet, false),
        ),
      ],
    ),
  );
  if (sure != true) return;
  mine.removePost(p.id);
  world.removePost(p.id);
  sync.deletePost(p.id);
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      const SnackBar(
        content: Text('Post deleted'),
        behavior: SnackBarBehavior.floating,
      ),
    );
}
