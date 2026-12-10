import 'data/push.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
// Sentry's direct sender isn't exported; the website needs it (below).
// ignore: implementation_imports
import 'package:sentry/src/transport/http_transport.dart';
// ignore: implementation_imports
import 'package:sentry/src/transport/rate_limiter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/auth/clerk_session.dart';
import 'core/auth/clerk_token_bridge.dart';
import 'core/config/env.dart';
import 'core/session.dart';
import 'core/storage/local_cache.dart';
import 'core/widgets/offline_start.dart';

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
  // Sign-in needs the internet to start. Without it the phone would sit on
  // the launch logo with no word of why: after a few seconds, say so. The
  // real app replaces this screen once the connection is back.
  final clerkStarted = ClerkSession.start();
  final quick = await Future.any([
    clerkStarted.then((_) => true),
    Future<bool>.delayed(const Duration(seconds: 6), () => false),
  ]);
  if (!quick) runApp(const OfflineStart());
  await clerkStarted;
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
    // servers and hand every report to it. The site allows no outside
    // scripts (it keeps the sign-in in the browser), so the JavaScript SDK
    // never runs: reports go straight to Sentry from Dart instead (the
    // site's Content-Security-Policy allows Sentry's address).
    if (kIsWeb) {
      options.autoInitializeNativeSdk = false;
      options.transport = HttpTransport(options, RateLimiter(options));
    }
  }, appRunner: () => runApp(SentryWidget(child: app)));
  // A build made with --dart-define=SENTRY_SELFTEST=true sends one message
  // on start, to prove crash reports reach Sentry (docs/web/QA.md).
  // Releases never set it.
  if (const bool.fromEnvironment('SENTRY_SELFTEST')) {
    await Sentry.captureMessage('Self-test from ${Env.appEnv} build');
  }
}
