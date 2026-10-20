import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Tab bar glyphs from the prototype (Lucide outlines plus a fill layer that
/// shows when the tab is active). The house door is cut out with an even-odd
/// fill instead of the prototype's SVG mask.
enum TabGlyph {
  home(
    fill:
        '<path fill-rule="evenodd" d="M3 10a2 2 0 0 1 .709-1.528l7-6a2 2 0 0 1 2.582 0l7 6A2 2 0 0 1 21 10v9a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z M9 21v-8a1 1 0 0 1 1-1h4a1 1 0 0 1 1 1v8z"/>',
    stroke:
        '<path d="M15 21v-8a1 1 0 0 0-1-1h-4a1 1 0 0 0-1 1v8"/><path d="M3 10a2 2 0 0 1 .709-1.528l7-6a2 2 0 0 1 2.582 0l7 6A2 2 0 0 1 21 10v9a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z"/>',
  ),
  discover(
    fill:
        '<path d="m16.24 7.76-1.804 5.411a2 2 0 0 1-1.265 1.265L7.76 16.24l1.804-5.411a2 2 0 0 1 1.265-1.265z"/>',
    stroke:
        '<circle cx="12" cy="12" r="10"/><path d="m16.24 7.76-1.804 5.411a2 2 0 0 1-1.265 1.265L7.76 16.24l1.804-5.411a2 2 0 0 1 1.265-1.265z"/>',
  ),
  inbox(
    fill:
        '<path d="M2.992 16.342a2 2 0 0 1 .094 1.167l-1.065 3.29a1 1 0 0 0 1.236 1.168l3.413-.998a2 2 0 0 1 1.099.092 10 10 0 1 0-4.777-4.719"/>',
    stroke:
        '<path d="M2.992 16.342a2 2 0 0 1 .094 1.167l-1.065 3.29a1 1 0 0 0 1.236 1.168l3.413-.998a2 2 0 0 1 1.099.092 10 10 0 1 0-4.777-4.719"/>',
  );

  const TabGlyph({required this.fill, required this.stroke});

  final String fill;
  final String stroke;

  String svg({required bool on, required Color color}) {
    final hex =
        '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
    final opacity = color.a.toStringAsFixed(3);
    // Stroke widths follow `.phone .tab-glyph path` (1.9, or 2.1 when active).
    return '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24">'
        '${on ? '<g fill="$hex" fill-opacity="$opacity" stroke="none">$fill</g>' : ''}'
        '<g fill="none" stroke="$hex" stroke-opacity="$opacity" stroke-width="${on ? 2.1 : 1.9}" '
        'stroke-linecap="round" stroke-linejoin="round">$stroke</g></svg>';
  }
}

class TabGlyphIcon extends StatelessWidget {
  const TabGlyphIcon(
    this.glyph, {
    required this.on,
    required this.color,
    super.key,
  });

  final TabGlyph glyph;
  final bool on;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      SvgPicture.string(glyph.svg(on: on, color: color), width: 24, height: 24);
}
