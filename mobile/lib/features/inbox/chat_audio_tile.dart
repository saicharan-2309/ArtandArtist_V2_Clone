import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/key_tap.dart';
import '../../data/chat_media.dart';
import 'chat_media_view.dart';

/// "1:05".
String clipLength(int seconds) =>
    '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

/// A voice clip in a message: play or pause, how far it's got, its length.
/// While being sent it shows how far the upload is; if it didn't send, tap
/// to try again.
class ChatAudioTile extends StatefulWidget {
  const ChatAudioTile(
    this.media, {
    this.onCancel,
    this.onRetry,
    this.maxWidth = 260,
    super.key,
  });

  final ChatMedia media;
  final VoidCallback? onCancel;
  final VoidCallback? onRetry;
  final double maxWidth;

  @override
  State<ChatAudioTile> createState() => _ChatAudioTileState();
}

class _ChatAudioTileState extends State<ChatAudioTile> {
  AudioPlayer? _player;
  final _subs = <StreamSubscription<void>>[];
  bool _playing = false;
  bool _loading = false;
  Duration _at = Duration.zero;
  Duration? _total;

  int get _seconds => widget.media.seconds ?? 0;

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _player?.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    final p = _player;
    if (p != null && _playing) {
      await p.pause();
      return;
    }
    if (p != null && _at > Duration.zero) {
      await p.resume();
      return;
    }
    setState(() => _loading = true);
    try {
      final player = _player ??= AudioPlayer();
      if (_subs.isEmpty) {
        _subs
          ..add(
            player.onPlayerStateChanged.listen((s) {
              if (mounted) setState(() => _playing = s == PlayerState.playing);
            }),
          )
          ..add(
            player.onPositionChanged.listen((d) {
              if (mounted) setState(() => _at = d);
            }),
          )
          ..add(
            player.onDurationChanged.listen((d) {
              if (mounted) setState(() => _total = d);
            }),
          )
          ..add(
            player.onPlayerComplete.listen((_) {
              if (mounted) setState(() => _at = Duration.zero);
            }),
          );
      }
      final local = widget.media.local;
      final path = widget.media.path;
      final Source? source;
      if (local?.file != null) {
        source = DeviceFileSource(local!.file!);
      } else if (local?.bytes != null) {
        source = BytesSource(local!.bytes!, mimeType: local.contentType);
      } else if (path != null) {
        final url = await ChatFiles.url(path);
        source = url == null ? null : UrlSource(url);
      } else {
        source = null;
      }
      if (source == null) {
        _failed("Couldn't load the voice message. Check your connection.");
        return;
      }
      await player.play(source);
    } catch (_) {
      _failed("Couldn't play the voice message.");
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _failed(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.media;
    final total = _total?.inSeconds ?? _seconds;
    final done = total <= 0
        ? 0.0
        : (_at.inMilliseconds / (total * 1000)).clamp(0.0, 1.0);
    final state = m.failed
        ? 'Not sent. Tap to retry.'
        : m.sending
        ? sendState(m)
        : _playing || _at > Duration.zero
        ? '${clipLength(_at.inSeconds)} / ${clipLength(total)}'
        : clipLength(total);
    final tap = m.failed ? widget.onRetry : (m.sending ? null : _toggle);
    return Semantics(
      button: tap != null,
      label: m.failed
          ? 'Voice message not sent. Tap to retry.'
          : m.sending
          ? 'Sending voice message, $state'
          : _playing
          ? 'Voice message, ${clipLength(total)}. Playing. Tap to pause.'
          : 'Voice message, ${clipLength(total)}. Tap to play.',
      child: MouseRegion(
        cursor: tap == null ? MouseCursor.defer : SystemMouseCursors.click,
        child: TapDetector(
          onTap: tap,
          child: Container(
            constraints: BoxConstraints(
              maxWidth: widget.maxWidth,
              minWidth: 200,
              minHeight: 64,
            ),
            padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppRadii.l),
              border: Border.all(
                color: m.failed ? AppColors.danger : AppColors.line,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (m.sending)
                  SendRing(
                    media: m,
                    onCancel: widget.onCancel,
                    size: 44,
                    dark: false,
                  )
                else
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppColors.action,
                      shape: BoxShape.circle,
                    ),
                    child: _loading
                        ? const Padding(
                            padding: EdgeInsets.all(12),
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Icon(
                            m.failed
                                ? LucideIcons.rotateCw
                                : _playing
                                ? LucideIcons.pause
                                : LucideIcons.play,
                            size: 20,
                            color: Colors.white,
                          ),
                  ),
                const SizedBox(width: 12),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Voice message',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: AppColors.text,
                        ),
                      ),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(AppRadii.pill),
                        child: LinearProgressIndicator(
                          value: m.sending || m.failed ? 0 : done,
                          minHeight: 4,
                          backgroundColor: AppColors.fill,
                          color: AppColors.action,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        state,
                        style: TextStyle(
                          fontSize: 13,
                          color: m.failed ? AppColors.danger : AppColors.text2,
                        ),
                      ),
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
