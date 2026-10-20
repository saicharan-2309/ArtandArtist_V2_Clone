import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'clerk_token_bridge.dart';

/// Supplies the bearer token for API calls. Kept separate from Clerk so data
/// layers can be tested with a fake.
abstract interface class AuthTokenSource {
  Future<String?> token();
}

final authTokenSourceProvider = Provider<AuthTokenSource>(
  (ref) => ref.watch(clerkTokenBridgeProvider),
);
