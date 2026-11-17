import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'app_photo.dart';

/// Full-screen dark viewer for stills: swipe between them, drag down to
/// close (`.viewer`).
Future<void> openMediaViewer(
  BuildContext context, {
  required List<Media> items,
  int index = 0,
  List<String>? captions,
}) => Navigator.of(context, rootNavigator: true).push(
  PageRouteBuilder<void>(
    opaque: false,
    barrierColor: Colors.black,
    transitionDuration: const Duration(milliseconds: 220),
    reverseTransitionDuration: const Duration(milliseconds: 180),
    pageBuilder: (_, _, _) =>
        _Viewer(items: items, index: index, captions: captions),
    transitionsBuilder: (_, a, _, child) => FadeTransition(
      opacity: a,
      child: ScaleTransition(
        scale: Tween(
          begin: 0.94,
          end: 1.0,
        ).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
        child: child,
      ),
    ),
  ),
);

class _Viewer extends StatefulWidget {
  const _Viewer({required this.items, required this.index, this.captions});

  final List<Media> items;
  final int index;
  final List<String>? captions;

  @override
  State<_Viewer> createState() => _ViewerState();
}

class _ViewerState extends State<_Viewer> {
  late final PageController _pages = PageController(initialPage: widget.index);
  late int _i = widget.index;
  double _drag = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _go(int to) {
    if (to < 0 || to >= widget.items.length) return;
    _pages.animateToPage(
      to,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOut,
    );
  }

  /// With a keyboard: ← and → move between photos, Esc closes.
  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.escape) {
      Navigator.pop(context);
    } else if (k == LogicalKeyboardKey.arrowLeft) {
      _go(_i - 1);
    } else if (k == LogicalKeyboardKey.arrowRight) {
      _go(_i + 1);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  Widget _arrow(IconData icon, String label, VoidCallback onTap) => Semantics(
    button: true,
    label: label,
    child: MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 48,
          height: 48,
          decoration: const BoxDecoration(
            color: Color(0x33FFFFFF),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 24, color: Colors.white),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final caption = widget.captions?[_i];
    return Focus(
      autofocus: true,
      onKeyEvent: _onKey,
      child: Scaffold(
        backgroundColor: Colors.black.withValues(
          alpha: (1 - _drag.abs() / 400).clamp(0.3, 1),
        ),
        body: SafeArea(
          child: Stack(
            children: [
              GestureDetector(
                onVerticalDragUpdate: (d) =>
                    setState(() => _drag += d.delta.dy),
                onVerticalDragEnd: (_) {
                  if (_drag.abs() > 120) {
                    Navigator.pop(context);
                  } else {
                    setState(() => _drag = 0);
                  }
                },
                child: Transform.translate(
                  offset: Offset(0, _drag),
                  child: PageView.builder(
                    controller: _pages,
                    itemCount: widget.items.length,
                    onPageChanged: (i) => setState(() => _i = i),
                    itemBuilder: (_, i) => InteractiveViewer(
                      child: Center(
                        child: AppPhoto(widget.items[i], fit: BoxFit.contain),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 8,
                left: 8,
                right: 16,
                child: Row(
                  children: [
                    Semantics(
                      button: true,
                      label: 'Close',
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: () => Navigator.pop(context),
                          child: Container(
                            width: 40,
                            height: 40,
                            decoration: const BoxDecoration(
                              color: Color(0x33FFFFFF),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              LucideIcons.x,
                              size: 20,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const Spacer(),
                    if (widget.items.length > 1)
                      Text(
                        '${_i + 1} / ${widget.items.length}',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                  ],
                ),
              ),
              // A mouse can't swipe: arrows at the sides.
              if (kIsWeb && _i > 0)
                Positioned(
                  left: 16,
                  top: 0,
                  bottom: 0,
                  child: Center(
                    child: _arrow(
                      LucideIcons.chevronLeft,
                      'Previous',
                      () => _go(_i - 1),
                    ),
                  ),
                ),
              if (kIsWeb && _i < widget.items.length - 1)
                Positioned(
                  right: 16,
                  top: 0,
                  bottom: 0,
                  child: Center(
                    child: _arrow(
                      LucideIcons.chevronRight,
                      'Next',
                      () => _go(_i + 1),
                    ),
                  ),
                ),
              if (caption != null && caption.isNotEmpty)
                Positioned(
                  left: 20,
                  right: 20,
                  bottom: 24,
                  child: Text(
                    caption,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 15,
                      color: Color(0xE6FFFFFF),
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
