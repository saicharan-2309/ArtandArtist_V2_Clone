import 'package:flutter/widgets.dart';

/// Paints [shadows] only outside a rounded rect, like CSS `box-shadow`.
/// Needed behind translucent ("glass") surfaces, where a normal [BoxShadow]
/// would darken the surface itself.
class OuterShadow extends StatelessWidget {
  const OuterShadow({
    required this.shadows,
    required this.radius,
    required this.child,
    super.key,
  });

  final List<BoxShadow> shadows;
  final double radius;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _OuterShadowPainter(shadows, radius), child: child);
}

class _OuterShadowPainter extends CustomPainter {
  _OuterShadowPainter(this.shadows, this.radius);

  final List<BoxShadow> shadows;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    canvas
      ..save()
      ..clipPath(
        Path.combine(
          PathOperation.difference,
          Path()..addRect((Offset.zero & size).inflate(100)),
          Path()..addRRect(rrect),
        ),
      );
    for (final s in shadows) {
      canvas.drawRRect(
        rrect.shift(s.offset).inflate(s.spreadRadius),
        s.toPaint(),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_OuterShadowPainter old) =>
      old.shadows != shadows || old.radius != radius;
}
