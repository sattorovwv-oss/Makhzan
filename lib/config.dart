/// App configuration.
///
/// The Supabase publishable (anon) key is designed to ship inside the app:
/// data access is controlled by Row Level Security policies on the server
/// (see supabase/schema.sql). Values can be overridden at build time with
///   --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...
class AppConfig {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL', defaultValue: 'https://tdqyxngoqyulaujfaqps.supabase.co');
  static const supabaseAnonKey =
      String.fromEnvironment('SUPABASE_ANON_KEY', defaultValue: 'sb_publishable_xh8TN8KwOBMgY5RvOgKraA_pmgzkUdP');

  /// Table with rare & local books:
  ///   id, title, author, lang (tg|ru|en), genre, cover_url, file_url,
  ///   file_format (epub|txt|pdf), is_rare
  static const booksTable = 'books';
  static const profilesTable = 'profiles';

  /// Web OAuth client ID (Google Cloud → Credentials → "Web application").
  /// The same ID must be set in Supabase → Auth → Providers → Google.
  static const googleServerClientId = '287853221674-bdt61s7d39uo8bfntueabprmr85vno8l.apps.googleusercontent.com';

  /// Pre-parsed texts + real covers of the built-in catalog (cdn/ folder of
  /// the GitHub repo, served worldwide by jsDelivr — fast and cached).
  static const cdnBase = 'https://cdn.jsdelivr.net/gh/sattorovwv-oss/Makhzan@main/cdn';

  /// Deep link for the browser-based Google sign-in fallback.
  /// Add it in Supabase → Authentication → URL Configuration → Redirect URLs.
  static const authRedirect = 'tj.makhzan.makhzan://login-callback';

  /// Supabase Edge Function that turns text into neural speech (Azure Speech).
  static const ttsFunction = 'tts';

  static bool get hasSupabase => supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;

  /// Sent with every request to public APIs (Open Library asks for it).
  static const userAgent = 'Makhzan/1.0 (Android book reader; https://makhzan.app)';
}
