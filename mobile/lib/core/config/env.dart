/// Compile-time configuration, supplied with
/// `flutter run --dart-define-from-file=env/dev.json`.
abstract final class Env {
  static const appEnv = String.fromEnvironment('APP_ENV', defaultValue: 'dev');
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabasePublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
  );
  static const clerkPublishableKey = String.fromEnvironment(
    'CLERK_PUBLISHABLE_KEY',
  );
  static const sentryDsn = String.fromEnvironment('SENTRY_DSN');

  static bool get isProd => appEnv == 'prod';

  /// False while the template placeholder (`pk_test_...`) is still in place.
  static bool get clerkConfigured =>
      clerkPublishableKey.startsWith('pk_') &&
      !clerkPublishableKey.endsWith('...');
}
