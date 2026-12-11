import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/app_logger.dart';

const String kThemeModePrefKey = 'app_theme_mode';

/// Provider SharedPreferences opsional yang diisi saat startup di `main.dart`
/// agar tema awal langsung sinkron sebelum frame pertama dirender.
final sharedPreferencesProvider = Provider<SharedPreferences?>((ref) => null);

class ThemeModeNotifier extends Notifier<ThemeMode> {
  bool _hasManualOverride = false;
  bool _hasRequestedAsyncLoad = false;

  /// Membaca `ThemeMode` tersimpan dari [SharedPreferences].
  static ThemeMode loadThemeMode(SharedPreferences? prefs) {
    final stored = prefs?.getString(kThemeModePrefKey);
    switch (stored) {
      case 'dark':
        return ThemeMode.dark;
      case 'system':
        return ThemeMode.system;
      case 'light':
      default:
        return ThemeMode.light;
    }
  }

  /// Menyimpan `ThemeMode` ke [SharedPreferences] secara aman.
  static Future<void> saveThemeMode(
    ThemeMode mode, {
    SharedPreferences? prefs,
  }) async {
    try {
      final targetPrefs = prefs ?? await SharedPreferences.getInstance();
      await targetPrefs.setString(kThemeModePrefKey, mode.name);
    } catch (e, stack) {
      AppLogger.warning('THEME', 'Gagal menyimpan preferensi tema: $e', e, stack);
    }
  }

  @override
  ThemeMode build() {
    _hasManualOverride = false;
    _hasRequestedAsyncLoad = false;

    final preloadedPrefs = ref.watch(sharedPreferencesProvider);
    if (preloadedPrefs != null) {
      return loadThemeMode(preloadedPrefs);
    }

    _loadSavedThemeAsync();
    return ThemeMode.light;
  }

  Future<void> _loadSavedThemeAsync() async {
    if (_hasRequestedAsyncLoad) return;
    _hasRequestedAsyncLoad = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!ref.mounted || _hasManualOverride) return;
      final savedMode = loadThemeMode(prefs);
      if (state != savedMode) {
        state = savedMode;
      }
    } catch (_) {
      // Aman bila berjalan di environment test tanpa SharedPreferences plugin
    }
  }

  Future<void> toggleTheme() {
    final nextMode = state == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    return setTheme(nextMode);
  }

  Future<void> setTheme(ThemeMode mode) async {
    _hasManualOverride = true;
    state = mode;
    final preloadedPrefs = ref.read(sharedPreferencesProvider);
    await saveThemeMode(mode, prefs: preloadedPrefs);
  }
}

final themeModeProvider =
    NotifierProvider<ThemeModeNotifier, ThemeMode>(ThemeModeNotifier.new);
