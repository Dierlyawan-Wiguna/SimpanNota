# 📘 Panduan Penguji (Reviewer Guide) — Tugas Pertemuan 12
**Topik:** `01 · Identifikasi Risiko & Mitigasi Keamanan`  
**Aplikasi:** SimpanNota  
**Peran:** Senior Mobile Security & Flutter Engineer  
**Status Verifikasi:** ✅ `flutter analyze` (0 Issues) | ✅ `flutter test` (227 Tests Passed)  

---

## 1. Ringkasan Identifikasi Risiko Keamanan (`SECURITY_RISK_P12.md`)

Audit keamanan menyeluruh telah dilakukan terhadap tiga area utama pada kode **SimpanNota**, dengan rincian lengkap terdokumentasi di [SECURITY_RISK_P12.md](SECURITY_RISK_P12.md):

1. **Log (Pilihan Utama Form P12):**
   - **Berkas Diaudit:** `lib/core/services/app_logger.dart`, `lib/features/profile/presentation/screens/system_log_screen.dart`, `lib/core/local/database_helper.dart` (tabel `system_logs`), serta pemanggilan `AppLogger` pada `auth_screen.dart` dan `telegram_service.dart`.
   - **Risiko Utama:** Pesan log autentikasi, kegagalan jaringan, dan *stack trace* dapat membawa data sensitif seperti email pengguna, UUID `user_id` Supabase, `telegram_chat_id`, token JWT (`eyJ...`), `Bearer` token, dan kunci API secara terbuka ke buffer memori, tabel SQLite lokal `system_logs`, dan clipboard saat disalin melalui *Copy Logs*.
2. **Penyimpanan Sensitif (Opsi Pembanding A):**
   - **Berkas Diaudit:** `.env`, `lib/core/constants/supabase_constants.dart`, dan `lib/core/local/database_helper.dart` (`receipts.db`).
   - **Temuan:** Konstanta `supabaseUrl` & `supabaseAnonKey` tersimpan statis di kode sumber dan SQLite lokal (`receipts`, `system_logs`) belum terenkripsi (tanpa SQLCipher).
3. **Izin Perangkat (Opsi Pembanding B):**
   - **Berkas Diaudit:** `android/app/src/main/AndroidManifest.xml`, `lib/features/receipts/presentation/screens/add_receipt_screen.dart`, dan `lib/features/receipts/presentation/widgets/location_search_sheet.dart`.
   - **Temuan:** Penggunaan `CAMERA`, `USE_BIOMETRIC`, serta `ACCESS_FINE_LOCATION` / `ACCESS_COARSE_LOCATION` yang mengirim koordinat GPS presisi ke endpoint eksternal OpenStreetMap Nominatim (`nominatim.openstreetmap.org/reverse`).

---

## 2. Implementasi Mitigasi Keamanan pada Kode

### A. Penguatan `AppLogger` ([lib/core/services/app_logger.dart](lib/core/services/app_logger.dart))
Menambahkan method terpusat `AppLogger.sanitizeSensitiveData(String input)` (serta mempertahankan `AppLogger.sanitize` sebagai alias kompatibilitas) yang secara otomatis dijalankan pada `message`, `error`, `stackTrace`, dan `exportLogsAsText()`:

| Jenis Data Sensitif | Contoh Input Mentah | Hasil Setelah Sanitasi |
|:---|:---|:---|
| **Email** | `dierlyawanw@gmail.com` | `di***@gmail.com` |
| **UUID (`user_id`)** | `550e8400-e29b-41d4-a716-446655440000` | `550e****-****-****-****-****0000` |
| **`telegram_chat_id`** | `telegram_chat_id: 1227447571` / `-1001234567890` | `telegram_chat_id: ***571` / `***890` *(sisakan 3 digit akhir)* |
| **Bearer Token** | `Bearer abcdef123456.xyz` | `Bearer [REDACTED]` |
| **JWT (`eyJ...`)** | `eyJhbGciOiJIUzI1NiIs...` | `[JWT_REDACTED]` |
| **Supabase Key** | `sb_publishable__UyBuJM44...` | `[API_KEY_REDACTED]` |
| **Telegram Bot Token** | `https://api.telegram.org/bot123456789:AAH.../sendMessage` | `https://api.telegram.org/bot[REDACTED]/sendMessage` |
| **Key-Value Rahasia** | `password=secret`, `access_token=...`, `apiKey=...` | `password=[REDACTED]`, `access_token=[REDACTED]`, `apiKey=[REDACTED]` |

### B. Penguatan `SystemLogScreen` ([lib/features/profile/presentation/screens/system_log_screen.dart](lib/features/profile/presentation/screens/system_log_screen.dart))
1. **Sanitasi Ulang pada Aksi Copy Logs:**  
   - `_copyAllLogs` menyalin hasil `AppLogger.sanitizeSensitiveData(AppLogger.exportLogsAsText(logs: logs))` ke clipboard.
   - Tombol salin pada detail log tunggal (`_showLogDetail`) juga menyalin `AppLogger.sanitizeSensitiveData(log.toString())`.
2. **Peringatan Keamanan Pengguna:**  
   - Menambahkan banner peringatan privasi pada layar `SystemLogScreen` serta pengingat di SnackBar setelah menyalin agar pengguna tidak membagikan log diagnostik ke sembarang pihak.

---

## 3. Hasil Pengujian Keamanan & Regresi

### A. Unit & Widget Test Keamanan Baru ([test/security_hardening_test.dart](test/security_hardening_test.dart))
Berisi **16 test cases** yang memverifikasi seluruh skenario mitigasi:
- **Email Masking (3 tests):** Format email standar (`di***@gmail.com`), local-part pendek (`ab@` / `x@`), serta beberapa email dalam satu baris.
- **UUID Masking (2 tests):** Masking UUID lowercase/uppercase pada `user_id`.
- **Telegram Chat ID Masking (3 tests):** ID positif (`***571`), ID negatif supergroup (`***890`), dan format pesan operasional `TelegramService`.
- **Token / API Key / Bearer / JWT Masking (5 tests):** Header `Bearer`, JWT `eyJ...`, URL Telegram bot token, Supabase `sb_publishable_`, serta `password`/`access_token`/`apiKey`.
- **End-to-End Logging & Export (2 tests):** Sanitasi `message`, `error`, `stackTrace`, dan `exportLogsAsText`.
- **Widget Test `SystemLogScreen` (1 test):** Verifikasi banner peringatan keamanan tampil dan clipboard menerima teks yang sudah tersanitasi saat tombol **Salin Log** ditekan.

### B. Hasil Verifikasi Menyeluruh
1. **Analisis Statis (`flutter analyze`):**
   ```powershell
   flutter analyze
   ```
   **Output:** `No issues found! (ran in 54.1s)` (Exit Code 0).

2. **Suite Pengujian Lengkap (`flutter test`):**
   ```powershell
   flutter test
   ```
   **Output:** `01:02 +227: All tests passed!` (Seluruh **227 unit & widget test** lulus hijau, termasuk 16 test baru di `test/security_hardening_test.dart` dan 9 test di `test/app_logger_test.dart`).
