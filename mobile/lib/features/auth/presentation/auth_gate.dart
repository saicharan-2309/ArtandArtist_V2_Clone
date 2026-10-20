import 'package:clerk_flutter/clerk_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/clerk_token_bridge.dart';
import '../../../core/config/env.dart';
import '../../entry/entry_flow.dart';
import '../../entry/entry_state.dart';
import 'sign_in_screen.dart';

/// Shows [child] when signed in and the Clerk sign-in screen otherwise, and
/// hands the current auth state to [ClerkTokenBridge].
///
/// Without a Clerk key (front-end work with sample data) it shows the
/// entry flow on first run, then [child].
class AuthGate extends ConsumerWidget {
  const AuthGate({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!Env.clerkConfigured) {
      // Sample mode: the entry flow stands in for sign-up until finished.
      if (ref.watch(onboardedProvider)) return child;
      return EntryFlow(
        skipIntro: ref.read(onboardedProvider.notifier).introSeen,
      );
    }

    final bridge = ref.watch(clerkTokenBridgeProvider);
    return ClerkAuthBuilder(
      signedInBuilder: (context, authState) {
        bridge.attach(authState);
        return child;
      },
      signedOutBuilder: (context, authState) {
        bridge.attach(authState);
        return const SignInScreen();
      },
    );
  }
}
