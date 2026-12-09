class SupabaseConstants {
  SupabaseConstants._();

  /// Project URL dari dashboard Supabase Anda.
  /// Disarankan disuplai via --dart-define-from-file=.env atau --dart-define=SUPABASE_URL=...
  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'YOUR_SUPABASE_URL_HERE',
  );

  /// Project Publishable / Anon API Key dari dashboard Supabase Anda.
  /// Disarankan disuplai via --dart-define-from-file=.env atau --dart-define=SUPABASE_ANON_KEY=...
  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: 'YOUR_SUPABASE_ANON_KEY_HERE',
  );

  /// Telegram Bot API Token untuk pengiriman notifikasi pengingat otomatis
  static const String telegramBotToken = String.fromEnvironment(
    'TELEGRAM_BOT_TOKEN',
    defaultValue: '',
  );

  /// Helper untuk mengecek apakah Bot Telegram sudah dikonfigurasi
  static bool get isTelegramBotConfigured =>
      isValidTelegramToken(telegramBotToken);

  /// Helper murni untuk mengevaluasi validitas token Bot Telegram
  static bool isValidTelegramToken(String token) =>
      token.trim().isNotEmpty && !token.contains('YOUR_BOT_TOKEN');

  /// Helper untuk mengecek apakah URL dan Anon Key sudah diisi oleh pengguna
  static bool get isConfigured => isValidConfig(supabaseUrl, supabaseAnonKey);

  /// Helper murni untuk mengevaluasi pasangan URL dan Anon Key Supabase
  static bool isValidConfig(String url, String anonKey) {
    final uri = Uri.tryParse(url);
    return url.isNotEmpty &&
        anonKey.isNotEmpty &&
        !url.contains('YOUR_SUPABASE_URL_HERE') &&
        !anonKey.contains('YOUR_SUPABASE_ANON_KEY_HERE') &&
        uri != null &&
        uri.hasScheme &&
        uri.host.isNotEmpty;
  }
}
