/// Build-time configuration, injected with
/// `--dart-define-from-file=env/<flavor>.json`.
///
/// Only the publishable key ships in the client; secrets live in Supabase
/// edge function env vars.
abstract final class Env {
  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const String supabasePublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
  );

  static bool get hasSupabase =>
      supabaseUrl.isNotEmpty && supabasePublishableKey.isNotEmpty;
}
