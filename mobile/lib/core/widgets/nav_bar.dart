import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/tokens.dart';
import 'app_button.dart';

/// Back button for pushed screens (`.topbar--nav`).
class BackBtn extends StatelessWidget {
  const BackBtn({this.color, this.background, this.onBack, super.key});

  final Color? color;
  final Color? background;

  /// Replaces the usual "go back" (for a pane that always returns to the
  /// same place).
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) => IconBtn(
    LucideIcons.chevronLeft,
    label: 'Back',
    size: 26,
    color: color,
    background: background,
    onTap:
        onBack ??
        () {
          // A page pushed straight onto a navigator (not through the router)
          // closes first; then the router's own pages; else Home.
          final nav = Navigator.of(context);
          if (nav.canPop()) {
            nav.pop();
          } else if (context.canPop()) {
            context.pop();
          } else {
            context.go('/home');
          }
        },
  );
}

/// Hides the back button of the [NavBar]s inside it: for pages shown as a
/// pane of a bigger page (Settings on a desktop), where back would leave
/// the whole page rather than the pane.
class HideBack extends InheritedWidget {
  const HideBack({required super.child, super.key});

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<HideBack>() != null;

  @override
  bool updateShouldNotify(HideBack old) => false;
}

/// Top bar for pushed screens: back on the left, optional centred title,
/// trailing actions on the right.
class NavBar extends StatelessWidget {
  const NavBar({
    this.title,
    this.actions = const [],
    this.divider = false,
    super.key,
  });

  final String? title;
  final List<Widget> actions;
  final bool divider;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: divider
          ? BoxDecoration(
              border: Border(bottom: BorderSide(color: AppColors.line)),
            )
          : null,
      child: Row(
        children: [
          if (HideBack.of(context))
            const SizedBox(width: 40)
          else
            const BackBtn(),
          Expanded(
            child: title == null
                ? const SizedBox()
                : Text(
                    title!,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
          ),
          SizedBox(
            width: actions.isEmpty ? 40 : null,
            child: Row(mainAxisSize: MainAxisSize.min, children: actions),
          ),
        ],
      ),
    );
  }
}

/// Large page title under a [NavBar] (`.title-block` + `.large-title`).
class LargeTitle extends StatelessWidget {
  const LargeTitle(this.text, {this.subtitle, super.key});

  final String text;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.gutter,
        4,
        AppSpace.gutter,
        16,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            text,
            style: const TextStyle(
              fontSize: 34,
              fontWeight: FontWeight.w600,
              height: 1.05,
              letterSpacing: -0.34,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 6),
            Text(
              subtitle!,
              style: TextStyle(
                fontSize: 15,
                height: 1.4,
                color: AppColors.text2,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Plain page scaffold for pushed screens: page colour, safe area, nav bar.
class PageScaffold extends StatelessWidget {
  const PageScaffold({
    required this.body,
    this.title,
    this.actions = const [],
    this.bottom,
    this.divider = false,
    super.key,
  });

  final Widget body;
  final String? title;
  final List<Widget> actions;
  final Widget? bottom;
  final bool divider;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        bottom: bottom == null,
        child: Column(
          children: [
            // The title is big and on the left under the back arrow, as on
            // the other pushed pages; it stays put while the body scrolls.
            NavBar(actions: actions, divider: false),
            if (title != null)
              Align(alignment: Alignment.centerLeft, child: LargeTitle(title!)),
            if (divider)
              Divider(height: 1, thickness: 1, color: AppColors.line),
            Expanded(child: body),
            ?bottom,
          ],
        ),
      ),
    );
  }
}

/// Floating toast used for confirmations ("Saved", "Sent"), with an
/// optional action ("View", "Undo"). On tab screens it sits above the
/// floating tab bar, as in the prototype.
void showToast(
  BuildContext context,
  String text, {
  double? above,
  String? actionLabel,
  VoidCallback? onAction,
}) {
  final onTab = StatefulNavigationShell.maybeOf(context) != null;
  final lift =
      above ?? (onTab ? 92.0 + MediaQuery.paddingOf(context).bottom : 0);
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(text),
        behavior: SnackBarBehavior.floating,
        margin: EdgeInsets.fromLTRB(
          AppSpace.gutter,
          0,
          AppSpace.gutter,
          16 + lift,
        ),
        duration: Duration(seconds: actionLabel == null ? 2 : 4),
        // Toasts with "Undo" still go away by themselves.
        persist: false,
        action: actionLabel == null
            ? null
            : SnackBarAction(label: actionLabel, onPressed: onAction ?? () {}),
      ),
    );
}
