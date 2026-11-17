import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/nav_bar.dart';

/// An address the app doesn't have (a mistyped or old link).
class NotFoundScreen extends StatelessWidget {
  const NotFoundScreen({super.key});

  @override
  Widget build(BuildContext context) => PageScaffold(
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.gutter),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.compass, size: 40, color: AppColors.text2),
            const SizedBox(height: 14),
            Text(
              'This page doesn\'t exist',
              textAlign: TextAlign.center,
              style: AppText.sectionTitle.copyWith(color: AppColors.text),
            ),
            const SizedBox(height: 6),
            Text(
              'The link may be mistyped, or what it pointed to was removed.',
              textAlign: TextAlign.center,
              style: AppText.meta,
            ),
            const SizedBox(height: 20),
            AppButton('Go to Home', onTap: () => context.go('/home')),
          ],
        ),
      ),
    ),
  );
}
