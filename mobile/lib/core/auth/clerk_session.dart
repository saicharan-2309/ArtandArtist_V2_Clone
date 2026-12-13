import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:clerk_auth/clerk_auth.dart' as clerk;
import 'package:clerk_flutter/clerk_flutter.dart';
// ClerkFileCache isn't exported by clerk_flutter, but its config takes one.
// ignore: implementation_imports
import 'package:clerk_flutter/src/utils/clerk_file_cache.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'package:sentry_flutter/sentry_flutter.dart';

import '../config/env.dart';
import '../session.dart';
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

  /// Back from Google or Apple and still finishing the sign-in: the
  /// sign-in screen shows a wait instead of its options, so it doesn't
  /// look as if nothing happened. Ends once they're in, or when it's
  /// said that it didn't work.
  static final finishing = ValueNotifier<bool>(false);
  static Timer? _finishingLimit;

  static void _setFinishing(bool on) {
    finishing.value = on;
    _finishingLimit?.cancel();
    // Never stuck on the wait, whatever happens.
    if (on) {
      _finishingLimit = Timer(
        const Duration(seconds: 25),
        () => finishing.value = false,
      );
    }
  }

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
      _setFinishing(true);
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
          _setFinishing(true);
          // Someone new needs their account made once Google or Apple hands
          // back. Only this does it, after asking Clerk where the sign-in
          // stands, and again a little later in case Clerk was still busy.
          // (With a token, Clerk's SDK first finishes the sign-in itself.)
          final waits = token ? const [2, 5, 9] : const [0, 3, 7];
          for (final wait in waits) {
            Future.delayed(Duration(seconds: wait), () {
              if (_state case final s?) {
                _finishNewAccount(
                  s,
                  refresh: true,
                  // After the last try, a sign-in that went nowhere is said
                  // (it used to leave the person on the options, silently).
                  lastTry: wait == waits.last,
                );
              }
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
    // Clerk's package starts from its saved copy of the sign-in, from
    // before the browser left, which doesn't show Apple's or Google's
    // answer yet (so the first try did nothing and only a second worked).
    // So ask Clerk where it stands, and again a little later in case it
    // was still busy; after the last try, a sign-in that went nowhere is
    // said.
    if (finished) {
      const waits = [0, 2, 5];
      for (final wait in waits) {
        Future.delayed(
          Duration(seconds: wait),
          () => _finishNewAccount(
            state,
            refresh: true,
            lastTry: wait == waits.last,
          ),
        );
      }
    }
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
    bool lastTry = false,
  }) async {
    if (state.user != null) {
      if (finishing.value) _setFinishing(false);
      return;
    }
    if (_transferring) {
      // Still busy with an earlier try: the last word waits for it.
      if (lastTry) {
        Future.delayed(
          const Duration(seconds: 3),
          () => _finishNewAccount(state, lastTry: true),
        );
      }
      return;
    }
    _transferring = true;
    Object? failure;
    try {
      // Straight from Clerk: the SDK's refreshClient() keeps the old state
      // unless Clerk's timestamp moved, and after Google it often doesn't,
      // so the new account was sometimes never made.
      if (refresh) {
        await state.fetchApiResponse('/client', method: clerk.HttpMethod.get);
        state.update();
      }
      final pending =
          state.user == null &&
          (state.client.signIn?.isTransferable == true ||
              state.client.signUp?.isTransferable == true);
      if (pending) {
        debugPrint('Clerk: new account from Google/Apple, creating it');
        await state.transfer();
      }
    } catch (e) {
      failure = e;
      debugPrint('Clerk: could not create the account: $e');
    } finally {
      _transferring = false;
    }
    if (lastTry && state.user == null) {
      _setFinishing(false);
      _saySsoFailed(state, failure);
    }
    // Signed in now: make sure the screen moves on (an update during
    // another Clerk call can be held back).
    if (state.user != null) {
      _setFinishing(false);
      Future.delayed(const Duration(milliseconds: 600), state.update);
    }
  }

  /// Back from Google or Apple with no account to show for it: says so,
  /// with Clerk's reason, and reports it (no names or addresses) so the
  /// cause can be found.
  static void _saySsoFailed(ClerkAuthState state, Object? failure) {
    final signIn = state.client.signIn;
    final check = signIn?.firstFactorVerification;
    final signUp = state.client.signUp;
    final via = switch ((check?.strategy ??
            signUp?.verifications.values.map((v) => v.strategy).firstOrNull)
        ?.toString()) {
      final s? when s.contains('apple') => 'Apple',
      final s? when s.contains('google') => 'Google',
      _ => 'Google or Apple',
    };
    final reason = check?.errorMessage;
    debugPrint(
      'Clerk: back from $via without signing in: sign-in ${signIn?.status}, '
      'check ${check?.status}, sign-up ${signUp?.status}, $reason, $failure',
    );
    unawaited(
      Sentry.captureMessage(
        'Social sign-in returned without an account',
        withScope: (scope) => scope.setContexts('sign-in', {
          'via': via,
          'sign_in_status': '${signIn?.status}',
          'check_status': '${check?.status}',
          'sign_up_status': '${signUp?.status}',
          'missing': '${signUp?.missingFields}',
          'reason': ?reason,
          if (failure != null) 'failure': '${failure.runtimeType}',
        }),
      ),
    );
    AppSession.say(
      reason == null || reason.isEmpty
          ? "Couldn't finish signing in with $via. Try again."
          : "Couldn't finish signing in with $via: $reason",
    );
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
