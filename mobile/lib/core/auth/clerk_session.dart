import 'package:app_links/app_links.dart';
import 'package:clerk_auth/clerk_auth.dart' as clerk;
import 'package:clerk_flutter/clerk_flutter.dart';
// ClerkFileCache isn't exported by clerk_flutter, but its config takes one.
// ignore: implementation_imports
import 'package:clerk_flutter/src/utils/clerk_file_cache.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../config/env.dart';
import '../web/platform.dart';

/// Where Google and Apple sign-in return to (AndroidManifest, and Clerk's
/// allowed redirect URLs).
const ssoRedirect = 'in.artonym.artonym://sso-callback';

/// Clerk's sign-in state for the app's whole life.
///
/// It's made once at start-up, above [SessionRoot], so switching or signing
/// out (which rebuilds everything below) never throws away a sign-in that's
/// still in progress, such as Google returning from the browser.
abstract final class ClerkSession {
  static ClerkAuthState? _state;

  /// Null when Clerk isn't configured (sample mode).
  static ClerkAuthState? get state => _state;

  static bool _transferring = false;

  static Future<void> start() async {
    if (!Env.clerkConfigured) return;
    // In a browser, Google and Apple come back by loading the site again,
    // so the "link back" is simply the address the page opened at. The
    // sign-in is finished before Clerk starts (see [webSsoFinish]); only
    // if that can't be done is the address handed to Clerk as before.
    final back = kIsWeb ? takeWebSsoReturn() : null;
    final finished = back != null && await webSsoFinish(back);
    if (back != null) {
      debugPrint('Clerk: back from Google/Apple, finished first: $finished');
    }
    final links = kIsWeb
        ? Stream<Uri>.fromIterable([if (back != null && !finished) back])
        // Only the sign-in return; website links are IncomingLinks'.
        : AppLinks().uriLinkStream.where((u) => u.host == 'sso-callback');
    final webStore = clerkWebStorage();
    final state = await ClerkAuthState.create(
      config: ClerkAuthConfig(
        publishableKey: Env.clerkPublishableKey,
        // Google refuses sign-in inside an in-app web view, so it opens in
        // the browser and comes back here.
        redirectionGenerator: (_, _) =>
            kIsWeb ? webSsoRedirect() : Uri.parse(ssoRedirect),
        persistor: webStore as clerk.Persistor?,
        httpService: clerkWebHttp() as clerk.HttpService?,
        fileCache: webStore as ClerkFileCache?,
        deepLinkStream: links.map<Uri?>((uri) {
          // The query holds a one-time token; log only where it came back to.
          debugPrint('Clerk: returned to ${uri.replace(query: '')}');
          final token = uri.queryParameters.containsKey('rotating_token_nonce');
          // Someone new needs their account made once Google or Apple hands
          // back. Only this does it, after asking Clerk where the sign-in
          // stands, and again a little later in case Clerk was still busy.
          // (With a token, Clerk's SDK first finishes the sign-in itself.)
          for (final wait in token ? const [2, 5, 9] : const [0, 3, 7]) {
            Future.delayed(Duration(seconds: wait), () {
              if (_state case final s?) _finishNewAccount(s, refresh: true);
            });
          }
          // Without a token Clerk's SDK would make the account by itself at
          // the same moment as the line above; the two collide and both fail
          // (new people ended up back at the sign-in options). So only links
          // with a token go on to it.
          return token ? uri : null;
        }),
      ),
    );
    // In a browser there's no link back: the page's own changes tell.
    if (kIsWeb) state.addListener(() => _finishNewAccount(state));
    _state = state;
    // Someone new back from Google or Apple: their account is made now.
    if (finished) await _finishNewAccount(state);
    // Signing in or out in another tab: this tab follows.
    if (kIsWeb) onWebSignInElsewhere(webReload);
  }

  /// Google or Apple: signing in ([connect] false) or adding it to the
  /// signed-in account. On a phone Clerk opens the browser and the app gets
  /// a link back; in a browser this tab goes to Google or Apple itself and
  /// the site is opened again afterwards (see [start]).
  static Future<void> sso(
    BuildContext context,
    ClerkAuthState state,
    clerk.Strategy strategy, {
    bool connect = false,
    void Function(clerk.ClerkError)? onError,
  }) async {
    if (!kIsWeb) {
      return connect
          ? state.ssoConnect(context, strategy, onError: onError)
          : state.ssoSignIn(context, strategy, onError: onError);
    }
    final redirect = webSsoRedirect();
    try {
      String? url;
      if (connect) {
        webSsoLeaving(null);
        final before = state.client.user?.externalAccounts?.toSet() ?? {};
        await state.oauthConnect(strategy: strategy, redirect: redirect);
        url = state.client.user?.externalAccounts
            ?.where(
              (a) =>
                  !before.contains(a) &&
                  a.verification.strategy == strategy &&
                  !a.isVerified,
            )
            .firstOrNull
            ?.verification
            .externalVerificationRedirectUrl;
      } else {
        await state.oauthSignIn(strategy: strategy, redirect: redirect);
        url = state
            .client
            .signIn
            ?.firstFactorVerification
            ?.externalVerificationRedirectUrl;
        webSsoLeaving(state.client.signIn?.id);
      }
      if (url == null) throw clerk.ClerkError.clientAppError(message: 'no url');
      webGo(url);
    } on clerk.ClerkError catch (e) {
      onError?.call(e);
    } catch (e) {
      onError?.call(clerk.ClerkError.external(e));
    }
  }

  /// Google or Apple for someone without an account yet: Clerk leaves the
  /// sign-in "transferable", and turning it into a new account is up to
  /// the app.
  /// [refresh] first fetches the sign-in's state from Clerk.
  static Future<void> _finishNewAccount(
    ClerkAuthState state, {
    bool refresh = false,
  }) async {
    if (_transferring || state.user != null) return;
    _transferring = true;
    try {
      // Straight from Clerk: the SDK's refreshClient() keeps the old state
      // unless Clerk's timestamp moved, and after Google it often doesn't,
      // so the new account was sometimes never made.
      if (refresh) {
        await state.fetchApiResponse('/client', method: clerk.HttpMethod.get);
        state.update();
      }
      if (state.user != null) return;
      final pending =
          state.client.signIn?.isTransferable == true ||
          state.client.signUp?.isTransferable == true;
      if (!pending) return;
      debugPrint('Clerk: new account from Google/Apple, creating it');
      await state.transfer();
    } catch (e) {
      debugPrint('Clerk: could not create the account: $e');
    } finally {
      _transferring = false;
    }
    // Signed in now: make sure the screen moves on (an update during
    // another Clerk call can be held back).
    if (state.user != null) {
      Future.delayed(const Duration(milliseconds: 600), state.update);
    }
  }

  /// Signs this phone out, on Clerk too.
  /// The SDK's signOut() forgets its key before asking Clerk to end the
  /// session, so Clerk never hears it and the session stays open there.
  /// Ending each session first fixes that; without a connection the
  /// phone is still signed out.
  static Future<void> signOut(ClerkAuthState state) async {
    for (final s in [...state.client.sessions]) {
      try {
        await state
            .fetchApiResponse('/client/sessions/${s.id}/remove')
            .timeout(const Duration(seconds: 5));
      } catch (e) {
        debugPrint('Clerk: could not end the session: $e');
      }
    }
    await state.signOut();
  }
}
