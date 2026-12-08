# 🎤 Materi Lengkap Presentasi Proyek Akhir — **SimpanNota**
**Pertemuan 13 · Smart Receipt & Warranty Tracker**  
**Versi Aplikasi:** `1.1.1+4` (Production Ready)

Dokumen ini memuat naskah materi presentasi dan kerangka slide siap pakai untuk **5 Poin Wajib Presentasi Proyek Akhir**.

---

## Slide 1 · Masalah dan Pengguna Sasaran

### 1. Masalah Nyata yang Dihadapi
* **Nota Belanja Mudah Pudar & Hilang:** Struk belanja fisik dari kasir maupun toko elektronik umumnya dicetak di atas **kertas termal** (*thermal paper*) yang tintanya memudar dalam 1–3 bulan, robek, atau terselip di dompet/laci.
* **Klaim Garansi Gagal karena Bukti Tidak Ada:** Pusat servis resmi (*service center*) dan layanan garansi distributor mewajibkan bukti pembelian fisik/foto nota dan kartu garansi. Tanpa nota, hak garansi hangus meski masa garansi masih berlaku.
* **Pengguna Sering Lupa Masa Berlaku Garansi:** Produk elektronik atau perabot memiliki durasi garansi bervariasi (7 hari, 1 bulan, 12 bulan, hingga 24+ bulan). Pengguna baru sadar masa garansi barang habis tepat setelah barang mengalami kerusakan.

### 2. Profil Pengguna Sasaran
1. **Mahasiswa & Pelajar:** Membeli laptop, smartphone, tablet, headset, atau komponen elektronik penunjang kuliah dengan anggaran terbatas sehingga sangat bergantung pada perlindungan garansi.
2. **Pekerja / Profesional Muda:** Membeli perlengkapan kerja (*work-from-home*), gadget, dan aksesoris secara rutin dari *e-commerce* maupun toko ritel fisik.
3. **Keluarga / Rumah Tangga:** Mengelola banyak peralatan elektronik rumah tangga (kulkas, mesin cuci, AC, blender) dan kendaraan dengan masa garansi berbeda-beda yang perlu dilacak secara terpusat.

### 3. Bagaimana **SimpanNota** Menyelesaikannya
* **Digitalisasi Instan:** Foto struk pembelian dan kartu garansi fisik disimpan aman secara digital (lokal & cloud Supabase Storage), lengkap dengan kompresi/validasi berkas (`FileUploadValidator`).
* **Pelacakan Otomatis Status Garansi:** Menghitung sisa hari secara presisi (*date-only midnight normalization*) serta menampilkan statistik ringkas (**Aktif**, **Segera Habis $\le 30$ hari**, dan **Kedaluwarsa**).
* **Pengingat Proaktif Gratis:** Notifikasi lokal perangkat dan **Pengingat Otomatis via Bot Telegram** pada H-30 dan H-7 sebelum masa garansi berakhir, ditambah fitur **Salin Ringkasan Garansi** untuk memudahkan proses klaim ke *Customer Service*.

---

## Slide 2 · Fitur yang Selesai (Target Proyek Awal vs Hasil Akhir)

| Aspek / Modul | Target Proyek Awal (*Proposal*) | Hasil Akhir Terimplementasi (`v1.1.1+4`) | Status |
|:---|:---|:---|:---:|
| **Autentikasi & Keamanan Akses** | Login & Register email dasar | Login Email/Password, **Google OAuth Sign-In** (deep-link callback), serta kunci biometrik/PIN (`local_auth`) | ✅ Selesai (+Ekstra) |
| **Manajemen Nota & Lampiran** | Tambah, edit, hapus nota dengan 1 foto struk | CRUD lengkap dengan **2 lampiran** (Foto Nota + Kartu Garansi Fisik), **pencarian nama/toko**, **filter kategori & status garansi**, **sorting 4 mode**, serta **Kartu Statistik Garansi** di beranda | ✅ Selesai (+Ekstra) |
| **Validasi Berkas & Input Form** | Validasi input dasar tidak kosong | Validasi domain terpusat (`InputValidator`, `ProfileValidator`, `FileUploadValidator` maks. 10 MB / whitelist JPG, PNG, WEBP, HEIC) & perlindungan durasi garansi negatif | ✅ Selesai |
| **Pencarian Lokasi Toko** | Input alamat toko manual | Integrasi **GPS Geolocation** + pencarian alamat cerdas **OpenStreetMap Nominatim** dengan fallback input manual | ✅ Selesai (+Ekstra) |
| **Penyimpanan Data Hybrid** | Database lokal SQLite saja | Arsitektur Hybrid **Offline SQLite (`DatabaseHelper`) + Cloud Supabase (PostgreSQL & Storage)** dengan mekanisme fallback otomatis saat offline | ✅ Selesai (+Ekstra) |
| **Pengingat Masa Garansi** | Notifikasi lokal sederhana di HP | **Notifikasi Lokal Berjadwal** + **Pengingat Otomatis Gratis via Telegram Bot API** (H-30 & H-7 via Supabase Edge Function + `pg_cron`) + tombol kirim manual/otomatis & **Salin Ringkasan Garansi** | ✅ Selesai (+Ekstra) |
| **Diagnostik & Keamanan Log** | Log terminal debug biasa | **Runtime System Logs (`AppLogger` + `SystemLogScreen`)** persisten di SQLite (rotasi 500 entri) dilengkapi **PII & Secret Masking** (email, UUID, `telegram_chat_id`, JWT, API key) | ✅ Selesai (+Ekstra) |
| **Kualitas, UI/UX & CI/CD** | Pengujian fungsional manual | Layout Adaptif (Grid Tablet / List HP), **Dark Mode Kontras Tinggi**, Aksesibilitas `Semantics`, **200+ Unit & Widget Tests**, serta **GitHub Actions CI/CD Pipeline** (`UT Hijau -> Auto Build APK -> GitHub Release`) | ✅ Selesai (+Ekstra) |

---

## Slide 3 · Arsitektur Aplikasi (Satu Diagram End-to-End)

### A. Diagram Mermaid (Siap Render di Markdown / Slide)

```mermaid
flowchart LR
    subgraph UI["Presentation Layer (Flutter UI & Riverpod)"]
        Auth["AuthScreen\n(Email, Google OAuth, Biometrik)"]
        Home["HomeScreen\n(Statistik, Search, Filter Status/Kategori)"]
        Add["AddReceiptScreen\n(Kamera, GPS/OSM, Validasi)"]
        Detail["ReceiptDetailScreen\n(Preview Nota/Kartu, Salin Ringkasan, Telegram)"]
        Prof["ProfileScreen & SystemLogScreen\n(Chat ID Telegram, Dark Mode, Masked Logs)"]
    end

    subgraph State["State Management (Riverpod Notifiers)"]
        Notif["ReceiptListNotifier / AddReceiptNotifier\nfilteredReceiptListProvider / warrantySummaryProvider"]
    end

    subgraph Core["Repositories & Core Services"]
        Repo["ReceiptRepository & ProfileRepository"]
        SQLite[("SQLite Lokal\n(receipts & system_logs)")]
        Logger["AppLogger\n(PII Masking + Rotasi 500 Log)"]
        LocalNotif["NotificationService\n(Alarm Lokal H-7 / H-1)"]
        TeleSvc["TelegramService\n(Bot API + Test Koneksi)"]
    end

    subgraph Cloud["Backend & Automation (Supabase + Telegram)"]
        SupaAuth["Supabase Auth"]
        SupaDB[("Supabase PostgreSQL\n(receipts & profiles)")]
        SupaStore[("Supabase Storage\n(Bucket: receipts)")]
        Cron["pg_cron + Edge Function\n(send-warranty-reminder)"]
        TeleAPI["Telegram Bot API"]
    end

    Auth --> Repo
    Home --> Notif
    Add --> Notif
    Detail --> Notif
    Detail --> TeleSvc
    Prof --> Repo
    Prof --> Logger

    Notif --> Repo
    Notif --> LocalNotif
    Repo --> SQLite
    Repo --> SupaAuth
    Repo --> SupaDB
    Repo --> SupaStore
    Repo --> Logger

    Cron --> SupaDB
    Cron --> TeleAPI
    TeleSvc --> TeleAPI
    TeleAPI --> UserTG["Akun Telegram Pengguna\n(Pengingat H-30 & H-7)"]
```

### B. Diagram ASCII (Alternatif Teks untuk Slide Presentasi)

```
+-----------------------------------------------------------------------------------+
|                        FLUTTER PRESENTATION LAYER (UI)                            |
|  AuthScreen  |  HomeScreen (Summary + Filter)  |  AddReceiptScreen  | Detail/Prof |
+-----------------------------------------+-----------------------------------------+
                                          |
                                          v
+-----------------------------------------------------------------------------------+
|                      STATE MANAGEMENT (Riverpod Notifiers)                        |
|   ReceiptListNotifier  |  AddReceiptNotifier  |  filteredReceiptListProvider      |
+-----------------------------------------+-----------------------------------------+
                                          |
          +-------------------------------+-------------------------------+
          v                               v                               v
+-------------------+         +-----------------------+       +---------------------+
| Local Persistence |         | Repositories & Core   |       | Local Services      |
| SQLite (receipts, | <-----> | ReceiptRepository     | ----> | NotificationService |
| system_logs)      |         | ProfileRepository     |       | AppLogger (Masked)  |
+-------------------+         +-----------+-----------+       | TelegramService     |
                                          |                   +----------+----------+
                                          v                              |
+-----------------------------------------------------------------+      |
|                     SUPABASE CLOUD BACKEND                      |      |
|  Supabase Auth (Email/OAuth)  |  PostgreSQL  |  Storage Bucket  |      |
+-----------------------------------------+-----------------------+      |
                                          |                              |
                                          v                              v
                        +-----------------------------------+    +---------------+
                        | pg_cron -> Supabase Edge Function | -> | Telegram Bot  |
                        | (send-warranty-reminder H-30/H-7) |    | API -> User   |
                        +-----------------------------------+    +---------------+
```

### C. Penjelasan Singkat Alur End-to-End
1. **Lapisan Presentasi (`Screens`):** Pengguna berinteraksi dengan antarmuka (`AuthScreen`, `HomeScreen`, `AddReceiptScreen`, `ReceiptDetailScreen`, `ProfileScreen`) yang memisahkan logika bisnis dari UI.
2. **Lapisan State (`Riverpod Notifiers`):** Mengelola state reaktif (`AsyncValue`), perhitungan `WarrantySummary`, filter pencarian/kategori/status garansi, dan validasi sebelum submit.
3. **Lapisan Repository & Core:** `ReceiptRepository` dan `ProfileRepository` menyinkronkan data ke **Supabase Cloud** serta otomatis melakukan fallback ke **SQLite (`DatabaseHelper`)** jika offline. Seluruh aktivitas/error dicatat aman melalui `AppLogger` yang menyamarkan PII (email, UUID, `telegram_chat_id`, token).
4. **Lapisan Pengingat Otomatis:** `pg_cron` mengeksekusi **Edge Function (`send-warranty-reminder`)** setiap hari untuk memeriksa nota yang mendekati jatuh tempo (H-30 & H-7) dan mengirimkannya melalui **Telegram Bot API** langsung ke akun pengguna.

---

## Slide 4 · Demo Langsung (Alur Utama & Satu Kondisi Gagal)

### A. Skenario 1 — Alur Utama Sukses (*Happy Path*)
1. **Login Akun:** Pengguna membuka aplikasi, masuk melalui `AuthScreen` menggunakan akun Email/Password atau **Google Sign-In**.
2. **Tambah Nota Baru:**
   - Mengetuk tombol **+ Tambah Nota** di `HomeScreen`.
   - Mengisi Nama Barang (*"Laptop Asus Zenbook"*), Kategori (*Elektronik*), Nama Toko (*"Asus Official Store"*), Tanggal Beli (*hari ini / tanggal pembelian valid*), serta Durasi Garansi (*12 Bulan*).
   - Mengambil/memilih foto struk pembelian (tervalidasi format & ukuran oleh `FileUploadValidator`).
   - Mengetuk **Simpan Nota**.
3. **Hasil Sukses:**
   - Nota tersimpan ke Supabase & cache lokal; pengingat notifikasi lokal terjadwal.
   - Pada `HomeScreen`, **Kartu Ringkasan Garansi** otomatis bertambah (`Total` +1, `Aktif` +1).
   - Membuka `ReceiptDetailScreen`, mengetuk **"Salin Ringkasan Garansi"** untuk menyalin detail klaim ke clipboard, atau mengirim pengingat ke Telegram.

### B. Skenario 2 — Kondisi Gagal Terkendali (*Negative Case*)
1. **Input Tidak Valid pada Form Tambah Nota:**
   - Pengguna mencoba menyimpan form dalam kondisi **Nama Barang kosong**, **durasi garansi bernilai 0 atau negatif** (misal `1 Bulan -45 Hari`), atau **tanggal pembelian di masa depan**.
   - Pengguna juga menguji input **`telegram_chat_id` berupa teks (`@username` / huruf)** pada halaman Profil.
2. **Respons Defensif Aplikasi:**
   - Validator domain (`AddReceiptNotifier`, `InputValidator`, dan `ProfileValidator`) menahan eksekusi sebelum menyentuh database.
   - UI menampilkan pesan error validasi spesifik tepat di bawah field (*"Nama barang tidak boleh kosong."*, *"Durasi garansi tidak boleh bernilai negatif."*, *"Telegram Chat ID hanya boleh berupa angka."*).
   - Aplikasi **tetap stabil (zero crash)**, mencatat event ke `AppLogger` secara tersanitasi, dan siap diperbaiki inputnya oleh pengguna.

---

## Slide 5 · Pengujian dan UAT (*User Acceptance Testing*)

### 1. Subjek & Lingkungan Pengujian
* **Pengembang & QA Internal:** Menguji unit, widget, static code analyzer, serta alur end-to-end pada emulator Android & perangkat fisik Android.
* **Perwakilan Pengguna Sasaran (3 Responden):**
  1. **Mahasiswa (Pengguna Android 13, 6.5"):** Menguji alur catat nota pembelian gadget/aksesoris & pengingat Telegram.
  2. **Pekerja Kantoran (Pengguna Android 14, 6.7"):** Menguji mode gelap (*Dark Mode*), pencarian lokasi toko via GPS, dan salin ringkasan garansi.
  3. **Pengguna Rumah Tangga (Pengguna Android 12, 6.4"):** Menguji pengambilan foto struk belanja rumah tangga, filter status garansi, dan baca ulang foto nota di `ReceiptDetailScreen`.

### 2. Daftar Skenario yang Diuji (UAT Checklist)
| Kode | Skenario Pengujian UAT | Hasil |
|:---:|:---|:---:|
| **UAT-01** | Registrasi, Login Email/Google OAuth, dan Kunci Biometrik/PIN | ✅ Lulus |
| **UAT-02** | Tambah Nota + Foto Nota + Kartu Garansi + Validasi Ukuran File | ✅ Lulus |
| **UAT-03** | Pencarian Kata Kunci, Filter Kategori, Filter Status Garansi & Sorting | ✅ Lulus |
| **UAT-04** | Salin Ringkasan Garansi ke Clipboard & Kirim Pengingat ke Telegram | ✅ Lulus |
| **UAT-05** | Penolakan Input Negatif/Kosong & Mode Offline SQLite Fallback | ✅ Lulus |
| **UAT-06** | Pemeriksaan System Logs (Memastikan Email/Token/Chat ID Tersamar) | ✅ Lulus |

### 3. Temuan Penting UAT & Tindak Lanjut Perbaikan
* **Temuan UAT Penting:**  
  Pengguna baru sempat **kesulitan mendapatkan angka `telegram_chat_id`**, memasukkan `@username` alih-alih angka ID, serta **lupa menekan tombol `/start`** pada bot pengingat Telegram sehingga pengiriman otomatis awalnya gagal dengan respons HTTP 400/403.
* **Tindak Lanjut yang Telah Diimplementasikan:**
  1. Memperbarui `ProfileValidator` agar mendeteksi kesalahan input `@username` dan memberikan pesan bantuan yang jelas, serta mendukung ID negatif grup/supergroup.
  2. Menambahkan panduan visual langkah demi langkah (*Cara Mendapatkan Chat ID via `@userinfobot`* + tautan bot) dan fitur **Uji Koneksi Bot** (`TelegramService.testBotConnection`).
  3. Menangani error HTTP 403 (`TelegramSendStatus.userNotStarted`) dengan dialog instruksi yang memandu pengguna mengetuk **"Mulai / Start"** pada bot Telegram atau memakai fallback kirim manual.
* **Analisis Dampak bagi Pengguna (Risiko Terbuka / Catatan Rilis):**
  * Apabila pengguna tetap belum mengetuk `/start` pada bot Telegram, pengingat otomatis terjadwal tidak dapat masuk secara *push* (kebijakan privasi Telegram API). Namun aplikasi sudah menyediakan fallback pengiriman manual via `tg://msg` dan notifikasi lokal di HP sehingga pengguna tetap menerima pengingat tanpa kehilangan fungsi utama pelacakan garansi.
