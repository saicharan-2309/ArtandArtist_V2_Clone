import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/tokens.dart';
import 'app_button.dart';

/// Back button for pushed screens (`.topbar--nav`).
class BackBtn extends StatelessWidget {
  const BackBtn({this.color = AppColors.text, this.background, super.key});

  final Color color;
  final Color? background;

  @override
  Widget build(BuildContext context) => IconBtn(
    LucideIcons.chevronLeft,
    label: 'Back',
    size: 26,
    color: color,
    background: background,
    onTap: () => context.canPop() ? context.pop() : context.go('/home'),
  );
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
          ? const BoxDecoration(
              border: Border(bottom: BorderSide(color: AppColors.line)),
            )
          : null,
      child: Row(
        children: [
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
              style: const TextStyle(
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
            NavBar(title: title, actions: actions, divider: divider),
            Expanded(child: body),
            ?bottom,
          ],
        ),
      ),
    );
  }
}

/// Floating snackbar used for confirmations ("Sent", "Saved").
void showToast(BuildContext context, String text, {double above = 0}) {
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
          16 + above,
        ),
        duration: const Duration(seconds: 2),
      ),
    );
}
