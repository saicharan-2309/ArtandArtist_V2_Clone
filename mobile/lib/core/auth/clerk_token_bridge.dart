import 'package:clerk_flutter/clerk_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'auth_token_source.dart';

/// Exposes the Clerk session token (which lives in the widget tree) to code
/// outside it: the Dio interceptor and the Supabase client.
///
/// This is the only file that touches the Clerk session API, so SDK changes
/// stay contained here.
class ClerkTokenBridge implements AuthTokenSource {
  ClerkAuthState? _authState;

  void attach(ClerkAuthState authState) => _authState = authState;

  @override
  Future<String?> token() async {
    final authState = _authState;
    if (authState == null || authState.user == null) return null;
    final sessionToken = await authState.sessionToken();
    return sessionToken.jwt;
  }
}

final clerkTokenBridgeProvider = Provider<ClerkTokenBridge>(
  (ref) => throw UnimplementedError('Overridden in bootstrap()'),
);
