import 'package:app_links/app_links.dart';
import 'package:clerk_flutter/clerk_flutter.dart';
import 'package:flutter/foundation.dart';

import '../config/env.dart';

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
    final state = await ClerkAuthState.create(
      config: ClerkAuthConfig(
        publishableKey: Env.clerkPublishableKey,
        // Google refuses sign-in inside an in-app web view, so it opens in
        // the browser and comes back here.
        redirectionGenerator: (_, _) => Uri.parse(ssoRedirect),
        deepLinkStream: AppLinks().uriLinkStream.map((uri) {
          // The query holds a one-time token; log only where it came back to.
          debugPrint('Clerk: returned to ${uri.replace(query: '')}');
          // Clerk doesn't always announce the change after a return, so
          // check for an account still to be created once it has settled.
          for (final wait in const [2, 5]) {
            Future.delayed(Duration(seconds: wait), () {
              if (_state case final s?) _finishNewAccount(s);
            });
          }
          return uri;
        }),
      ),
    );
    state.addListener(() => _finishNewAccount(state));
    _state = state;
  }

  /// Google or Apple for someone without an account yet: Clerk leaves the
  /// sign-in "transferable", and turning it into a new account is up to
  /// the app.
  static Future<void> _finishNewAccount(ClerkAuthState state) async {
    if (_transferring || state.user != null) return;
    final pending =
        state.client.signIn?.isTransferable == true ||
        state.client.signUp?.isTransferable == true;
    if (!pending) return;
    _transferring = true;
    try {
      debugPrint('Clerk: new account from Google/Apple, creating it');
      await state.transfer();
    } catch (e) {
      debugPrint('Clerk: could not create the account: $e');
    } finally {
      _transferring = false;
    }
  }
}
