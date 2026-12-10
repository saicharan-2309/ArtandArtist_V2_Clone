import 'dart:io' show File;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:url_launcher/url_launcher.dart';

import '../config/env.dart';
import 'media_viewer.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:video_player/video_player.dart';

import 'app_photo.dart';
import 'key_tap.dart';

/// Public sample clip played for reels and video posts in sample mode
/// (Flutter's own documentation asset).
const sampleVideoUrl =
    'https://flutter.github.io/assets-for-api-docs/assets/videos/butterfly.mp4';

/// Full-screen player with play/pause, scrubbing and close (`postVideo`).
///
/// Signed in, a reel's YouTube or Vimeo [link] opens in that app; video
/// isn't hosted yet, so anything else shows its still.
Future<void> openVideo(
  BuildContext context, {
  required String title,
  Media? poster,
  String? link,
  String url = sampleVideoUrl,
}) async {
  if (Env.clerkConfigured) {
    if (link != null && link.isNotEmpty) {
      await launchUrl(Uri.parse(link), mode: LaunchMode.externalApplication);
    } else if (poster != null && context.mounted) {
      await openMediaViewer(context, items: [poster], index: 0);
    }
    return;
  }
  await _play(context, title: title, poster: poster, url: url);
}

/// Plays a video from [url], or from [file] on this phone (a chat video
/// someone just sent), over [cover] while it loads.
Future<void> playVideo(
  BuildContext context, {
  required String title,
  String? url,
  String? file,
  Widget? cover,
}) => _play(context, title: title, url: url, file: file, cover: cover);

Future<void> _play(
  BuildContext context, {
  required String title,
  Media? poster,
  String? url,
  String? file,
  Widget? cover,
}) => Navigator.of(context, rootNavigator: true).push(
  PageRouteBuilder<void>(
    opaque: false,
    barrierColor: Colors.black,
    pageBuilder: (_, _, _) => _VideoScreen(
      title: title,
      poster: poster,
      url: url,
      file: file,
      cover: cover,
    ),
    transitionsBuilder: (_, a, _, child) =>
        FadeTransition(opacity: a, child: child),
  ),
);

class _VideoScreen extends StatefulWidget {
  const _VideoScreen({
    required this.title,
    this.url,
    this.file,
    this.poster,
    this.cover,
  });

  final String title;
  final String? url;
  final String? file;
  final Media? poster;
  final Widget? cover;

  @override
  State<_VideoScreen> createState() => _VideoScreenState();
}

class _VideoScreenState extends State<_VideoScreen> {
  late final VideoPlayerController _c = widget.file != null && !kIsWeb
      ? VideoPlayerController.file(File(widget.file!))
      : VideoPlayerController.networkUrl(Uri.parse(widget.url ?? ''));
  bool _failed = false;
  bool _chrome = true;

  @override
  void initState() {
    super.initState();
    _c.addListener(() {
      if (mounted) setState(() {});
    });
    _c
        .initialize()
        .then((_) {
          if (mounted) _c.play();
        })
        .catchError((_) {
          if (mounted) setState(() => _failed = true);
        });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  String _fmt(Duration d) =>
      '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final v = _c.value;
    final ready = v.isInitialized;
    return Scaffold(
      backgroundColor: Colors.black,
      body: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: TapDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _chrome = !_chrome),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Center(
                child: ready
                    ? AspectRatio(
                        aspectRatio: v.aspectRatio,
                        child: VideoPlayer(_c),
                      )
                    : widget.cover != null
                    ? Opacity(opacity: 0.5, child: widget.cover)
                    : widget.poster == null
                    ? const SizedBox()
                    : Opacity(
                        opacity: 0.5,
                        child: AppPhoto(widget.poster, fit: BoxFit.contain),
                      ),
              ),
              if (!ready && !_failed)
                const Center(
                  child: CircularProgressIndicator(color: Colors.white),
                ),
              if (_failed)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: Text(
                      'Video unavailable. Check your connection and try again.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 16, color: Colors.white),
                    ),
                  ),
                ),
              AnimatedOpacity(
                duration: const Duration(milliseconds: 200),
                opacity: _chrome ? 1 : 0,
                child: SafeArea(
                  child: Column(
                    children: [
                      Row(
                        children: [
                          IconButton(
                            tooltip: 'Close',
                            icon: const Icon(
                              LucideIcons.x,
                              color: Colors.white,
                            ),
                            onPressed: () => Navigator.pop(context),
                          ),
                          Expanded(
                            child: Text(
                              widget.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(width: 48),
                        ],
                      ),
                      const Spacer(),
                      if (ready)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(8, 0, 16, 16),
                          child: Row(
                            children: [
                              IconButton(
                                tooltip: 'Back 10 seconds',
                                icon: const Icon(
                                  Icons.replay_10_rounded,
                                  color: Colors.white,
                                  size: 26,
                                ),
                                onPressed: () => _c.seekTo(
                                  v.position - const Duration(seconds: 10),
                                ),
                              ),
                              IconButton(
                                tooltip: v.isPlaying ? 'Pause' : 'Play',
                                icon: Icon(
                                  v.isPlaying
                                      ? Icons.pause_rounded
                                      : Icons.play_arrow_rounded,
                                  color: Colors.white,
                                  size: 30,
                                ),
                                onPressed: () =>
                                    v.isPlaying ? _c.pause() : _c.play(),
                              ),
                              IconButton(
                                tooltip: 'Forward 10 seconds',
                                icon: const Icon(
                                  Icons.forward_10_rounded,
                                  color: Colors.white,
                                  size: 26,
                                ),
                                onPressed: () => _c.seekTo(
                                  v.position + const Duration(seconds: 10),
                                ),
                              ),
                              Expanded(
                                child: VideoProgressIndicator(
                                  _c,
                                  allowScrubbing: true,
                                  colors: const VideoProgressColors(
                                    playedColor: Colors.white,
                                    bufferedColor: Color(0x66FFFFFF),
                                    backgroundColor: Color(0x33FFFFFF),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Text(
                                '${_fmt(v.position)} / ${_fmt(v.duration)}',
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
