import 'dart:convert';
import 'package:http/http.dart' as http;

import '../constants/supabase_constants.dart';
import '../../features/receipts/domain/receipt.dart';
import 'app_logger.dart';

/// Status hasil pengiriman notifikasi Telegram
enum TelegramSendStatus {
  success,
  noToken,
  userNotStarted,
  chatNotFound,
  invalidToken,
  networkError,
  error,
}

/// Hasil eksekusi pengiriman pesan otomatis ke Telegram API
class TelegramSendResult {
  final TelegramSendStatus status;
  final String message;
  final int? statusCode;

  const TelegramSendResult({
    required this.status,
    required this.message,
    this.statusCode,
  });

  bool get isSuccess => status == TelegramSendStatus.success;
}

/// Layanan komunikasi langsung dengan Telegram Bot API
class TelegramService {
  TelegramService._();

  static http.Client client = http.Client();

  /// Escape karakter khusus Telegram Markdown agar nama produk/toko tidak memicu HTTP 400
  static String escapeMarkdown(String input) {
    return input.replaceAllMapped(
      RegExp(r'([_*`\[])'),
      (match) => '\\${match.group(1)}',
    );
  }

  /// Menghasilkan format pesan pengingat garansi rapi untuk Telegram (Markdown)
  static String formatWarrantyReminderMessage({
    required Receipt receipt,
    required String userName,
  }) {
    final expiredDate = receipt.expirationDate;
    final daysLeft = receipt.remainingDays;
    final formattedBuyDate = Receipt.formatIndonesianDate(receipt.purchaseDate);
    final formattedExpDate = Receipt.formatIndonesianDate(expiredDate);
    final safeUserName = escapeMarkdown(userName);
    final safeProductName = escapeMarkdown(receipt.productName);
    final safeStoreName = escapeMarkdown(receipt.storeName);

    String statusText;
    if (daysLeft < 0) {
      statusText = '❌ KEDALUWARSA (Telah berakhir ${-daysLeft} hari lalu)';
    } else if (daysLeft <= 30) {
      statusText = '⚠️ SEGERA BERAKHIR ($daysLeft hari lagi tersisa!)';
    } else {
      statusText = '✅ AKTIF ($daysLeft hari lagi tersisa)';
    }

    return '''
🔔 *PENGINGAT MASA GARANSI SIMPANNOTA*

Halo *$safeUserName*,
Berikut adalah pengingat otomatis status masa garansi barang Anda:

📦 *Barang:* $safeProductName
🏪 *Toko:* $safeStoreName
🏷️ *Kategori:* ${receipt.category.label}
📅 *Tanggal Beli:* $formattedBuyDate
⏳ *Durasi Garansi:* ${receipt.warrantyDurationLabel}
🛑 *Jatuh Tempo:* $formattedExpDate
📊 *Status Garansi:* $statusText

_Pesan ini dikirimkan otomatis oleh sistem SimpanNota langsung ke akun Telegram Anda._'''
        .trim();
  }

  /// Sensor ID Chat atau Token untuk pencatatan log yang aman (redaction)
  static String maskSensitiveData(String data) {
    if (data.length <= 4) return '****';
    return '${data.substring(0, 2)}***${data.substring(data.length - 2)}';
  }

  /// Menguji konektivitas bot ke Telegram Chat ID pengguna (Issue 3)
  static Future<TelegramSendResult> testBotConnection({
    required String chatId,
    String? botToken,
  }) async {
    return sendAutomatedMessage(
      chatId: chatId,
      message: '🔄 *Tes Koneksi Bot SimpanNota Berhasil!*\n\n'
          'Akun Telegram Anda telah berhasil terhubung dengan aplikasi SimpanNota. '
          'Anda akan menerima pengingat otomatis saat masa garansi barang Anda mendekati batas waktu.',
      botToken: botToken,
    );
  }

  /// Mengirim pesan secara otomatis melalui Telegram Bot API
  static Future<TelegramSendResult> sendAutomatedMessage({
    required String chatId,
    required String message,
    String? botToken,
  }) async {
    final token = (botToken != null && botToken.trim().isNotEmpty)
        ? botToken.trim()
        : SupabaseConstants.telegramBotToken.trim();

    if (token.isEmpty) {
      AppLogger.warning('TELEGRAM', 'Telegram Bot Token belum dikonfigurasi.');
      return const TelegramSendResult(
        status: TelegramSendStatus.noToken,
        message: 'Bot Token belum dikonfigurasi. Silakan masukkan Bot Token.',
      );
    }

    final trimmedChatId = chatId.trim();
    if (trimmedChatId.isEmpty) {
      AppLogger.warning('TELEGRAM', 'Chat ID Telegram kosong.');
      return const TelegramSendResult(
        status: TelegramSendStatus.chatNotFound,
        message: 'Telegram Chat ID kosong. Silakan atur Chat ID di profil.',
      );
    }

    if (message.trim().isEmpty) {
      AppLogger.warning('TELEGRAM', 'Isi pesan pengingat Telegram kosong.');
      return const TelegramSendResult(
        status: TelegramSendStatus.error,
        message: 'Isi pesan pengingat tidak boleh kosong.',
      );
    }

    final url = Uri.parse('https://api.telegram.org/bot$token/sendMessage');

    try {
      AppLogger.info('TELEGRAM', 'Mengirim pesan otomatis ke Telegram Chat ID: $trimmedChatId');

      final response = await client.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'chat_id': trimmedChatId,
          'text': message,
          'parse_mode': 'Markdown',
        }),
      );

      final statusCode = response.statusCode;
      final body = response.body;

      if (statusCode == 200) {
        AppLogger.info('TELEGRAM', 'Pesan pengingat berhasil terkirim ke Telegram ($trimmedChatId)');
        return const TelegramSendResult(
          status: TelegramSendStatus.success,
          message: 'Pesan pengingat berhasil dikirim langsung ke Telegram Anda!',
          statusCode: 200,
        );
      }

      AppLogger.warning('TELEGRAM', 'Gagal mengirim pesan Telegram ($statusCode): $body');

      if (statusCode == 403) {
        return const TelegramSendResult(
          status: TelegramSendStatus.userNotStarted,
          message:
              'Bot belum dapat mengirim pesan. Silakan buka bot Anda di Telegram dan ketuk "Mulai / Start" sekali, lalu coba lagi.',
          statusCode: 403,
        );
      } else if (statusCode == 400) {
        return TelegramSendResult(
          status: TelegramSendStatus.chatNotFound,
          message: 'Chat ID "$trimmedChatId" tidak ditemukan atau belum pernah berinteraksi dengan bot.',
          statusCode: 400,
        );
      } else if (statusCode == 401) {
        return const TelegramSendResult(
          status: TelegramSendStatus.invalidToken,
          message: 'Bot Token tidak valid. Periksa kembali token dari @BotFather.',
          statusCode: 401,
        );
      } else {
        return TelegramSendResult(
          status: TelegramSendStatus.error,
          message: 'Telegram API Error ($statusCode): $body',
          statusCode: statusCode,
        );
      }
    } catch (e, stack) {
      AppLogger.error('TELEGRAM', 'Kesalahan jaringan saat mengirim pesan Telegram: $e', e, stack);
      return TelegramSendResult(
        status: TelegramSendStatus.networkError,
        message: 'Gagal terhubung ke Telegram Bot API: $e',
      );
    }
  }
}
