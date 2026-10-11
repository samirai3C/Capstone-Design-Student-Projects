/// Supabase connection settings, read at build time from `env.json`:
///
///   flutter run --dart-define-from-file=env.json
///
/// Only the public publishable (or legacy "anon") key belongs here. The service-role key must
/// never be put in the app.
class Env {
  const Env._();

  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabasePublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
  );

  static bool get isConfigured =>
      supabaseUrl.startsWith('https://') &&
      !supabaseUrl.contains('YOUR-PROJECT') &&
      supabasePublishableKey.isNotEmpty &&
      !supabasePublishableKey.startsWith('YOUR-');
}
