import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';

import 'key_tap.dart';

/// Scales its child down slightly while pressed, like the prototype's
/// `.pressable` cards (`scale: .96–.985`). With a mouse (the web app) it
/// shows the hand cursor and dims a touch under the pointer, so what can
/// be clicked is plain to see; the keyboard reaches it too ([KeyTap]).
class Pressable extends StatefulWidget {
  const Pressable({
    required this.child,
    this.onTap,
    this.onLongPress,
    this.scale = 0.97,
    this.semanticLabel,
    super.key,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scale;
  final String? semanticLabel;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;
  bool _hover = false;

  void _set(bool down) {
    if (widget.onTap != null && _down != down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) {
    final tappable = widget.onTap != null || widget.onLongPress != null;
    return MouseRegion(
      cursor: tappable ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: (_) {
        if (tappable && kIsWeb) setState(() => _hover = true);
      },
      onExit: (_) {
        if (_hover) setState(() => _hover = false);
      },
      child: Semantics(
        button: widget.onTap != null,
        label: widget.semanticLabel,
        // Tab reaches it and Enter or Space presses it (the website).
        child: KeyTap(
          onTap: widget.onTap,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            onLongPress: widget.onLongPress,
            // With a mouse, right-click opens what a long press does.
            onSecondaryTap: kIsWeb ? widget.onLongPress : null,
            onTapDown: (_) => _set(true),
            onTapUp: (_) => _set(false),
            onTapCancel: () => _set(false),
            child: AnimatedScale(
              // The phone's "remove animations" setting: no press shrink.
              scale: _down && !_still(context) ? widget.scale : 1,
              duration: const Duration(milliseconds: 150),
              curve: Curves.easeOut,
              child: kIsWeb
                  ? AnimatedOpacity(
                      opacity: _hover && !_down ? 0.82 : 1,
                      duration: const Duration(milliseconds: 120),
                      child: widget.child,
                    )
                  : widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

/// The phone asks for less motion (Android "Remove animations", iPhone
/// "Reduce Motion").
bool _still(BuildContext context) =>
    MediaQuery.maybeDisableAnimationsOf(context) ?? false;
