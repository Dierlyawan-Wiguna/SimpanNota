import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;

class SupabaseConstants {
  SupabaseConstants._();

  static const String _defaultUrl = 'YOUR_SUPABASE_URL_HERE';
  static const String _defaultAnonKey = 'YOUR_SUPABASE_ANON_KEY_HERE';

  static const String _envDefineUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: _defaultUrl,
  );

  static const String _envDefineAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: _defaultAnonKey,
  );

  static const String _envDefineTelegramBotToken = String.fromEnvironment(
    'TELEGRAM_BOT_TOKEN',
    defaultValue: '',
  );

  static String? _runtimeUrl;
  static String? _runtimeAnonKey;
  static String? _runtimeTelegramBotToken;

  /// Project URL dari dashboard Supabase Anda.
  /// Prioritas: --dart-define / --dart-define-from-file -> asset .env -> placeholder default.
  static String get supabaseUrl {
    if (_envDefineUrl != _defaultUrl && _envDefineUrl.trim().isNotEmpty) {
      return _envDefineUrl.trim();
    }
    if (_runtimeUrl != null && _runtimeUrl!.trim().isNotEmpty) {
      return _runtimeUrl!.trim();
    }
    return _defaultUrl;
  }

  /// Project Publishable / Anon API Key dari dashboard Supabase Anda.
  /// Prioritas: --dart-define / --dart-define-from-file -> asset .env -> placeholder default.
  static String get supabaseAnonKey {
    if (_envDefineAnonKey != _defaultAnonKey &&
        _envDefineAnonKey.trim().isNotEmpty) {
      return _envDefineAnonKey.trim();
    }
    if (_runtimeAnonKey != null && _runtimeAnonKey!.trim().isNotEmpty) {
      return _runtimeAnonKey!.trim();
    }
    return _defaultAnonKey;
  }

  /// Telegram Bot API Token untuk pengiriman notifikasi pengingat otomatis
  static String get telegramBotToken {
    if (_envDefineTelegramBotToken.trim().isNotEmpty) {
      return _envDefineTelegramBotToken.trim();
    }
    if (_runtimeTelegramBotToken != null &&
        _runtimeTelegramBotToken!.trim().isNotEmpty) {
      return _runtimeTelegramBotToken!.trim();
    }
    return '';
  }

  /// Memuat konfigurasi dari asset `.env` saat runtime jika belum disuplai via `--dart-define`.
  static Future<void> loadFromAssetIfNeeded({
    Future<String> Function(String key)? assetLoader,
  }) async {
    final bool hasCompileTimeSupabase = isValidConfig(
      _envDefineUrl,
      _envDefineAnonKey,
    );
    final bool hasCompileTimeTelegram = isValidTelegramToken(
      _envDefineTelegramBotToken,
    );
    if (hasCompileTimeSupabase && hasCompileTimeTelegram) {
      return;
    }

    try {
      final loader = assetLoader ?? rootBundle.loadString;
      final content = await loader('.env');
      final parsed = parseDotEnv(content);
      _runtimeUrl = parsed['SUPABASE_URL'];
      _runtimeAnonKey = parsed['SUPABASE_ANON_KEY'];
      _runtimeTelegramBotToken = parsed['TELEGRAM_BOT_TOKEN'];
    } catch (_) {
      // Aman jika asset .env tidak ditemukan (misalnya saat unit test atau CI minimal)
    }
  }

  /// Mem-parsing isi file `.env` sederhana menjadi pasangan key-value.
  @visibleForTesting
  static Map<String, String> parseDotEnv(String content) {
    final result = <String, String>{};
    for (final rawLine in content.split(RegExp(r'\r?\n'))) {
      var line = rawLine.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      if (line.startsWith('export ')) {
        line = line.substring(7).trim();
      }
      final separatorIndex = line.indexOf('=');
      if (separatorIndex <= 0) continue;

      final key = line.substring(0, separatorIndex).trim();
      var value = line.substring(separatorIndex + 1).trim();
      if (value.length >= 2 &&
          ((value.startsWith('"') && value.endsWith('"')) ||
              (value.startsWith("'") && value.endsWith("'")))) {
        value = value.substring(1, value.length - 1).trim();
      }
      if (key.isNotEmpty) {
        result[key] = value;
      }
    }
    return result;
  }

  /// Mereset cache runtime `.env` khusus untuk kebutuhan unit test.
  @visibleForTesting
  static void resetRuntimeEnvForTest() {
    _runtimeUrl = null;
    _runtimeAnonKey = null;
    _runtimeTelegramBotToken = null;
  }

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
    final trimmedUrl = url.trim();
    final trimmedKey = anonKey.trim();
    final uri = Uri.tryParse(trimmedUrl);
    return trimmedUrl.isNotEmpty &&
        trimmedKey.isNotEmpty &&
        !trimmedUrl.contains(_defaultUrl) &&
        !trimmedUrl.contains('your-project-id.supabase.co') &&
        !trimmedKey.contains(_defaultAnonKey) &&
        uri != null &&
        uri.hasScheme &&
        uri.host.isNotEmpty;
  }
}
