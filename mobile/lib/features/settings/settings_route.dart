import 'package:flutter/material.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/nav_bar.dart' show HideBack;
import '../../shell/desktop.dart';
import 'settings_screen.dart';

/// Settings: on a desktop the menu stays on the left and the chosen page
/// opens on the right (Account to begin with); on a phone, as before.
class SettingsRoute extends StatelessWidget {
  const SettingsRoute({this.page, super.key});

  final String? page;

  static const _menuWidth = 380.0;

  @override
  Widget build(BuildContext context) {
    if (!Desktop.of(context)) return SettingsScreen(page: page);
    final media = MediaQuery.of(context);
    Widget sized(double width, Widget child) => SizedBox(
      width: width,
      child: ClipRect(
        child: MediaQuery(
          data: media.copyWith(size: Size(width, media.size.height)),
          // The sidebar moves between pages here; a pane's back arrow
          // would leave Settings altogether.
          child: HideBack(child: child),
        ),
      ),
    );
    return LayoutBuilder(
      builder: (context, box) => Row(
        children: [
          sized(_menuWidth, const SettingsScreen()),
          Container(width: 0.5, color: AppColors.line),
          sized(
            box.maxWidth - _menuWidth - 0.5,
            SettingsScreen(
              page: page ?? 'account',
              key: ValueKey(page ?? 'account'),
            ),
          ),
        ],
      ),
    );
  }
}
