import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../theme/tokens.dart';

/// Makes something tappable reachable by keyboard: Tab focuses it, Enter or
/// Space presses it, and a ring shows where the focus is (only while the
/// keyboard is being used, never after a tap). On a phone it changes
/// nothing. Pressable and the website's top bar use it; anything built on a
/// bare GestureDetector should too.
class KeyTap extends StatefulWidget {
  const KeyTap({
    required this.child,
    required this.onTap,
    this.radius = 12,
    super.key,
  });

  final Widget child;

  /// Null: not focusable (nothing to press).
  final VoidCallback? onTap;

  /// The ring's corner radius, to follow the shape it surrounds.
  final double radius;

  @override
  State<KeyTap> createState() => _KeyTapState();
}

class _KeyTapState extends State<KeyTap> {
  static const _keys = <ShortcutActivator, Intent>{
    SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
    SingleActivator(LogicalKeyboardKey.numpadEnter): ActivateIntent(),
    SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
  };

  bool _ring = false;

  @override
  Widget build(BuildContext context) {
    final onTap = widget.onTap;
    if (onTap == null) return widget.child;
    return FocusableActionDetector(
      // The website's default keys don't press buttons (it leaves that to
      // the browser), so Enter and Space are named here.
      shortcuts: _keys,
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            onTap();
            return null;
          },
        ),
      },
      onShowFocusHighlight: (on) => setState(() => _ring = on),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(widget.radius),
          border: _ring
              ? Border.all(color: AppColors.brand, width: 2)
              : const Border.fromBorderSide(BorderSide.none),
        ),
        child: widget.child,
      ),
    );
  }
}

/// A GestureDetector for taps that the keyboard reaches too ([KeyTap]): use
/// it wherever something is pressed (rows, chips, avatars, links).
class TapDetector extends StatelessWidget {
  const TapDetector({
    required this.child,
    this.onTap,
    this.onLongPress,
    this.onSecondaryTap,
    this.behavior,
    this.radius = 12,
    super.key,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onSecondaryTap;
  final HitTestBehavior? behavior;
  final double radius;

  @override
  Widget build(BuildContext context) => KeyTap(
    onTap: onTap,
    radius: radius,
    child: GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      onSecondaryTap: onSecondaryTap,
      behavior: behavior,
      child: child,
    ),
  );
}
