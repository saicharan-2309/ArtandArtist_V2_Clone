import '../../core/config/env.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_photo.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/form_bits.dart';
import '../../core/widgets/group_list.dart';
import '../../core/widgets/media_pick.dart';
import '../../core/widgets/nav_bar.dart';
import '../../core/widgets/party.dart';
import '../../data/catalog.dart';
import '../../data/house.dart';
import '../../data/models.dart';
import '../../data/profiles.dart';
import '../../data/user_content.dart';
import '../profile/profile_data.dart';
import 'compose_frame.dart';
import '../../shell/desktop.dart' show MouseDrag;
import '../../core/widgets/key_tap.dart';

/// Up to ten photos or videos in a post (`Bh`).
const _maxMedia = 10;

/// A photo, or a video kept on this device with a still standing in for it.
class _Item {
  const _Item(this.media, {this.video});

  final Media media;
  final String? video;

  bool get isVideo => video != null;
}

/// A post with photos or video (`composePost`).
class ComposePostScreen extends ConsumerStatefulWidget {
  const ComposePostScreen({super.key});

  @override
  ConsumerState<ComposePostScreen> createState() => _ComposePostState();
}

class _ComposePostState extends ConsumerState<ComposePostScreen> {
  final _text = TextEditingController();
  final List<_Item> _items = [];
  bool _toPortfolio = false;
  String? _error;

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

  bool get _dirty => _text.text.trim().isNotEmpty || _items.isNotEmpty;
  bool get _full => _items.length >= _maxMedia;

  void _add(List<_Item> picked) {
    final room = _maxMedia - _items.length;
    setState(() {
      _items.addAll(picked.take(room));
      _error = picked.length > room
          ? "That's the limit: $_maxMedia at a time. ${picked.length - room} not added."
          : null;
    });
  }

  Future<void> _pickMedia() async {
    final source = await showAppSheet<String>(
      context,
      title: 'Add photos or video',
      builder: (sheet) => Group(
        children: [
          GroupRow(
            icon: LucideIcons.images,
            label: 'Photos',
            onTap: () => Navigator.pop(sheet, 'photos'),
          ),
          // Video isn't hosted yet; sample mode keeps the prototype's.
          if (!Env.clerkConfigured)
            GroupRow(
              icon: LucideIcons.video,
              label: 'Video',
              onTap: () => Navigator.pop(sheet, 'video'),
            ),
          GroupRow(
            icon: LucideIcons.camera,
            label: 'Take a photo',
            onTap: () => Navigator.pop(sheet, 'camera'),
          ),
        ],
      ),
    );
    if (!mounted || source == null) return;
    switch (source) {
      case 'photos':
        final photos = await pickPhotos(context);
        _add([for (final m in photos) _Item(m)]);
      case 'video':
        final path = await pickVideoFile(context);
        if (path != null) {
          _add([_Item(const Media('posts/vikram-video-poster'), video: path)]);
        }
      case 'camera':
        if (!mounted) return;
        final m = await pickPhoto(context, title: 'Take a photo');
        if (m != null) _add([_Item(m)]);
    }
  }

  Future<void> _close() async {
    if (!_dirty || await confirmDiscard(context, title: 'Discard post?')) {
      if (mounted) context.pop();
    }
  }

  void _publish() {
    final acting = ref.read(actingProvider);
    final self = acting == 'self';
    final user = ref.read(userContentProvider.notifier);
    final id = user.nextId('post');
    final video = _items.where((i) => i.isVideo).firstOrNull;
    user.addPost(
      Post(
        id: id,
        authorId: self ? ref.read(catalogProvider).viewer.id : acting,
        time: 'now',
        text: _text.text.trim(),
        media: [for (final i in _items) i.media],
        videoDuration: video == null ? null : '0:00',
      ),
    );
    final photos = [
      for (final i in _items)
        if (!i.isVideo) i.media,
    ];
    if (self && _toPortfolio && photos.isNotEmpty) {
      final viewer = ref.read(catalogProvider).viewer.id;
      ref.read(viewerPortfolioProvider.notifier).set([
        ...ref.read(portfolioProvider(viewer)),
        for (final m in photos) WorkImage(m, ''),
      ]);
    }
    context.pop();
    showToast(context, 'Posted');
  }

  @override
  Widget build(BuildContext context) {
    final c = ref.watch(catalogProvider);
    final acting = ref.watch(actingProvider);
    final house = acting != 'self';
    final authorId = house ? acting : c.viewer.id;
    final me = ref.watch(profilePersonProvider(c.viewer.id));
    final photos = _items.where((i) => !i.isVideo).length;
    final videos = _items.length - photos;

    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _close();
      },
      child: ComposeFrame(
        title: 'New post',
        textActions: true,
        canPublish: _dirty,
        onPublish: _publish,
        onClose: _close,
        bottom: Container(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: AppColors.line)),
          ),
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Add photos or video',
                icon: const Icon(LucideIcons.imagePlus, size: 24),
                onPressed: _full ? null : _pickMedia,
              ),
              const SizedBox(width: 8),
              if (!Env.clerkConfigured)
                TextButton.icon(
                  onPressed: _full
                      ? null
                      : () async {
                          final m = await pickSampleStill(context);
                          if (m != null) _add([_Item(m)]);
                        },
                  icon: Icon(
                    LucideIcons.images,
                    size: 20,
                    color: AppColors.text,
                  ),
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
              if (_items.isNotEmpty)
                AppButton(
                  'Preview',
                  size: ButtonSize.s,
                  variant: ButtonVariant.plain,
                  onTap: () => _preview(0),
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
                house
                    ? OrgMark(
                        c.org(acting).initials,
                        logo: c.org(acting).logo,
                        size: 40,
                      )
                    : Avatar(me.photo, size: 40, initials: me.initials),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c.ownerName(authorId),
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      house ? 'Posting as the house' : 'Posting as you',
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
              maxLength: 2000,
              textCapitalization: TextCapitalization.sentences,
              style: const TextStyle(fontSize: 17, height: 1.5),
              decoration: InputDecoration(
                border: InputBorder.none,
                hintText: 'What are you working on?',
                hintStyle: TextStyle(color: AppColors.text3),
                counterText: '',
              ),
            ),
            if (_items.isNotEmpty) ...[
              SizedBox(
                height: 120,
                child: MouseDrag(
                  child: ReorderableListView(
                    scrollDirection: Axis.horizontal,
                    buildDefaultDragHandles: false,
                    onReorderItem: (a, b) =>
                        setState(() => _items.insert(b, _items.removeAt(a))),
                    footer: _full
                        ? null
                        : Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: Semantics(
                              button: true,
                              label: 'Add more photos or video',
                              child: MouseRegion(
                                cursor: SystemMouseCursors.click,
                                child: TapDetector(
                                  onTap: _pickMedia,
                                  child: Container(
                                    width: 96,
                                    decoration: BoxDecoration(
                                      color: AppColors.fill,
                                      borderRadius: BorderRadius.circular(
                                        AppRadii.m,
                                      ),
                                    ),
                                    child: const Icon(
                                      LucideIcons.plus,
                                      size: 22,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                    children: [
                      for (final (i, item) in _items.indexed)
                        ReorderableDelayedDragStartListener(
                          key: ObjectKey(item),
                          index: i,
                          child: Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: TapDetector(
                                onTap: () => _preview(i),
                                child: _Tile(item),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '${_items.length} of $_maxMedia${_items.length > 1 ? ' · Tap to preview, hold and drag to reorder' : ' · Tap to preview'}',
                style: AppText.meta,
              ),
              // Only the sample mode keeps device media in the session; a
              // signed-in post uploads it.
              if (!Env.clerkConfigured &&
                  _items.any((i) => i.media.file != null || i.isVideo))
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    "Media from your device stays in this session only. It isn't uploaded.",
                    style: AppText.meta,
                  ),
                ),
            ],
            FieldError(_error),
            if (!house && photos > 0) ...[
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Also add photos to Selected work',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          'Shows ${photos == 1 ? 'this photo' : 'these $photos photos'} on your profile. It isn\'t a credit.${videos > 0 ? (videos == 1 ? ' The video stays in the post only.' : ' Videos stay in the post only.') : ''}',
                          style: AppText.meta,
                        ),
                      ],
                    ),
                  ),
                  AppToggle(
                    value: _toPortfolio,
                    onChanged: (v) => setState(() => _toPortfolio = v),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Full-screen preview with Earlier, Later and Remove (`O8`).
  void _preview(int start) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => _Preview(
        items: _items,
        start: start,
        onChanged: () => setState(() {}),
      ),
    ),
  );
}

class _Tile extends StatelessWidget {
  const _Tile(this.item);

  final _Item item;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadii.m),
      child: SizedBox(
        width: 96,
        child: Stack(
          fit: StackFit.expand,
          children: [
            AppPhoto(item.media),
            if (item.isVideo)
              const ColoredBox(
                color: Color(0x66000000),
                child: Center(
                  child: Icon(
                    Icons.play_arrow_rounded,
                    color: Colors.white,
                    size: 32,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Preview extends StatefulWidget {
  const _Preview({
    required this.items,
    required this.start,
    required this.onChanged,
  });

  final List<_Item> items;
  final int start;
  final VoidCallback onChanged;

  @override
  State<_Preview> createState() => _PreviewState();
}

class _PreviewState extends State<_Preview> {
  late int _i = widget.start;
  late final _page = PageController(initialPage: widget.start);

  void _move(int by) {
    final items = widget.items;
    items.insert(_i + by, items.removeAt(_i));
    setState(() => _i += by);
    _page.jumpToPage(_i);
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            SizedBox(
              height: 56,
              child: Row(
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Done', style: TextStyle(fontSize: 17)),
                  ),
                  const Expanded(
                    child: Text(
                      'Preview',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 72),
                ],
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _page,
                itemCount: items.length,
                onPageChanged: (i) => setState(() => _i = i),
                itemBuilder: (_, i) => Padding(
                  padding: const EdgeInsets.all(AppSpace.gutter),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadii.l),
                    child: _Tile(items[i]),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
              child: Row(
                children: [
                  TextButton.icon(
                    onPressed: _i == 0 ? null : () => _move(-1),
                    icon: const Icon(LucideIcons.chevronLeft, size: 18),
                    label: const Text('Earlier'),
                  ),
                  Expanded(
                    child: Text(
                      '${_i + 1} of ${items.length}',
                      textAlign: TextAlign.center,
                      style: AppText.meta,
                    ),
                  ),
                  TextButton(
                    onPressed: _i == items.length - 1 ? null : () => _move(1),
                    child: const Row(
                      children: [
                        Text('Later'),
                        Icon(LucideIcons.chevronRight, size: 18),
                      ],
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () {
                      items.removeAt(_i);
                      widget.onChanged();
                      if (items.isEmpty) {
                        Navigator.pop(context);
                        return;
                      }
                      setState(() => _i = _i.clamp(0, items.length - 1));
                    },
                    icon: Icon(
                      LucideIcons.trash2,
                      size: 18,
                      color: AppColors.danger,
                    ),
                    label: Text(
                      'Remove',
                      style: TextStyle(color: AppColors.danger),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
