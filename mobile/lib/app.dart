import 'package:app_links/app_links.dart';
import 'package:clerk_flutter/clerk_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/config/env.dart';
import 'core/router/routes.dart';
import 'core/session.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/appearance.dart';
import 'core/theme/tokens.dart';
import 'features/settings/policy_update.dart';

/// Where Google and Apple sign-in return to (AndroidManifest, and Clerk's
/// allowed redirect URLs).
const ssoRedirect = 'in.artonym.artonym://sso-callback';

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
      builder: (context, child) => _Brightness(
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
    );
    if (!Env.clerkConfigured) return app;
    return ClerkAuth(
      config: ClerkAuthConfig(
        publishableKey: Env.clerkPublishableKey,
        // Google and Apple open the browser and come back to the app here
        // (Google refuses sign-in inside an in-app web view).
        redirectionGenerator: (_, _) => Uri.parse(ssoRedirect),
        deepLinkStream: AppLinks().uriLinkStream,
      ),
      child: app,
    );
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
