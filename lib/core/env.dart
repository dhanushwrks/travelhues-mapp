/// Runtime config via `--dart-define=KEY=value`.
class AppEnv {
  static const apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://13.235.93.245.sslip.io',
  );

  /// Public website: Terms, Privacy, creator pages, stories and invites. Change
  /// it here when the site moves to its own address.
  static const webBaseUrl = String.fromEnvironment(
    'WEB_BASE_URL',
    defaultValue: 'https://travelhues-app.vercel.app',
  );

  /// The website's address as people read it.
  static String get webHost => Uri.parse(webBaseUrl).host;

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

  static bool get supabaseReady =>
      supabaseUrl.isNotEmpty && supabasePublishableKey.isNotEmpty;
}
