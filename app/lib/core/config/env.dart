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

  /// Dedicated Ordo inbox for automatic capture, e.g. `ordo@gmail.com`.
  /// Each user forwards bank emails to `ordo+<alias>@gmail.com`.
  static const String captureInboxAddress = String.fromEnvironment(
    'CAPTURE_INBOX_ADDRESS',
  );

  static bool get hasSupabase =>
      supabaseUrl.isNotEmpty && supabasePublishableKey.isNotEmpty;
}
