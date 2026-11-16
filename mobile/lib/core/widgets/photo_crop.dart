import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart' show XFile;

import '../web/platform.dart';

import 'app_photo.dart';
import 'media_pick.dart';

/// A profile photo: picked, then framed in a circle the way WhatsApp does
/// it (pinch to zoom, drag to move). Gives back the square inside the
/// circle, or null if they backed out.
Future<Media?> pickProfilePhoto(BuildContext context) async {
  final m = await pickPhoto(context, title: 'Profile photo');
  final file = m?.file;
  // A bundled sample still needs no framing.
  if (file == null || !context.mounted) return m;
  return Navigator.of(context, rootNavigator: true).push<Media>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => CropPhotoScreen(file),
    ),
  );
}

/// Full screen, on black: the photo behind a circle, Cancel and Done.
class CropPhotoScreen extends StatefulWidget {
  const CropPhotoScreen(this.path, {super.key});

  final String path;

  @override
  State<CropPhotoScreen> createState() => _CropPhotoScreenState();
}

class _CropPhotoScreenState extends State<CropPhotoScreen> {
  ui.Image? _image;
  bool _saving = false;

  /// Zoom over the smallest size that fills the circle.
  double _zoom = 1;
  static const _maxZoom = 6.0;

  /// Where the photo's top-left corner is, from the circle's top-left.
  Offset? _offset;

  // From the last layout.
  double _d = 0;
  Offset _circle = Offset.zero;

  // At the start of a gesture.
  double _startZoom = 1;
  Offset _startOffset = Offset.zero;
  Offset _startFocal = Offset.zero;

  /// Pixels in the output, at most.
  static const _out = 720;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final codec = await ui.instantiateImageCodec(
      kIsWeb
          ? await XFile(widget.path).readAsBytes()
          : await File(widget.path).readAsBytes(),
    );
    final frame = await codec.getNextFrame();
    if (mounted) setState(() => _image = frame.image);
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  double _scale(ui.Image img, double zoom) =>
      math.max(_d / img.width, _d / img.height) * zoom;

  /// Keeps the circle covered by the photo.
  Offset _clamp(ui.Image img, Offset o, double s) => Offset(
    o.dx.clamp(_d - img.width * s, 0),
    o.dy.clamp(_d - img.height * s, 0),
  );

  void _onStart(ScaleStartDetails d) {
    _startZoom = _zoom;
    _startOffset = _offset ?? Offset.zero;
    _startFocal = d.localFocalPoint;
  }

  void _onUpdate(ScaleUpdateDetails d) {
    final img = _image;
    if (img == null) return;
    final zoom = (_startZoom * d.scale).clamp(1.0, _maxZoom);
    final before = _scale(img, _startZoom), after = _scale(img, zoom);
    // The point under the fingers stays under them.
    final under = (_startFocal - _circle - _startOffset) / before;
    final offset = d.localFocalPoint - _circle - under * after;
    setState(() {
      _zoom = zoom;
      _offset = _clamp(img, offset, after);
    });
  }

  Future<void> _done() async {
    final img = _image, offset = _offset;
    if (img == null || offset == null) return;
    setState(() => _saving = true);
    final s = _scale(img, _zoom);
    final side = _d / s;
    final out = math.min(_out, side.round());
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawImageRect(
      img,
      Rect.fromLTWH(-offset.dx / s, -offset.dy / s, side, side),
      Rect.fromLTWH(0, 0, out.toDouble(), out.toDouble()),
      Paint()..filterQuality = FilterQuality.high,
    );
    final cropped = await recorder.endRecording().toImage(out, out);
    final png = await cropped.toByteData(format: ui.ImageByteFormat.png);
    cropped.dispose();
    final dot = widget.path.lastIndexOf('.');
    final path =
        '${dot < 0 ? widget.path : widget.path.substring(0, dot)}'
        '-profile-${DateTime.now().millisecondsSinceEpoch}.png';
    final bytes = png!.buffer.asUint8List();
    if (kIsWeb) {
      final kept = webKeepBytes(bytes, 'profile.png');
      if (mounted) Navigator.pop(context, Media.file(kept));
      return;
    }
    await File(path).writeAsBytes(bytes);
    if (mounted) Navigator.pop(context, Media.file(path));
  }

  @override
  Widget build(BuildContext context) {
    final img = _image;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Text(
                'Move and scale',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) {
                  _d = math.min(box.maxWidth, box.maxHeight) - 32;
                  _circle = Offset(
                    (box.maxWidth - _d) / 2,
                    (box.maxHeight - _d) / 2,
                  );
                  if (img == null) {
                    return const Center(
                      child: CircularProgressIndicator(color: Colors.white),
                    );
                  }
                  final s = _scale(img, _zoom);
                  final offset = _offset ??= Offset(
                    (_d - img.width * s) / 2,
                    (_d - img.height * s) / 2,
                  );
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onScaleStart: _onStart,
                    onScaleUpdate: _onUpdate,
                    child: Stack(
                      children: [
                        Positioned(
                          left: _circle.dx + offset.dx,
                          top: _circle.dy + offset.dy,
                          width: img.width * s,
                          height: img.height * s,
                          child: RawImage(image: img, fit: BoxFit.fill),
                        ),
                        Positioned.fill(
                          child: CustomPaint(
                            painter: _CircleMask(
                              Rect.fromLTWH(_circle.dx, _circle.dy, _d, _d),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Row(
                children: [
                  TextButton(
                    onPressed: _saving ? null : () => Navigator.pop(context),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(color: Colors.white, fontSize: 17),
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: img == null || _saving ? null : _done,
                    child: _saving
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text(
                            'Done',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                            ),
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

/// Darkens everything but the circle, which gets a thin white ring.
class _CircleMask extends CustomPainter {
  const _CircleMask(this.circle);

  final Rect circle;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRect(Offset.zero & size),
        Path()..addOval(circle),
      ),
      Paint()..color = Colors.black.withValues(alpha: 0.6),
    );
    canvas.drawOval(
      circle,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(_CircleMask old) => old.circle != circle;
}
