# PANDUAN PENGUJIAN & PROJECT REVIEW (REVIEWER GUIDE - PERTEMUAN 13)
## Aplikasi SimpanNota — Finding Bug, Fixing Bug, Add Small Features & Materi Presentasi Proyek Akhir

Dokumen panduan ini disusun sebagai laporan ringkas dan terverifikasi bagi Dosen Penguji / Reviewer atas pengerjaan **Tugas Pertemuan 13 (Permasalahan 2: Project Review & Presentasi Proyek Akhir)** pada aplikasi **SimpanNota**, yang mencakup:
1. **Audit Kode & Identifikasi 5 Bug / Edge-Case Nyata (`PROJECT_REVIEW_P13.md`)**
2. **Perbaikan Tuntas Seluruh Bug dengan Prinsip *Separation of Concerns* & *DRY***
3. **Penambahan 2 Fitur Kecil (*Small Features*) Tanpa Mengubah Skema Database Supabase**
4. **Ekspansi Unit & Widget Test Otomatis (`test/project_review_p13_test.dart`) hingga 241 Test Hijau**
5. **Penyusunan Materi Lengkap 5 Poin Presentasi Proyek Akhir (`PRESENTASI_PROYEK_AKHIR_P13.md`)**

---

## 📋 Ringkasan Eksekutif & Status Akhir

| Parameter | Status / Nilai | Keterangan |
|:---|:---|:---|
| **Versi Aplikasi** | `1.1.1+4` | Diperbarui di [pubspec.yaml](file:///e:/Project%20SimpanNota/SimpanNota/pubspec.yaml) |
| **Flutter Analyze** | **0 Issues / Bersih (`No issues found!`)** | Terverifikasi bersih tanpa error, warning, maupun lint issue |
| **Flutter Test** | **241 / 241 Tests Passed (`All tests passed!`)** | Termasuk 14 pengujian baru pada [project_review_p13_test.dart](file:///e:/Project%20SimpanNota/SimpanNota/test/project_review_p13_test.dart) |
| **Bug Ditemukan & Diperbaiki** | **5 Bug Terstruktur (`BUG-P13-01` s.d. `BUG-P13-05`)** | Didokumentasikan lengkap di [PROJECT_REVIEW_P13.md](file:///e:/Project%20SimpanNota/SimpanNota/PROJECT_REVIEW_P13.md) |
| **Fitur Kecil Baru** | **2 Fitur UX Siap Pakai** | Ringkasan & Filter Status Garansi (`HomeScreen`) + Salin Ringkasan Garansi (`ReceiptDetailScreen`) |
| **Skema Database Cloud** | **Tetap Kompatibel (Tanpa Migrasi Breaking)** | Tidak ada perubahan tabel/kolom PostgreSQL Supabase |
| **Materi Presentasi** | **Lengkap 5 Poin Wajib** | Tersedia di [PRESENTASI_PROYEK_AKHIR_P13.md](file:///e:/Project%20SimpanNota/SimpanNota/PRESENTASI_PROYEK_AKHIR_P13.md) |

---

## 1. Ringkasan 5 Bug yang Ditemukan & Diperbaiki

Detail akar masalah, langkah reproduksi, dan dampaknya tersedia di [PROJECT_REVIEW_P13.md](file:///e:/Project%20SimpanNota/SimpanNota/PROJECT_REVIEW_P13.md). Berikut rekapitulasi perbaikan yang telah diterapkan pada kode:

| ID Bug | Masalah yang Ditemukan | Perbaikan yang Diimplementasikan | Berkas Terkait |
|:---:|:---|:---|:---|
| **BUG-P13-01** | Pencarian di beranda belum memakai `TextEditingController` tersinkronisasi, belum ada tombol hapus cepat (`clear`), dan `searchQuery` belum di-`.trim()`. | Mengubah `HomeScreen` menjadi `ConsumerStatefulWidget` dengan `_searchController`, tombol `Icons.clear_rounded`, tombol **Reset Filter** saat hasil kosong, serta `.trim()` di `filteredReceiptListProvider`. | [home_screen.dart](file:///e:/Project%20SimpanNota/SimpanNota/lib/features/receipts/presentation/screens/home_screen.dart), [receipt_list_notifier.dart](file:///e:/Project%20SimpanNota/SimpanNota/lib/features/receipts/presentation/controllers/receipt_list_notifier.dart) |
| **BUG-P13-02** | `Dismissible` berisiko key duplikat jika `id == null` tanpa `confirmDismiss`, dan `deleteReceipt` bertipe `Future<void>` sehingga SnackBar sukses palsu muncul meski hapus gagal. | Menambahkan key komposit aman pada `Dismissible`, `confirmDismiss` berbasis hasil `Future<bool> deleteReceipt(int id)`, serta umpan balik SnackBar sukses/gagal yang akurat. | [home_screen.dart](file:///e:/Project%20SimpanNota/SimpanNota/lib/features/receipts/presentation/screens/home_screen.dart), [receipt_list_notifier.dart](file:///e:/Project%20SimpanNota/SimpanNota/lib/features/receipts/presentation/controllers/receipt_list_notifier.dart) |
| **BUG-P13-03** | Foto struk lokal yang hilang hanya menampilkan ikon `broken_image` generik, dan `Gal.putImage` gagal pada URL remote (`http/https`) atau berkas lokal yang hilang. | Menambahkan pengecekan `File(...).existsSync()`, widget `_buildMissingImagePlaceholder` yang informatif, pencatatan `AppLogger.warning`, serta dukungan unduh temp-file HTTP pada `ReceiptDetailScreen`. | [receipt_detail_screen.dart](file:///e:/Project%20SimpanNota/SimpanNota/lib/features/receipts/presentation/screens/receipt_detail_screen.dart) |
| **BUG-P13-04** | Input durasi campuran negatif (misal `1` bulan `-45` hari) atau `purchaseDate` masa depan lolos validasi sehingga menghasilkan tanggal kedaluwarsa sebelum tanggal beli. | Menambahkan `InputValidator.validateWarrantyInput(...)` dan pengecekan di `AddReceiptNotifier.submitReceipt`, plus guard `if (!ref.mounted) return;` pada `fetchCategories`. | [input_validator.dart](file:///e:/Project%20SimpanNota/SimpanNota/lib/core/utils/input_validator.dart), [add_receipt_notifier.dart](file:///e:/Project%20SimpanNota/SimpanNota/lib/features/receipts/presentation/controllers/add_receipt_notifier.dart) |
| **BUG-P13-05** | `updateReceipt`, `deleteReceipt`, dan `getReceipts` kurang tangguh melakukan fallback SQLite & logging saat offline; `TelegramService.sendAutomatedMessage` mengirim pesan kosong ke API. | Menambahkan fallback ke `_dbHelper` dan `AppLogger.warning`/`error` di `ReceiptRepository`, serta validasi dini `message.trim().isEmpty` di `TelegramService`. | [receipt_repository.dart](file:///e:/Project%20SimpanNota/SimpanNota/lib/features/receipts/services/receipt_repository.dart), [telegram_service.dart](file:///e:/Project%20SimpanNota/SimpanNota/lib/core/services/telegram_service.dart) |

---

## 2. Dua Fitur Kecil (*Add Small Features*)

### A. Kartu Ringkasan Garansi & Filter Status di Beranda (`HomeScreen`)
* **State & Kalkulasi Terpisah (Clean Architecture):**
  * Ditambahkan model immutable `WarrantySummary` serta `warrantySummaryProvider` dan `WarrantyStatusFilterNotifier` (`selectedStatusFilterProvider`) pada [receipt_list_notifier.dart](file:///e:/Project%20SimpanNota/SimpanNota/lib/features/receipts/presentation/controllers/receipt_list_notifier.dart).
  * Menghitung jumlah **Total Nota**, **Aktif** (`> 30` hari), **Segera Habis** (`0..30` hari), dan **Kedaluwarsa** (`< 0` hari) secara konsisten.
* **Integrasi UI di [home_screen.dart](file:///e:/Project%20SimpanNota/SimpanNota/lib/features/receipts/presentation/screens/home_screen.dart):**
  * **Kartu Ringkasan Garansi** interaktif (mengetuk kotak statistik langsung mengganti filter status aktif).
  * Deretan chip **Filter Status Garansi** horizontal (`Semua`, `Aktif`, `Segera Habis`, `Kedaluwarsa`) yang bekerja serempak bersama filter **Kategori** dan **Pencarian Teks**, lengkap dengan label aksesibilitas `Semantics`.

### B. Tombol "Salin Ringkasan Garansi" di Detail Nota (`ReceiptDetailScreen`)
* **Formatter Domain Reuseable (*DRY*):**
  * Ditambahkan method `Receipt.formatIndonesianDate(DateTime)` dan `Receipt.toWarrantySummaryText({DateTime? referenceDate})` pada [receipt.dart](file:///e:/Project%20SimpanNota/SimpanNota/lib/features/receipts/domain/receipt.dart) yang memformat ringkasan teks siap tempel (*Nama Produk, Toko, Kategori, Tanggal Beli, Durasi Garansi, Tanggal Kedaluwarsa, Status Garansi, Sisa Hari*, dan *Lokasi Toko*) tanpa bergantung inisialisasi locale eksternal.
* **Aksi UI di [receipt_detail_screen.dart](file:///e:/Project%20SimpanNota/SimpanNota/lib/features/receipts/presentation/screens/receipt_detail_screen.dart):**
  * Tombol **"Salin Ringkasan Garansi"** (`OutlinedButton.icon`) menyalin output ke `Clipboard` sistem dan menampilkan konfirmasi `AppSnackBar.showSuccess`.

---

## 3. Materi Presentasi Proyek Akhir (`PRESENTASI_PROYEK_AKHIR_P13.md`)

Seluruh naskah dan kerangka slide untuk **5 Poin Wajib Presentasi Proyek Akhir** telah disusun di [PRESENTASI_PROYEK_AKHIR_P13.md](file:///e:/Project%20SimpanNota/SimpanNota/PRESENTASI_PROYEK_AKHIR_P13.md):
1. **Slide 1 — Masalah dan Pengguna Sasaran:** Nota kertas termal mudah pudar, kesulitan klaim garansi, sasaran mahasiswa/pekerja/rumah tangga.
2. **Slide 2 — Fitur yang Selesai (Target Awal vs Hasil Akhir):** Matriks perbandingan lengkap dari autentikasi, hybrid SQLite+Supabase, Telegram Bot H-30/H-7, hingga fitur P13.
3. **Slide 3 — Arsitektur Aplikasi End-to-End:** Satu diagram alur lengkap (tersedia versi **Mermaid** dan **ASCII**) dari Flutter UI -> Riverpod -> Repository/SQLite -> Supabase & Telegram Bot API.
4. **Slide 4 — Demo Langsung (Skenario Sukses & Kondisi Gagal):** Skenario tambah nota, ringkasan & salin info garansi, pengingat Telegram sukses, serta demonstrasi penanganan gagal yang aman (*input durasi invalid, koneksi offline/file hilang, log sensitif tetap termasking*).
5. **Slide 5 — Pengujian & UAT:** Hasil pengujian otomatis (`241` tests hijau, `0` analyzer issues) serta hasil *User Acceptance Testing* (UAT) dan dampaknya terhadap peningkatan kualitas UI, privasi log, dan keandalan offline.

---

## 4. Panduan Verifikasi Cepat bagi Reviewer

Jalankan perintah berikut di terminal pada direktori root proyek:

### 1. Analisis Kode Statis
```bash
flutter analyze
```
*Output terverifikasi:* `No issues found!`

### 2. Eksekusi Seluruh Unit & Widget Test
```bash
flutter test --reporter expanded
```
*Output terverifikasi:* `+241: All tests passed!`

### 3. Eksekusi Pengujian Khusus Pertemuan 13
```bash
flutter test test/project_review_p13_test.dart
```
*Cakupan:* 14 skenario pengujian (validasi garansi campuran negatif & tanggal masa depan, trim pencarian, filter gabungan kategori + status, perhitungan `WarrantySummary`, `Future<bool> deleteReceipt`, penolakan pesan kosong `TelegramService`, format `toWarrantySummaryText`, serta widget test `HomeScreen` dan `ReceiptDetailScreen`).
