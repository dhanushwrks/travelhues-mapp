/// Runtime config via `--dart-define=KEY=value`.
class AppEnv {
  static const apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://13.235.93.245.sslip.io',
  );

  /// Public website, used for Terms / Privacy links. Defaults to the API host.
  static const webBaseUrl = String.fromEnvironment(
    'WEB_BASE_URL',
    defaultValue: apiBaseUrl,
  );

  static const supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://qiwhjjeaidwxhlnsmiug.supabase.co',
  );

  static const supabasePublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: 'sb_publishable_AlMmgjgGpi4ySV74Q6kjHw_eJ61s0Lw',
  );

  /// Optional cold-start path for device debugging, e.g. an itinerary URL.
  static const initialRoute = String.fromEnvironment('INITIAL_ROUTE');

  /// Optional test accounts for reviewers and QA. Nothing is committed: pass
  /// them with `--dart-define-from-file=test_logins.json` (git-ignored, see
  /// `test_logins.example.json`). A button only shows when both its email and
  /// password are set.
  static const testTravelerEmail = String.fromEnvironment('TEST_TRAVELER_EMAIL');
  static const testTravelerPassword = String.fromEnvironment('TEST_TRAVELER_PASSWORD');
  static const testCreatorEmail = String.fromEnvironment('TEST_CREATOR_EMAIL');
  static const testCreatorPassword = String.fromEnvironment('TEST_CREATOR_PASSWORD');

  static bool get supabaseReady =>
      supabaseUrl.isNotEmpty && supabasePublishableKey.isNotEmpty;
}
