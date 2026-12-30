import 'dart:ui' show ImageFilter;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/key_tap.dart';
import '../../core/widgets/video_screen.dart';
import '../../data/chat_media.dart';
import 'chat_audio_tile.dart';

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

/// What a photo, video or document being sent says about how far it's
/// got: "Waiting…", "Preparing 40%", "1.2 of 3.4 MB".
String sendState(ChatMedia media) {
  final done = media.progress ?? 0;
  final size = media.local?.size ?? media.size;
  return switch (media.stage) {
    SendStage.waiting => 'Waiting…',
    SendStage.preparing when media.isVideo =>
      done > 0 ? 'Preparing ${(done * 100).round()}%' : 'Preparing…',
    // Photos go in one piece: no progress to show.
    SendStage.uploading when done <= 0 => 'Sending…',
    SendStage.uploading when size != null && size > 0 =>
      '${fileSize((size * done).round())} of ${fileSize(size)}',
    SendStage.uploading => '${(done * 100).round()}%',
    _ => 'Sending…',
  };
}

/// A ring showing how far sending has got, with a cross in it that stops
/// it (as in WhatsApp). Spins when how far isn't known yet.
class SendRing extends StatelessWidget {
  const SendRing({
    required this.media,
    required this.onCancel,
    this.size = 56,
    this.dark = true,
    super.key,
  });

  final ChatMedia media;
  final VoidCallback? onCancel;
  final double size;

  /// Over a photo (white on dark), or on a plain tile.
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final done = media.progress;
    final known = media.stage != SendStage.waiting && done != null && done > 0;
    final fg = dark ? Colors.white : AppColors.text;
    final ring = Stack(
      alignment: Alignment.center,
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: dark ? const Color(0x80000000) : AppColors.fill,
            shape: BoxShape.circle,
          ),
        ),
        SizedBox.square(
          dimension: size - 6,
          child: CircularProgressIndicator(
            value: known ? done.clamp(0.02, 1) : null,
            strokeWidth: 3,
            color: fg,
            backgroundColor: dark ? Colors.white24 : AppColors.line,
          ),
        ),
        if (onCancel != null) Icon(LucideIcons.x, size: size * 0.4, color: fg),
      ],
    );
    if (onCancel == null) return ring;
    return Semantics(
      button: true,
      label: 'Stop sending',
      excludeSemantics: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: TapDetector(
          onTap: onCancel,
          radius: size / 2,
          behavior: HitTestBehavior.opaque,
          child: ring,
        ),
      ),
    );
  }
}

/// A small round cross in a corner: deletes one that wasn't sent.
class _DeleteUnsent extends StatelessWidget {
  const _DeleteUnsent({required this.onTap, this.dark = true});

  final VoidCallback onTap;
  final bool dark;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Delete, don’t send',
    excludeSemantics: true,
    child: MouseRegion(
      cursor: SystemMouseCursors.click,
      child: TapDetector(
        onTap: onTap,
        radius: 18,
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: dark ? const Color(0x99000000) : AppColors.fill,
              shape: BoxShape.circle,
            ),
            child: Icon(
              LucideIcons.x,
              size: 16,
              color: dark ? Colors.white : AppColors.text,
            ),
          ),
        ),
      ),
    ),
  );
}

/// A photo or video in a chat bubble: sized to its shape, with its state
/// over it: how far sending has got (tap the cross to stop), or not sent
/// (Retry, or the corner cross to delete), or a video's length.
class ChatMediaTile extends StatelessWidget {
  const ChatMediaTile(
    this.media, {
    required this.onTap,
    this.onCancel,
    this.onRetry,
    this.onDelete,
    this.maxWidth = 260,
    super.key,
  });

  final ChatMedia media;

  /// Opens it (once sent, or the sender's own copy).
  final VoidCallback? onTap;

  /// While it's being sent: stops it. Once it failed: tries again, or
  /// takes it out of the chat.
  final VoidCallback? onCancel;
  final VoidCallback? onRetry;
  final VoidCallback? onDelete;
  final double maxWidth;

  static String length(int seconds) =>
      '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

  static const _white = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w600,
    color: Colors.white,
    shadows: [Shadow(color: Color(0x99000000), blurRadius: 4)],
  );

  @override
  Widget build(BuildContext context) {
    if (media.isAudio) {
      return ChatAudioTile(
        media,
        onCancel: onCancel,
        onRetry: onRetry,
        maxWidth: maxWidth,
      );
    }
    if (media.isFile) {
      return ChatFileTile(
        media,
        onTap: onTap,
        onCancel: onCancel,
        onRetry: onRetry,
        onDelete: onDelete,
        maxWidth: maxWidth,
      );
    }
    final noun = media.isVideo ? 'Video' : 'Photo';
    final label = media.failed
        ? '$noun not sent. Tap to retry.'
        : media.sending
        ? 'Sending ${noun.toLowerCase()}, ${sendState(media)}'
        : media.isVideo
        ? 'Video${media.seconds != null ? ', ${length(media.seconds!)}' : ''}. Tap to play.'
        : 'Photo. Tap to open.';
    final tap = media.failed ? onRetry : (media.sending ? null : onTap);
    return Semantics(
      button: tap != null,
      label: label,
      child: MouseRegion(
        cursor: tap == null ? MouseCursor.defer : SystemMouseCursors.click,
        child: TapDetector(
          onTap: tap,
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
                            SendRing(media: media, onCancel: onCancel),
                            const SizedBox(height: 10),
                            Text(sendState(media), style: _white),
                          ],
                        ),
                      )
                    else if (media.failed) ...[
                      Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.fromLTRB(14, 9, 18, 9),
                              decoration: BoxDecoration(
                                color: const Color(0x99000000),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: Colors.white54),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    LucideIcons.rotateCw,
                                    size: 18,
                                    color: Colors.white,
                                  ),
                                  SizedBox(width: 8),
                                  Text(
                                    'Retry',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text('$noun not sent', style: _white),
                          ],
                        ),
                      ),
                      if (onDelete != null)
                        Positioned(
                          top: 0,
                          right: 0,
                          child: _DeleteUnsent(onTap: onDelete!),
                        ),
                    ] else if (media.isVideo) ...[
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
                    ],
                    if (media.isVideo && media.seconds != null)
                      Positioned(
                        left: 10,
                        bottom: 8,
                        child: Text(length(media.seconds!), style: _white),
                      ),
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

/// A document in a chat bubble: its kind, name and size, and its state
/// (how far sending has got, with a cross to stop it; or not sent).
class ChatFileTile extends StatelessWidget {
  const ChatFileTile(
    this.media, {
    required this.onTap,
    this.onCancel,
    this.onRetry,
    this.onDelete,
    this.maxWidth = 260,
    super.key,
  });

  final ChatMedia media;
  final VoidCallback? onTap;
  final VoidCallback? onCancel;
  final VoidCallback? onRetry;
  final VoidCallback? onDelete;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final name = media.name ?? 'Document';
    final dot = name.lastIndexOf('.');
    final ext = dot < 0 ? '' : name.substring(dot + 1).toUpperCase();
    final state = media.failed
        ? 'Not sent. Tap to retry.'
        : media.sending
        ? sendState(media)
        : [
            if (ext.isNotEmpty) ext,
            fileSize(media.size),
          ].where((s) => s.isNotEmpty).join(' · ');
    final tap = media.failed ? onRetry : (media.sending ? null : onTap);
    return Semantics(
      button: tap != null,
      label: media.failed
          ? 'Document $name not sent. Tap to retry.'
          : media.sending
          ? 'Sending document $name, $state'
          : 'Document $name. Tap to open.',
      child: MouseRegion(
        cursor: tap == null ? MouseCursor.defer : SystemMouseCursors.click,
        child: TapDetector(
          onTap: tap,
          child: Container(
            constraints: BoxConstraints(maxWidth: maxWidth, minHeight: 64),
            padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppRadii.l),
              border: Border.all(
                color: media.failed ? AppColors.danger : AppColors.line,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (media.sending)
                  SendRing(
                    media: media,
                    onCancel: onCancel,
                    size: 44,
                    dark: false,
                  )
                else
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppColors.fill,
                      borderRadius: BorderRadius.circular(AppRadii.m),
                    ),
                    child: Icon(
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
                if (media.failed && onDelete != null)
                  _DeleteUnsent(onTap: onDelete!, dark: false)
                else
                  const SizedBox(width: 8),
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
  if (media.isAudio) return;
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
