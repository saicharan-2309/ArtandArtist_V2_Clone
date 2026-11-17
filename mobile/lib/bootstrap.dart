import 'data/push.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/auth/clerk_session.dart';
import 'core/auth/clerk_token_bridge.dart';
import 'core/config/env.dart';
import 'core/session.dart';
import 'core/storage/local_cache.dart';

Future<void> bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();
  // In a browser: /people/… rather than /#/people/… (no effect on phones).
  usePathUrlStrategy();
  // Pages opened on top (a profile, a chat) show their own address, so
  // they can be shared and reloading stays on them.
  GoRouter.optionURLReflectsImperativeAPIs = true;
  await keepPhonesUpright();
  // Release builds keep diagnostics out of the phone's shared log.
  if (kReleaseMode) debugPrint = (String? message, {int? wrapWidth}) {};
  await LocalCache.init();
  AppSession.load();
  await ClerkSession.start();
  await Push.init();

  final tokenBridge = ClerkTokenBridge();

  // Supabase trusts Clerk-issued JWTs (third-party auth), so the client
  // sends the Clerk session token instead of using Supabase Auth.
  if (Env.supabaseUrl.isNotEmpty && Env.supabasePublishableKey.isNotEmpty) {
    await Supabase.initialize(
      url: Env.supabaseUrl,
      publishableKey: Env.supabasePublishableKey,
      accessToken: tokenBridge.token,
    );
  }

  // A new person signing in starts every provider afresh.
  final app = SessionRoot(
    builder: () => ProviderScope(
      overrides: [clerkTokenBridgeProvider.overrideWithValue(tokenBridge)],
      child: const ArtonymApp(),
    ),
  );

  if (Env.sentryDsn.isEmpty) {
    runApp(app);
    return;
  }
  await SentryFlutter.init((options) {
    options.dsn = Env.sentryDsn;
    options.environment = Env.appEnv;
    options.tracesSampleRate = Env.isProd ? 0.2 : 1.0;
    options.sendDefaultPii = false;
    // In a browser Sentry would load its JavaScript SDK from Sentry's own
    // servers. The site allows no outside scripts (it keeps the sign-in in
    // the browser), so crashes are reported from Dart alone.
    if (kIsWeb) options.autoInitializeNativeSdk = false;
  }, appRunner: () => runApp(SentryWidget(child: app)));
}
