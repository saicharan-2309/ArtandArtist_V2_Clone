import 'package:flutter/material.dart';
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

  @override
  Widget build(BuildContext context) {
    final caption = widget.captions?[_i];
    return Scaffold(
      backgroundColor: Colors.black.withValues(
        alpha: (1 - _drag.abs() / 400).clamp(0.3, 1),
      ),
      body: SafeArea(
        child: Stack(
          children: [
            GestureDetector(
              onVerticalDragUpdate: (d) => setState(() => _drag += d.delta.dy),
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
    );
  }
}
