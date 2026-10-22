import 'package:flutter/material.dart';

/// A rounded box with a dashed 1px edge (CSS `border: 1px dashed`).
class DashedBox extends StatelessWidget {
  const DashedBox({
    required this.child,
    required this.color,
    this.fill,
    this.radius = 18,
    this.padding = EdgeInsets.zero,
    super.key,
  });

  final Widget child;
  final Color color;
  final Color? fill;
  final double radius;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _DashedEdge(color, fill, radius),
    child: Padding(padding: padding, child: child),
  );
}

class _DashedEdge extends CustomPainter {
  const _DashedEdge(this.color, this.fill, this.radius);

  final Color color;
  final Color? fill;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    if (fill != null) canvas.drawRRect(r, Paint()..color = fill!);
    final edge = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    const dash = 3.0, gap = 3.0;
    for (final m in (Path()..addRRect(r.deflate(0.5))).computeMetrics()) {
      for (var d = 0.0; d < m.length; d += dash + gap) {
        canvas.drawPath(m.extractPath(d, d + dash), edge);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedEdge old) =>
      old.color != color || old.fill != fill || old.radius != radius;
}
