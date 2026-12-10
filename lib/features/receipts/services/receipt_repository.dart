import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/category.dart';
import '../domain/receipt.dart';
import '../../../../core/local/database_helper.dart';
import '../../../../core/constants/supabase_constants.dart';
import '../../../../core/services/app_logger.dart';

// Provider untuk menginjeksi ReceiptRepository ke layer Notifier/Controller
final receiptRepositoryProvider = Provider<ReceiptRepository>((ref) {
  return ReceiptRepository(DatabaseHelper.instance);
});

class ReceiptRepository {
  final DatabaseHelper _dbHelper;
  final http.Client? _httpClient;
  final SupabaseClient? _customSupabaseClient;

  ReceiptRepository(
    this._dbHelper, {
    Object? client,
    SupabaseClient? supabaseClient,
  })  : _httpClient = client is http.Client ? client : null,
        _customSupabaseClient = supabaseClient;

  SupabaseClient? get _supabase {
    if (_customSupabaseClient != null) return _customSupabaseClient;
    if (SupabaseConstants.isConfigured) {
      try {
        return Supabase.instance.client;
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  /// Mengambil daftar kategori statis
  Future<List<Category>> fetchCategories({
    bool simulateError = false,
    bool simulateEmpty = false,
  }) async {
    await Future.delayed(const Duration(seconds: 1));
    if (simulateError) throw Exception('Gagal mengambil daftar kategori.');
    if (simulateEmpty) return [];
    return Category.values;
  }

  /// Mengunggah foto nota ke Supabase Storage (bucket: 'receipts') jika Supabase aktif
  Future<String> uploadImageIfNeeded(String localPath) async {
    final sb = _supabase;
    if (sb == null) return localPath;
    if (localPath.startsWith('http://') || localPath.startsWith('https://')) {
      return localPath;
    }

    try {
      final file = File(localPath);
      if (!await file.exists()) return localPath;

      final rawExt = p.extension(localPath).toLowerCase();
      final extension = (rawExt.length > 1 && rawExt.length <= 6)
          ? rawExt.substring(1)
          : 'jpg';
      final fileName =
          'receipt_${DateTime.now().millisecondsSinceEpoch}_${localPath.hashCode.abs()}.$extension';

      AppLogger.info('STORAGE', 'Mengunggah gambar ke Supabase bucket receipts: $fileName');
      await sb.storage.from('receipts').upload(
            fileName,
            file,
            fileOptions: const FileOptions(upsert: true),
          );

      final publicUrl = sb.storage.from('receipts').getPublicUrl(fileName);
      return publicUrl;
    } catch (e, stack) {
      AppLogger.warning('STORAGE', 'Gagal upload foto ke Supabase, fallback path lokal: $e', e, stack);
      // Fallback ke path lokal jika upload gagal agar proses simpan data tidak terhambat
      return localPath;
    }
  }

  /// GET: Mengambil daftar nota dari Supabase PostgreSQL (atau fallback SQLite lokal / HTTP Client jika disediakan)
  Future<List<Receipt>> getReceipts() async {
    AppLogger.info('RECEIPT', 'Memuat daftar nota...');
    final httpClient = _httpClient;
    if (httpClient != null) {
      try {
        final response = await httpClient.get(
          Uri.parse('https://jsonplaceholder.typicode.com/posts'),
        );
        if (response.statusCode == 200) {
          final List<dynamic> data = json.decode(response.body);
          return data
              .map((json) => Receipt.fromJson(json as Map<String, dynamic>))
              .toList();
        } else {
          throw Exception(
            'Gagal memuat data dari server (Status: ${response.statusCode})',
          );
        }
      } catch (e) {
        if (e is FormatException) {
          throw Exception('Format JSON rusak: $e');
        }
        rethrow;
      }
    }

    final sb = _supabase;
    if (sb != null) {
      try {
        var query = sb.from('receipts').select();
        final currentUserId = sb.auth.currentUser?.id;
        if (currentUserId != null) {
          query = query.eq('user_id', currentUserId);
        }

        final List<dynamic> data =
            await query.order('purchase_date', ascending: false);
        return data
            .map((json) => Receipt.fromJson(json as Map<String, dynamic>))
            .toList();
      } catch (e, stack) {
        AppLogger.warning(
          'RECEIPT',
          'Gagal memuat nota dari Supabase, fallback ke SQLite lokal: $e',
          e,
          stack,
        );
        // Jika tabel Supabase belum ada atau koneksi bermasalah, fallback ke SQLite
        try {
          return await _dbHelper.getReceipts();
        } catch (dbErr, dbStack) {
          AppLogger.error('RECEIPT', 'Fallback SQLite getReceipts gagal: $dbErr', dbErr, dbStack);
          throw Exception('Gagal memuat data dari Supabase: $e');
        }
      }
    }

    // Fallback SQLite lokal jika Supabase tidak aktif
    try {
      return await _dbHelper.getReceipts();
    } catch (_) {
      return [];
    }
  }

  /// POST: Menyimpan nota baru ke Supabase PostgreSQL (atau fallback SQLite lokal)
  Future<Receipt> saveReceipt({
    required String namaBarang,
    required Category kategori,
    required String namaToko,
    required DateTime tanggalBeli,
    required int durasiGaransiBulan,
    int durasiGaransiHari = 0,
    required String fotoPath,
    String? fotoKartuGaransiPath,
  }) async {
    final trimmedProduct = namaBarang.trim();
    final trimmedStore = namaToko.trim();
    AppLogger.info('RECEIPT', 'Menyimpan nota baru: $trimmedProduct');
    final resolvedImagePath = await uploadImageIfNeeded(fotoPath.trim());
    final resolvedCardPath = fotoKartuGaransiPath != null && fotoKartuGaransiPath.trim().isNotEmpty
        ? await uploadImageIfNeeded(fotoKartuGaransiPath.trim())
        : null;

    final receipt = Receipt(
      productName: trimmedProduct,
      category: kategori,
      storeName: trimmedStore,
      purchaseDate: tanggalBeli,
      warrantyMonths: durasiGaransiBulan,
      warrantyDays: durasiGaransiHari,
      imagePath: resolvedImagePath,
      warrantyCardPath: resolvedCardPath,
    );

    final sb = _supabase;
    if (sb != null) {
      try {
        final currentUserId = sb.auth.currentUser?.id;
        final map = receipt.toSupabaseMap(includeDays: true, includeWarrantyCard: true);
        if (currentUserId != null) {
          map['user_id'] = currentUserId;
        }

        try {
          final response = await sb
              .from('receipts')
              .insert(map)
              .select()
              .single();
          return Receipt.fromJson(response);
        } catch (_) {
          // Fallback jika tabel remote Supabase belum ada kolom warranty_days / warranty_card_path
          final fallbackMap = receipt.toSupabaseMap(includeDays: false, includeWarrantyCard: false);
          if (currentUserId != null) {
            fallbackMap['user_id'] = currentUserId;
          }
          final response = await sb
              .from('receipts')
              .insert(fallbackMap)
              .select()
              .single();
          return Receipt.fromJson(response);
        }
      } catch (e) {
        // Jika Supabase gagal, simpan ke database lokal agar data user tidak hilang
        try {
          return await _dbHelper.insertReceipt(receipt);
        } catch (_) {}
        throw Exception('Gagal menyimpan nota ke Supabase: $e');
      }
    }

    // Fallback ke SQLite lokal
    return await _dbHelper.insertReceipt(receipt);
  }

  /// UPDATE: Mengubah nota di Supabase PostgreSQL (atau fallback SQLite)
  Future<int> updateReceipt({
    required int id,
    required String namaBarang,
    required Category kategori,
    required String namaToko,
    required DateTime tanggalBeli,
    required int durasiGaransiBulan,
    int durasiGaransiHari = 0,
    required String fotoPath,
    String? fotoKartuGaransiPath,
  }) async {
    final trimmedProduct = namaBarang.trim();
    final trimmedStore = namaToko.trim();
    AppLogger.info('RECEIPT', 'Memperbarui nota ID: $id ($trimmedProduct)');
    final resolvedImagePath = await uploadImageIfNeeded(fotoPath.trim());
    final resolvedCardPath = fotoKartuGaransiPath != null && fotoKartuGaransiPath.trim().isNotEmpty
        ? await uploadImageIfNeeded(fotoKartuGaransiPath.trim())
        : null;

    final receipt = Receipt(
      id: id,
      productName: trimmedProduct,
      category: kategori,
      storeName: trimmedStore,
      purchaseDate: tanggalBeli,
      warrantyMonths: durasiGaransiBulan,
      warrantyDays: durasiGaransiHari,
      imagePath: resolvedImagePath,
      warrantyCardPath: resolvedCardPath,
    );

    final sb = _supabase;
    if (sb != null) {
      try {
        final currentUserId = sb.auth.currentUser?.id;
        final map = receipt.toSupabaseMap(includeDays: true, includeWarrantyCard: true);
        if (currentUserId != null) {
          map['user_id'] = currentUserId;
        }

        try {
          await sb
              .from('receipts')
              .update(map)
              .eq('id', id);
          return 1;
        } catch (_) {
          // Fallback jika remote Supabase belum ada kolom warranty_days / warranty_card_path
          final fallbackMap = receipt.toSupabaseMap(includeDays: false, includeWarrantyCard: false);
          if (currentUserId != null) {
            fallbackMap['user_id'] = currentUserId;
          }
          await sb
              .from('receipts')
              .update(fallbackMap)
              .eq('id', id);
          return 1;
        }
      } catch (e, stack) {
        AppLogger.warning(
          'RECEIPT',
          'Gagal memperbarui nota ID $id di Supabase, mencoba fallback SQLite lokal: $e',
          e,
          stack,
        );
        try {
          final updated = await _dbHelper.updateReceipt(receipt);
          if (updated > 0) return updated;
        } catch (_) {}
        throw Exception('Gagal memperbarui nota di Supabase: $e');
      }
    }

    // Fallback ke SQLite
    return await _dbHelper.updateReceipt(receipt);
  }

  /// DELETE: Menghapus nota dari Supabase PostgreSQL (atau fallback SQLite)
  Future<int> deleteReceipt(int id) async {
    AppLogger.info('RECEIPT', 'Menghapus nota ID: $id');
    final sb = _supabase;
    if (sb != null) {
      try {
        await sb.from('receipts').delete().eq('id', id);
        return 1;
      } catch (e, stack) {
        AppLogger.warning(
          'RECEIPT',
          'Gagal menghapus nota ID $id di Supabase, mencoba fallback SQLite lokal: $e',
          e,
          stack,
        );
        try {
          final deleted = await _dbHelper.deleteReceipt(id);
          if (deleted > 0) return deleted;
        } catch (_) {}
        throw Exception('Gagal menghapus nota di Supabase: $e');
      }
    }

    // Fallback ke SQLite
    return await _dbHelper.deleteReceipt(id);
  }
}
