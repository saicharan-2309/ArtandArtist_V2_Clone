import 'package:clerk_flutter/clerk_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/auth/clerk_session.dart';
import 'core/router/routes.dart';
import 'core/session.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/appearance.dart';
import 'core/theme/tokens.dart';
import 'features/settings/policy_update.dart';

class ArtonymApp extends ConsumerWidget {
  const ArtonymApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appearance = ref.watch(appearanceProvider);
    final app = MaterialApp.router(
      title: 'Art and Artist',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeModeFor(appearance),
      scaffoldMessengerKey: AppSession.messenger,
      routerConfig: ref.watch(routerProvider),
      // Phone text size is respected up to 1.15×, which the layouts are
      // built for; beyond that, cards and rails would clip.
      builder: (context, child) => MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.15,
        child: _Brightness(
          child: Stack(
            children: [
              child!,
              Positioned.fill(
                child: PolicyUpdateOverlay(
                  onYourData: () =>
                      ref.read(routerProvider).push(Paths.settings('data')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    final clerk = ClerkSession.state;
    if (clerk == null) return app;
    return ClerkAuth(authState: clerk, child: app);
  }
}

/// Points [AppColors] at the palette for the current brightness. Colours
/// are read at build time, so after a switch every element is rebuilt in
/// place (navigation and form state are kept).
class _Brightness extends StatefulWidget {
  const _Brightness({required this.child});

  final Widget child;

  @override
  State<_Brightness> createState() => _BrightnessState();
}

class _BrightnessState extends State<_Brightness> {
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    if (AppColors.dark != dark) {
      AppColors.dark = dark;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        void visit(Element e) {
          e.markNeedsBuild();
          e.visitChildren(visit);
        }

        if (mounted) (context as Element).visitChildren(visit);
      });
    }
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: widget.child,
    );
  }
}
