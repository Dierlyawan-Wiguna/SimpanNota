import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/constants/supabase_constants.dart';
import '../../../../core/services/app_logger.dart';
import '../domain/user_profile.dart';

/// Provider Riverpod untuk dependency injection ProfileRepository
final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  return ProfileRepository();
});

/// Repository layanan profil pengguna.
/// Menangani seluruh komunikasi data dan autentikasi dengan Supabase (Separation of Concerns).
class ProfileRepository {
  final SupabaseClient? _customClient;

  ProfileRepository({SupabaseClient? supabaseClient})
      : _customClient = supabaseClient;

  SupabaseClient? get _supabase {
    if (_customClient != null) return _customClient;
    if (SupabaseConstants.isConfigured) {
      try {
        return Supabase.instance.client;
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  /// Mengecek apakah sesi autentikasi Supabase aktif (bukan mode tamu/offline)
  bool get isSessionActive {
    final sb = _supabase;
    return sb != null && sb.auth.currentUser != null;
  }

  /// Mengambil profil pengguna saat ini
  UserProfile getCurrentProfile() {
    final sb = _supabase;
    if (sb == null) return UserProfile.guest();
    final user = sb.auth.currentUser;
    if (user == null) return UserProfile.guest();
    return UserProfile.fromSupabaseUser(user);
  }

  /// Mengambil profil pengguna secara asynchronous termasuk tabel profiles (jika ada)
  Future<UserProfile> fetchProfile() async {
    final sb = _supabase;
    if (sb == null) return getCurrentProfile();
    final user = sb.auth.currentUser;
    if (user == null) return UserProfile.guest();

    try {
      final data = await sb.from('profiles').select().eq('id', user.id).maybeSingle();
      if (data != null) {
        final profile = UserProfile.fromSupabaseUser(user);
        return profile.copyWith(
          displayName: data['name']?.toString() ?? profile.displayName,
          phone: data['phone']?.toString() ?? profile.phone,
          telegramChatId: data['telegram_chat_id']?.toString() ?? profile.telegramChatId,
          avatarUrl: data['avatar_url']?.toString() ?? profile.avatarUrl,
        );
      }
    } catch (e, stack) {
      AppLogger.warning('PROFILE', 'Gagal mengambil tabel profiles dari Supabase: $e', e, stack);
    }

    return UserProfile.fromSupabaseUser(user);
  }

  /// Memperbarui nama, nomor telepon, dan Telegram Chat ID & Bot Token pada metadata akun Supabase & tabel profiles
  Future<void> updateProfile({
    required String displayName,
    String? phone,
    String? telegramChatId,
    String? telegramBotToken,
  }) async {
    final sb = _supabase;
    if (sb == null) return;
    final user = sb.auth.currentUser;
    if (user == null) return;

    AppLogger.info(
      'PROFILE',
      'Memperbarui profil pengguna (hasTelegram: ${telegramChatId != null && telegramChatId.trim().isNotEmpty}).',
    );

    final updatedData = Map<String, dynamic>.from(user.userMetadata ?? {});
    updatedData['full_name'] = displayName.trim();
    if (phone != null && phone.isNotEmpty) {
      updatedData['phone'] = phone;
    } else {
      updatedData.remove('phone');
    }

    if (telegramChatId != null && telegramChatId.trim().isNotEmpty) {
      updatedData['telegram_chat_id'] = telegramChatId.trim();
    } else {
      updatedData.remove('telegram_chat_id');
    }

    if (telegramBotToken != null && telegramBotToken.trim().isNotEmpty) {
      updatedData['telegram_bot_token'] = telegramBotToken.trim();
    } else if (telegramBotToken != null && telegramBotToken.trim().isEmpty) {
      updatedData.remove('telegram_bot_token');
    }

    await sb.auth.updateUser(
      UserAttributes(data: updatedData),
    );

    // Sinkronisasi ke tabel database profiles
    try {
      final Map<String, dynamic> upsertData = {
        'id': user.id,
        'name': displayName.trim(),
        'phone': phone,
        'telegram_chat_id': (telegramChatId != null && telegramChatId.trim().isNotEmpty)
            ? telegramChatId.trim()
            : null,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      };
      await sb.from('profiles').upsert(upsertData);
    } catch (e, stack) {
      AppLogger.warning('PROFILE', 'Gagal sinkronisasi tabel profiles di Supabase: $e', e, stack);
    }
  }

  /// Memperbarui atau menghapus URL foto avatar profil pada metadata Supabase & tabel profiles
  Future<void> updateAvatar(String? avatarPath) async {
    final sb = _supabase;
    if (sb == null) return;
    final user = sb.auth.currentUser;
    if (user == null) return;

    AppLogger.info('PROFILE', 'Memperbarui avatar profil pengguna.');
    final updatedData = Map<String, dynamic>.from(user.userMetadata ?? {});
    if (avatarPath != null && avatarPath.isNotEmpty) {
      updatedData['avatar_url'] = avatarPath;
    } else {
      updatedData.remove('avatar_url');
    }

    await sb.auth.updateUser(
      UserAttributes(data: updatedData),
    );

    try {
      await sb.from('profiles').upsert({
        'id': user.id,
        'avatar_url': (avatarPath != null && avatarPath.isNotEmpty) ? avatarPath : null,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
    } catch (e, stack) {
      AppLogger.warning('PROFILE', 'Gagal menyinkronkan avatar ke tabel profiles: $e', e, stack);
    }
  }

  /// Mengubah kata sandi pengguna
  Future<void> changePassword(String newPassword) async {
    final sb = _supabase;
    if (sb == null) return;

    AppLogger.info('PROFILE', 'Meminta perubahan kata sandi akun pengguna.');
    await sb.auth.updateUser(
      UserAttributes(password: newPassword),
    );
  }

  /// Keluar dari sesi akun saat ini (selalu bersihkan sesi lokal walau offline)
  Future<void> signOut() async {
    AppLogger.info('AUTH', 'Melakukan sign-out akun pengguna.');
    final sb = _supabase;
    if (sb != null) {
      try {
        await sb.auth.signOut();
      } catch (e, stack) {
        AppLogger.warning(
          'AUTH',
          'Sign-out global gagal, membersihkan sesi lokal: $e',
          e,
          stack,
        );
        await sb.auth.signOut(scope: SignOutScope.local);
      }
    }
  }
}

