import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:record/record.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/key_tap.dart';
import 'chat_audio_tile.dart';

/// The longest voice clip, in seconds.
const maxClipSeconds = 300;

/// Takes the place of the message bar while a voice clip is recorded: it
/// records, then shows the clip to play back before it's sent or thrown
/// away. Nothing is sent without the person tapping send.
class VoiceComposer extends StatefulWidget {
  const VoiceComposer({
    required this.onSend,
    required this.onCancel,
    super.key,
  });

  /// The clip: its file, where it is on the phone (null on the web), and
  /// its length in seconds.
  final void Function(XFile file, String? path, int seconds) onSend;

  /// Closed without sending (or the microphone couldn't be used).
  final void Function(String? reason) onCancel;

  @override
  State<VoiceComposer> createState() => _VoiceComposerState();
}

enum _Phase { starting, recording, recorded }

class _VoiceComposerState extends State<VoiceComposer> {
  final _recorder = AudioRecorder();
  final _player = AudioPlayer();
  final _subs = <StreamSubscription<void>>[];
  _Phase _phase = _Phase.starting;
  Timer? _tick;
  int _seconds = 0;
  String? _path;
  bool _playing = false;
  Duration _at = Duration.zero;

  @override
  void initState() {
    super.initState();
    _subs
      ..add(
        _player.onPlayerStateChanged.listen((s) {
          if (mounted) setState(() => _playing = s == PlayerState.playing);
        }),
      )
      ..add(
        _player.onPositionChanged.listen((d) {
          if (mounted) setState(() => _at = d);
        }),
      )
      ..add(
        _player.onPlayerComplete.listen((_) {
          if (mounted) setState(() => _at = Duration.zero);
        }),
      );
    _start();
  }

  @override
  void dispose() {
    _tick?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    _player.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    try {
      if (!await _recorder.hasPermission()) {
        widget.onCancel(
          'Allow microphone access in Settings to record voice messages.',
        );
        return;
      }
      final stamp = DateTime.now().millisecondsSinceEpoch;
      if (kIsWeb) {
        await _recorder.start(
          const RecordConfig(encoder: AudioEncoder.opus),
          path: 'voice_$stamp',
        );
      } else {
        await _recorder.start(
          const RecordConfig(
            encoder: AudioEncoder.aacLc,
            bitRate: 64000,
            sampleRate: 44100,
            numChannels: 1,
          ),
          path: '${Directory.systemTemp.path}/voice_$stamp.m4a',
        );
      }
    } catch (_) {
      widget.onCancel("Couldn't start recording.");
      return;
    }
    if (!mounted) return;
    setState(() => _phase = _Phase.recording);
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _seconds++);
      if (_seconds >= maxClipSeconds) _stop();
    });
  }

  Future<void> _stop() async {
    if (_phase != _Phase.recording) return;
    _tick?.cancel();
    String? path;
    try {
      path = await _recorder.stop();
    } catch (_) {
      path = null;
    }
    if (!mounted) return;
    if (path == null || _seconds < 1) {
      widget.onCancel(
        _seconds < 1 ? 'Hold on a little longer to record.' : null,
      );
      return;
    }
    setState(() {
      _path = path;
      _phase = _Phase.recorded;
    });
  }

  Future<void> _discard() async {
    _tick?.cancel();
    try {
      await _recorder.cancel();
    } catch (_) {}
    final p = _path;
    if (p != null && !kIsWeb) {
      try {
        File(p).deleteSync();
      } catch (_) {}
    }
    widget.onCancel(null);
  }

  Future<void> _togglePlay() async {
    final p = _path;
    if (p == null) return;
    if (_playing) {
      await _player.pause();
    } else if (_at > Duration.zero) {
      await _player.resume();
    } else {
      await _player.play(kIsWeb ? UrlSource(p) : DeviceFileSource(p));
    }
  }

  void _send() {
    final p = _path;
    if (p == null) return;
    _player.stop();
    widget.onSend(XFile(p), kIsWeb ? null : p, _seconds);
  }

  @override
  Widget build(BuildContext context) {
    final recorded = _phase == _Phase.recorded;
    final done = _seconds <= 0
        ? 0.0
        : (_at.inMilliseconds / (_seconds * 1000)).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 8, 12, 12),
      child: Row(
        children: [
          IconBtn(
            LucideIcons.trash2,
            label: recorded ? 'Delete voice message' : 'Cancel recording',
            onTap: _discard,
          ),
          Expanded(
            child: Container(
              constraints: const BoxConstraints(minHeight: 44),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: AppColors.bg,
                borderRadius: BorderRadius.circular(AppRadii.xl),
                border: Border.all(color: AppColors.fillStrong),
              ),
              child: Row(
                children: [
                  if (recorded)
                    Semantics(
                      button: true,
                      label: _playing ? 'Pause' : 'Play recording',
                      child: TapDetector(
                        onTap: _togglePlay,
                        child: Padding(
                          padding: const EdgeInsets.only(right: 10),
                          child: Icon(
                            _playing ? LucideIcons.pause : LucideIcons.play,
                            size: 20,
                            color: AppColors.text,
                          ),
                        ),
                      ),
                    )
                  else
                    Container(
                      width: 10,
                      height: 10,
                      margin: const EdgeInsets.only(right: 10),
                      decoration: BoxDecoration(
                        color: AppColors.danger,
                        shape: BoxShape.circle,
                      ),
                    ),
                  Expanded(
                    child: recorded
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(AppRadii.pill),
                            child: LinearProgressIndicator(
                              value: done,
                              minHeight: 4,
                              backgroundColor: AppColors.fill,
                              color: AppColors.action,
                            ),
                          )
                        : Text(
                            _phase == _Phase.starting
                                ? 'Starting…'
                                : 'Recording',
                            style: TextStyle(
                              fontSize: 15,
                              color: AppColors.text2,
                            ),
                          ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    clipLength(_seconds),
                    style: TextStyle(fontSize: 15, color: AppColors.text),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          Semantics(
            button: true,
            label: recorded ? 'Send voice message' : 'Stop recording',
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: TapDetector(
                onTap: recorded ? _send : _stop,
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: recorded ? AppColors.action : AppColors.danger,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    recorded ? LucideIcons.arrowUp : LucideIcons.square,
                    size: recorded ? 20 : 14,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
