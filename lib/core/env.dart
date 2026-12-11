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

  /// Same default as travelhues-app `NEXT_PUBLIC_GOOGLE_MAPS_API_KEY`.
  static const googleMapsApiKey = String.fromEnvironment(
    'GOOGLE_MAPS_API_KEY',
    defaultValue: 'AIzaSyAcsD2M_WrBW_ep7k4gGdxABgcAvRvRYT0',
  );

  /// Optional cold-start path for device debugging, e.g. an itinerary URL.
  static const initialRoute = String.fromEnvironment('INITIAL_ROUTE');

  /// Local prototype data, and skip the first-run welcome so a phone can open
  /// the five tabs without a session. `--dart-define=MOCK_MODE=true`.
  static const mockMode = bool.fromEnvironment('MOCK_MODE');

  static bool get supabaseReady =>
      supabaseUrl.isNotEmpty && supabasePublishableKey.isNotEmpty;

  static bool get mapsReady => googleMapsApiKey.isNotEmpty;
}
