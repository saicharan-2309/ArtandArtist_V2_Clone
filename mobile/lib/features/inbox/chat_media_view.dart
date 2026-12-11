import 'dart:ui' show ImageFilter;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/key_tap.dart';
import '../../core/widgets/video_screen.dart';
import '../../data/chat_media.dart';

/// A chat photo, or a video's still, filling its box. Shown in layers so
/// something is there at once on any network: the tiny blurred preview the
/// message carries, then the small copy, then (with [full]) the photo
/// itself. The sender sees their own copy straight from the phone.
class ChatPicture extends StatelessWidget {
  const ChatPicture(
    this.media, {
    this.full = false,
    this.fit = BoxFit.cover,
    super.key,
  });

  final ChatMedia media;

  /// The photo itself, as in the full-screen view (with its progress).
  final bool full;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final local = media.local;
    final mine = full && !media.isVideo
        ? local?.bytes ?? local?.thumb
        : local?.thumb;
    final small = media.thumb ?? (media.isVideo ? null : media.path);
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: AppColors.photo),
        if (media.preview case final p?)
          ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
            child: Image.memory(p, fit: fit, gaplessPlayback: true),
          ),
        if (mine != null)
          Image.memory(mine, fit: fit, gaplessPlayback: true)
        else ...[
          if (small != null) _Stored(small, fit: fit),
          if (full && !media.isVideo && media.path != null)
            _Stored(media.path!, fit: fit, progress: true),
        ],
      ],
    );
  }
}

/// A file from the chat bucket, by a short-lived link. Kept on the phone
/// under its path, so it's downloaded once and shows offline afterwards.
class _Stored extends StatefulWidget {
  const _Stored(this.path, {required this.fit, this.progress = false});

  final String path;
  final BoxFit fit;
  final bool progress;

  @override
  State<_Stored> createState() => _StoredState();
}

class _StoredState extends State<_Stored> {
  late Future<String?> _url = ChatFiles.url(widget.path);

  @override
  void didUpdateWidget(_Stored old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path) _url = ChatFiles.url(widget.path);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: _url,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const SizedBox();
        }
        // No link (offline): a copy kept on the phone still shows, found by
        // its key; otherwise the preview stays.
        final url = snap.data ?? 'https://offline.invalid/${widget.path}';
        return CachedNetworkImage(
          imageUrl: url,
          cacheKey: ChatFiles.key(widget.path),
          fit: widget.fit,
          width: double.infinity,
          height: double.infinity,
          fadeInDuration: const Duration(milliseconds: 200),
          placeholderFadeInDuration: Duration.zero,
          progressIndicatorBuilder: widget.progress
              ? (_, _, p) => Center(
                  child: SizedBox.square(
                    dimension: 40,
                    child: CircularProgressIndicator(
                      value: p.progress,
                      strokeWidth: 3,
                      color: Colors.white,
                      backgroundColor: Colors.white24,
                    ),
                  ),
                )
              : null,
          errorWidget: (_, _, _) => const SizedBox(),
        );
      },
    );
  }
}

/// A photo or video in a chat bubble: sized to its shape, with its state
/// (sending, failed, a video's length) over it.
class ChatMediaTile extends StatelessWidget {
  const ChatMediaTile(
    this.media, {
    required this.onTap,
    this.maxWidth = 260,
    super.key,
  });

  final ChatMedia media;
  final VoidCallback? onTap;
  final double maxWidth;

  static String length(int seconds) =>
      '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    if (media.isFile) {
      return ChatFileTile(media, onTap: onTap, maxWidth: maxWidth);
    }
    final preparing = media.sending && media.local == null;
    final label = media.failed
        ? '${media.isVideo ? 'Video' : 'Photo'} not sent. Tap to try again.'
        : media.sending
        ? 'Sending ${media.isVideo ? 'video' : 'photo'}'
        : media.isVideo
        ? 'Video${media.seconds != null ? ', ${length(media.seconds!)}' : ''}. Tap to play.'
        : 'Photo. Tap to open.';
    return Semantics(
      button: onTap != null,
      label: label,
      child: MouseRegion(
        cursor: onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
        child: TapDetector(
          onTap: onTap,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadii.l),
            child: SizedBox(
              width: maxWidth,
              child: AspectRatio(
                aspectRatio: media.aspect,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ChatPicture(media),
                    if (media.sending || media.failed)
                      const ColoredBox(color: Color(0x66000000)),
                    if (media.sending)
                      Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const SizedBox.square(
                              dimension: 32,
                              child: CircularProgressIndicator(
                                strokeWidth: 3,
                                color: Colors.white,
                              ),
                            ),
                            if (preparing && media.isVideo) ...[
                              const SizedBox(height: 10),
                              const Text(
                                'Preparing video…',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ],
                        ),
                      )
                    else if (media.failed)
                      const Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              LucideIcons.rotateCw,
                              size: 28,
                              color: Colors.white,
                            ),
                            SizedBox(height: 8),
                            Text(
                              'Tap to try again',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      )
                    else if (media.isVideo) ...[
                      Center(
                        child: Container(
                          width: 52,
                          height: 52,
                          decoration: const BoxDecoration(
                            color: Color(0x99000000),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            LucideIcons.play,
                            size: 24,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      if (media.seconds case final s?)
                        Positioned(
                          left: 10,
                          bottom: 8,
                          child: Text(
                            length(s),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                              shadows: [
                                Shadow(color: Color(0x99000000), blurRadius: 4),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A document in a chat bubble: its kind, name and size, and its state.
class ChatFileTile extends StatelessWidget {
  const ChatFileTile(
    this.media, {
    required this.onTap,
    this.maxWidth = 260,
    super.key,
  });

  final ChatMedia media;
  final VoidCallback? onTap;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final name = media.name ?? 'Document';
    final dot = name.lastIndexOf('.');
    final ext = dot < 0 ? '' : name.substring(dot + 1).toUpperCase();
    final state = media.failed
        ? 'Not sent. Tap to try again.'
        : media.sending
        ? 'Sending…'
        : [
            if (ext.isNotEmpty) ext,
            fileSize(media.size),
          ].where((s) => s.isNotEmpty).join(' · ');
    return Semantics(
      button: onTap != null,
      label: media.failed
          ? 'Document $name not sent. Tap to try again.'
          : media.sending
          ? 'Sending document $name'
          : 'Document $name. Tap to open.',
      excludeSemantics: true,
      child: MouseRegion(
        cursor: onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
        child: TapDetector(
          onTap: onTap,
          child: Container(
            constraints: BoxConstraints(maxWidth: maxWidth, minHeight: 64),
            padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppRadii.l),
              border: Border.all(color: AppColors.line),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: AppColors.fill,
                    borderRadius: BorderRadius.circular(AppRadii.m),
                  ),
                  child: media.sending
                      ? Padding(
                          padding: const EdgeInsets.all(12),
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: AppColors.text2,
                          ),
                        )
                      : Icon(
                          media.failed
                              ? LucideIcons.rotateCw
                              : LucideIcons.fileText,
                          size: 22,
                          color: AppColors.text,
                        ),
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          height: 1.3,
                          color: AppColors.text,
                        ),
                      ),
                      if (state.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          state,
                          style: TextStyle(
                            fontSize: 13,
                            color: media.failed
                                ? AppColors.danger
                                : AppColors.text2,
                          ),
                        ),
                      ],
                    ],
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

/// Opens a chat document: the phone's browser downloads or shows it, by a
/// short-lived private link that names the file.
Future<void> openChatFile(BuildContext context, ChatMedia media) async {
  final path = media.path;
  final url = path == null ? null : await ChatFiles.url(path);
  var opened = false;
  if (url != null) {
    final name = Uri.encodeQueryComponent(media.name ?? 'document');
    try {
      opened = await launchUrl(
        Uri.parse('$url&download=$name'),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      opened = false;
    }
  }
  if (!opened && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text("Couldn't open the document. Check your connection."),
      ),
    );
  }
}

/// Opens a chat photo full screen (pinch to zoom), plays a chat video, or
/// opens a document.
Future<void> openChatMedia(
  BuildContext context,
  ChatMedia media, {
  required String title,
}) async {
  if (media.isFile) return openChatFile(context, media);
  if (media.isVideo) {
    final file = media.local?.file;
    final path = media.path;
    final url = file == null && path != null ? await ChatFiles.url(path) : null;
    if (!context.mounted) return;
    if (file == null && url == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Couldn't load the video. Check your connection."),
        ),
      );
      return;
    }
    return playVideo(
      context,
      title: title,
      file: file,
      url: url,
      cover: ChatPicture(media, fit: BoxFit.contain),
    );
  }
  await Navigator.of(context, rootNavigator: true).push(
    PageRouteBuilder<void>(
      opaque: false,
      barrierColor: Colors.black,
      transitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (_, _, _) => _PhotoScreen(media, title: title),
      transitionsBuilder: (_, a, _, child) =>
          FadeTransition(opacity: a, child: child),
    ),
  );
}

class _PhotoScreen extends StatelessWidget {
  const _PhotoScreen(this.media, {required this.title});

  final ChatMedia media;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          InteractiveViewer(
            maxScale: 5,
            child: Center(
              child: AspectRatio(
                aspectRatio: media.aspect,
                child: ChatPicture(media, full: true, fit: BoxFit.contain),
              ),
            ),
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.topLeft,
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Close',
                    icon: const Icon(LucideIcons.x, color: Colors.white),
                    onPressed: () => Navigator.pop(context),
                  ),
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
