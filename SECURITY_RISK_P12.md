# 🛡️ Identifikasi Risiko & Mitigasi Keamanan — Tugas Pertemuan 12 (`01 · Identifikasi risiko`)

Dokumen ini disusun berdasarkan audit keamanan langsung terhadap kode sumber **SimpanNota** pada tiga area risiko utama: **Log**, **Penyimpanan Sensitif**, dan **Izin Perangkat**.

---

## 1. Jawaban Utama Siap Salin untuk Form P12 (`01 · Identifikasi risiko`)

> **Pilihan Kategori:** **Log**

* **Fitur:**  
  Sistem Runtime Logging (`AppLogger`) dan layar diagnostik `SystemLogScreen` (termasuk tombol *Copy Logs*) pada menu Profil.

* **Pemicu:**  
  Terjadi *exception* atau kegagalan jaringan saat autentikasi (`auth_screen.dart`), pembaruan profil (`telegram_chat_id`), atau sinkronisasi nota ke Supabase yang menulis pesan error mentah (*raw exception* & *stack trace*) ke database SQLite lokal (`system_logs`) dan clipboard saat disalin.

* **Data atau Akses yang Terpapar:**  
  Informasi sensitif dan identitas pengguna yang ikut terbawa di dalam pesan error/URL—seperti alamat email, `user_id` (UUID Supabase), `telegram_chat_id`, serta detail endpoint API—yang dapat terbaca pihak tidak berwenang jika perangkat diakses orang lain atau saat log dibagikan.

---

## 2. Rincian Temuan Audit Kode (Kategori Utama: Log)

Hasil penelusuran pada berkas `lib/core/services/app_logger.dart`, `lib/features/profile/presentation/screens/system_log_screen.dart`, `lib/core/local/database_helper.dart`, `lib/features/auth/presentation/screens/auth_screen.dart`, dan `lib/core/services/telegram_service.dart` sebelum mitigasi:

1. **Cakupan Sanitasi `AppLogger` Terbatas:**  
   Method `AppLogger.sanitize` sebelumnya hanya menyaring pola `key=value` untuk kata kunci `password`, `token`, `secret`, `apiKey`, `anonKey`, dan `key`. Pola identitas dan kredensial lain—seperti alamat email (`auth_screen.dart` baris 707), UUID `user_id` (`auth_screen.dart` baris 714), `telegram_chat_id` (`telegram_service.dart` baris 130 & 146), token JWT (`eyJ...`), header `Bearer`, serta `stackTrace` mentah (`app_logger.dart` baris 141)—masih tersimpan dalam bentuk teks terbuka (*plaintext*).
2. **Persistensi Lokal di SQLite (`system_logs`):**  
   `DatabaseHelper.insertSystemLog` menyimpan hingga 500 entri log secara persisten pada tabel `system_logs` di `receipts.db` dalam bentuk teks polos.
3. **Ekspor ke Clipboard tanpa Peringatan Keamanan (`SystemLogScreen`):**  
   Tombol **Copy Logs** (`_copyAllLogs` dan salin entri tunggal di `_showLogDetail`) langsung menyalin seluruh isi log ke clipboard sistem (yang dapat diakses aplikasi lain di perangkat atau ditempel ke chat/forum) tanpa sanitasi ulang dan tanpa banner peringatan keamanan bagi pengguna.

---

## 3. Opsi Pembanding Singkat (Kategori Lainnya)

Sebagai perbandingan menyeluruh hasil audit repositori SimpanNota, berikut dua area risiko lain yang turut diaudit:

### Opsi Pembanding A — **Penyimpanan Sensitif**
* **Komponen Diaudit:** `.env`, `lib/core/constants/supabase_constants.dart`, dan `lib/core/local/database_helper.dart` (`receipts.db`).
* **Fitur:**  
  Konfigurasi kredensial backend (`SupabaseConstants`) serta penyimpanan offline lokal SQLite (`DatabaseHelper`) untuk arsip nota, path foto garansi, dan log sistem.
* **Pemicu:**  
  Aplikasi menyimpan `supabaseUrl` dan `supabaseAnonKey` (`sb_publishable_...`) sebagai konstanta statis di dalam kode Dart (`supabase_constants.dart`) serta menyimpan tabel `receipts` dan `system_logs` di `receipts.db` tanpa enkripsi database (SQLCipher).
* **Data atau Akses yang Terpapar:**  
  URL proyek Supabase, *anon/publishable key* aplikasi yang dapat diekstrak melalui *reverse engineering* APK, serta seluruh metadata pembelian barang/nota dan path berkas lokal jika perangkat berstatus *rooted* atau cadangan (*backup*) APK/DB diakses pihak tidak berwenang.

### Opsi Pembanding B — **Izin Perangkat**
* **Komponen Diaudit:** `android/app/src/main/AndroidManifest.xml`, `lib/features/receipts/presentation/screens/add_receipt_screen.dart`, dan `lib/features/receipts/presentation/widgets/location_search_sheet.dart`.
* **Fitur:**  
  Pengambilan foto nota/kartu garansi (`ImagePicker` dengan izin `CAMERA`) dan deteksi lokasi toko otomatis (`Geolocator` dengan izin `ACCESS_FINE_LOCATION` / `ACCESS_COARSE_LOCATION`).
* **Pemicu:**  
  Pengguna menekan tombol **"Gunakan Lokasi GPS"** pada `LocationSearchSheet` atau mengambil foto struk pada `AddReceiptScreen`, yang memicu pengambilan koordinat GPS akurasi tinggi (`LocationAccuracy.high`) dan pengiriman permintaan *reverse geocoding* ke layanan pihak ketiga (`nominatim.openstreetmap.org`) maupun izin penuh `CAMERA` dan `USE_BIOMETRIC`.
* **Data atau Akses yang Terpapar:**  
  Koordinat geolokasi presisi pengguna (`latitude` & `longitude`) yang dikirim ke API eksternal OpenStreetMap Nominatim, alamat fisik toko yang tersimpan di catatan nota, serta akses perangkat keras kamera dan foto di penyimpanan perangkat.

---

## 4. Rencana Mitigasi Risiko yang Diterapkan (Fokus: Log)

| No | Risiko Teridentifikasi | Langkah Mitigasi Teknis | Berkas Terdampak |
|:---:|:---|:---|:---|
| **1** | Email pengguna tercatat polos di log autentikasi (`Mencoba login email: ...`) | Terapkan masking otomatis pada pola email dengan menyisakan maks. 2 karakter awal lokal dan domain (contoh: `di***@gmail.com`). | `lib/core/services/app_logger.dart` |
| **2** | `user_id` (UUID Supabase) & `telegram_chat_id` tersimpan polos di buffer & SQLite `system_logs` | Terapkan masking UUID (menyamarkan segmen tengah dengan `****`) dan masking `telegram_chat_id` dengan menyisakan 3 digit terakhir (contoh: `***571`). | `lib/core/services/app_logger.dart` |
| **3** | Token Bearer, JWT (`eyJ...`), API Key (`sb_...`), Bot Token Telegram, dan `stackTrace` terbawa di error jaringan | Perluas `sanitizeSensitiveData` untuk mendeteksi dan mengganti pola Bearer, JWT, Telegram bot token (`bot<id>:<secret>`), `sb_publishable_`/`sb_secret_`, serta membersihkan `message`, `error`, dan `stackTrace` sebelum masuk memori/SQLite. | `lib/core/services/app_logger.dart` |
| **4** | Pengguna menyalin log mentah ke clipboard dan membagikannya ke sembarang pihak | Jalankan ulang `AppLogger.sanitizeSensitiveData()` pada fungsi `exportLogsAsText()` dan aksi *Copy Logs* (baik seluruh log maupun entri tunggal), serta tampilkan banner peringatan keamanan di `SystemLogScreen`. | `lib/core/services/app_logger.dart`, `lib/features/profile/presentation/screens/system_log_screen.dart` |
| **5** | Tidak adanya pengujian regresi otomatis untuk kebocoran PII/rahasia di log | Tambahkan unit test & widget test khusus di `test/security_hardening_test.dart` untuk memverifikasi semua pola masking dan sanitasi ekspor clipboard. | `test/security_hardening_test.dart` |
