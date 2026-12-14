<div align="center">

<img src="docs/banner.jpg" alt="PapuaLogistik Digital — Sistem Distribusi Logistik Offline-First" width="100%" />

<br />

# PapuaLogistik Digital (`v1.0.0`)

[![Version](https://img.shields.io/badge/Version-v1.0.0%20(app%201.2.0%2B3)-1B4332?logo=github&logoColor=white)](https://github.com/MAAAOTWRANK1/papualogistik/releases)
[![Platform](https://img.shields.io/badge/Platform-Android%20API%2023%2B-3DDC84?logo=android&logoColor=white)](#5-panduan-cepat-quick-start)
[![Stack](https://img.shields.io/badge/Stack-Flutter%20%26%20Dart%203.8%2B-02569B?logo=flutter&logoColor=white)](#4-struktur-monorepo)
[![Storage](https://img.shields.io/badge/Storage-Sembast%20%2B%20SQLite%20WAL-003B57?logo=sqlite&logoColor=white)](#2-arsitektur-sistem)
[![CI](https://github.com/MAAAOTWRANK1/papualogistik/actions/workflows/ci.yml/badge.svg)](https://github.com/MAAAOTWRANK1/papualogistik/actions/workflows/ci.yml)

</div>

**PapuaLogistik Digital** adalah sistem distribusi hasil bumi dan kebutuhan pokok berbasis *offline-first* untuk koperasi pegunungan Papua yang melayani 2.400 warga melalui agen distribusi dan toko kampung. Aplikasi ini dirancang agar tetap operasional di area *blank spot* sinyal, hemat daya, dan ringan dijalankan pada ponsel Android *low-end* (API 23+). Seluruh alur transaksi, penetapan tarif zona, verifikasi kiriman, hingga batch pembayaran terhubung secara atomik ke server kantor lokal maupun *hub* kecamatan.

---

## 1. Masalah Operasional & Solusi Sistem

| Permasalahan Lapangan | Target Dampak | Solusi di PapuaLogistik |
| :--- | :--- | :--- |
| Pencatatan manual (*spreadsheet* & WhatsApp) memicu **selisih catatan 14%** | Selisih catatan **≤ 5%** | Pencatatan digital *offline-first* (Sembast terenkripsi), validasi data otomatis, sinkronisasi atomik anti-duplikat, & *Audit Trail*. |
| Persetujuan manual membuat **pembayaran ke warga memakan waktu 14 hari** | Pembayaran **≤ 7 hari** | Monitoring transaksi real-time & **Batch Pembayaran harian** langsung di Dashboard Kantor. |
| **17% pengiriman tidak memenuhi standar** & sulit ditelusuri per individu | Ketidaksesuaian **≤ 10%** | **Label QR unik per transaksi**, pemindaian QR & konfirmasi mutu oleh **Toko Kampung**, serta lampiran foto bukti terkompresi + GPS offline. |
| **39% pengguna koneksi tidak stabil**, cuaca & penerbangan perintis menghambat akses | Sinkronisasi stabil tanpa sinyal | Arsitektur **Offline-First (tahan hingga 7 hari)**, **Hub Store-and-Forward**, dan **Sinkronisasi Estafet (`.plg`)** via Bluetooth / Quick Share / WhatsApp. |
| **Literasi digital beragam** & warga tidak memiliki smartphone memadai | Adopsi tinggi tanpa beli HP warga | Model **layanan dibantu agen** dengan UI kontras tinggi, tombol besar, cetak struk thermal 58mm, dan alur pencatatan cepat. |
| **Tarif kurang transparan** & kekhawatiran penyalahgunaan data harga | Transparansi & perlindungan data | **Formula tarif zona terversi** yang tercetak di struk, **laporan harga agregat** (minimal 3 warga agar harga individu tidak tertebak), verifikasi keaslian warga tanpa membuka data pribadi, serta proteksi **PIN PBKDF2** & RBAC. |

---

## 2. Arsitektur Sistem

```mermaid
flowchart LR
    W["Warga Kampung<br/>(Tatap Muka, Terima Struk QR 58mm)"]
    AT["Aplikasi Agen & Toko<br/>(Flutter Android, Offline-First Sembast Terenkripsi)"]
    SYNC["Jalur Sinkronisasi<br/>• Wi-Fi / Hotspot (QR Pairing)<br/>• Hub Kecamatan (Store-and-Forward)<br/>• Paket Estafet (.plg)"]
    SRV["Server Kantor Koperasi<br/>(Dart Shelf + SQLite WAL + Auto-Backup SHA-256)"]

    W -->|"Setor hasil bumi /<br/>terima barang"| AT
    AT -->|"Struk thermal 58mm<br/>& label QR"| W
    AT -->|"Antrean outbox atomik<br/>(tahan s.d. 7 hari offline)"| SYNC
    SYNC -->|"REST API terautentikasi<br/>& idempoten"| SRV
    SRV -->|"Master data, tarif zona,<br/>& status batch bayar"| AT
```

---

## 3. Fitur Utama & Batasan Ruang Lingkup

### Fitur Berdasarkan Peran

- **Agen Distribusi**
  - Registrasi warga dampingan & kampung secara offline dengan perlindungan identitas lokal.
  - Pencatatan transaksi setor hasil bumi & kirim kebutuhan pokok (perhitungan tarif zona otomatis).
  - Lampiran opsional **foto bukti terkompresi** (JPEG maks. 1024px) & **koordinat GPS offline**.
  - Cetak struk **thermal 58mm (ESC/POS)** via Wi-Fi/LAN (port 9100), salin teks RawBT/SMS, label QR, serta cek keaslian transaksi tanpa membuka data pribadi warga.
  - Ekspor antrean transaksi menjadi **Paket Estafet (`.plg`)** ber-HMAC untuk dikirim lewat kurir lain.
- **Toko Kampung**
  - Pemindaian **QR label kiriman** dengan kamera perangkat.
  - Konfirmasi penerimaan barang, pencatatan mutu/selisih fisik, serta lampiran foto & GPS secara offline maupun online.
- **Kantor Koperasi**
  - Dashboard indikator operasional (**MOV**), status kiriman, dan ringkasan harian.
  - CRUD & pengaturan status **Aktif/Non-aktif** Master Data (kampung/zona, barang, agen, toko).
  - Penetapan **formula tarif zona terversi** dan pengelolaan **Batch Pembayaran harian**.
  - **Audit Trail**, **laporan harga agregat** (ambang minimal 3 warga), impor Paket Estafet (`.plg`), ekspor **CSV** ter-sanitasi, cetak **Laporan Rekap PDF**, serta **Backup & Restore** ber-checksum SHA-256.
- **Keamanan & Optimasi Perangkat**
  - Autentikasi **PIN PBKDF2-HMAC-SHA256** per perangkat, **Rate Limiter** (HTTP `429` dengan proteksi *lockout* terhadap *flooding*), dan validasi sesi (`Authorization` + `X-Perangkat-Id`).
  - **Auto-Lock PIN offline** setelah 15 menit *background*, pencabutan sesi instan dari kantor, dan **enkripsi database lokal Sembast** (dengan auto-migrasi dari basis data lama).
  - **QR Pairing** tanpa mengetik IP manual (`GET /pairing` + ASCII QR di terminal server).
  - Optimasi build Android **split-per-ABI** (`arm64-v8a` & `armeabi-v7a`) dengan R8 *minification* & *resource shrinking* untuk HP *low-end* (`minSdk 23`).

### Batasan Ruang Lingkup (Out of Scope `v1.0.0`)

Demi menjaga fokus operasional lapangan dan stabilitas perangkat, fitur berikut **tidak** disertakan pada rilis `v1.0.0`:
- Aplikasi mandiri untuk warga (seluruh transaksi warga tetap dibantu agen distribusi).
- Prediksi permintaan atau rekomendasi stok berbasis *machine learning*.
- Pelacakan jadwal atau posisi penerbangan perintis secara real-time.
- Integrasi *payment gateway* atau transfer perbankan otomatis.

---

## 4. Struktur Monorepo

```text
papualogistik/
├── app/                      # Aplikasi Flutter (Android API 23+ & Web)
│   ├── android/              # Konfigurasi Gradle, ProGuard/R8, & izin Android
│   ├── lib/
│   │   ├── data/             # LocalStore Sembast, enkripsi lokal, & auto-migrasi DB
│   │   ├── state/            # AppState offline-first, outbox, sesi, & Auto-Lock
│   │   ├── ui/               # Layar Agen, Toko, Kantor, QR Pairing, & cetak PDF/Thermal
│   │   └── main.dart         # Entry point & Global Error Handler
│   └── test/                 # Unit & widget test aplikasi
├── papua_core/               # Paket Dart murni (dipakai bersama oleh app & server)
│   ├── lib/src/              # Model domain, tarif zona, PBKDF2, AsyncMutex, estafet .plg, MOV, CSV, ESC/POS
│   └── test/                 # Unit test logika inti & kriptografi
├── server/                   # Backend REST API (Dart Shelf + SQLite WAL)
│   ├── bin/
│   │   ├── server.dart       # CLI server mode cloud & mode hub + ASCII QR Pairing
│   │   └── benchmark.dart    # Load, concurrency, & chaos benchmark
│   ├── lib/src/              # SQLite WAL store, Rate Limiter, Auto-Backup, MediaStore, Logger
│   └── test/                 # Unit & HTTP integration test server
├── docs/                     # Aset visual & laporan benchmark keamanan
├── mulai_server_demo.bat     # Skrip cepat Windows (nyalakan server lokal + tampilkan QR)
├── mulai_server_demo.sh      # Skrip cepat macOS/Linux
├── DEPLOY_PRODUKSI.md        # Panduan deployment VPS, HTTPS, keystore, & SOP backup
└── UAT_CHECKLIST.md          # Skenario uji lapangan (UAT) & alur demo operasional
```

---

## 5. Panduan Cepat (Quick Start)

### Prasyarat
- **Dart SDK** `^3.8.0`
- **Flutter SDK** `3.x` (dengan Android SDK untuk build APK)

### Menjalankan Server Lokal di Laptop

**1. Mode Cloud (Server Utama Kantor — SQLite WAL):**
```bash
cd server
dart pub get
dart run bin/server.dart --mode cloud --port 8080
```
*(Pengguna Windows dapat langsung menjalankan [`mulai_server_demo.bat`](mulai_server_demo.bat), atau `bash mulai_server_demo.sh` di macOS/Linux. Tambahkan flag `--contoh` jika ingin mengisi data simulasi 30 hari.)*

**2. Mode Hub Kecamatan (Store-and-Forward ke Server Utama):**
```bash
cd server
dart run bin/server.dart --mode hub --port 8081 --upstream http://<IP_SERVER_CLOUD>:8080
```

**3. Pairing HP Android via QR Pairing:**
1. Sambungkan laptop dan HP Android ke jaringan Wi-Fi atau Hotspot yang sama.
2. Terminal server otomatis mencetak **ASCII QR Code** dan membuka halaman `http://localhost:8080/pairing`.
3. Buka aplikasi PapuaLogistik di HP → ketuk **Pindai QR Server Laptop** → arahkan kamera ke QR tersebut.

### Build APK Rilis Produksi (Split-per-ABI)

```bash
cd app
flutter pub get
flutter build apk --release --split-per-abi --dart-define=MODE_PRODUKSI=true
```

Keluaran APK di `app/build/app/outputs/flutter-apk/` (`minSdk = 23` / Android 6.0+):
- `app-armeabi-v7a-release.apk` (**23.1 MB**) — untuk HP Android 32-bit / *low-end*
- `app-arm64-v8a-release.apk` (**26.7 MB**) — untuk HP Android 64-bit modern
- `app-x86_64-release.apk` (**29.0 MB**) — untuk emulator / perangkat x86_64

---

## 6. Pengujian & QA/QC

Jalankan seluruh analisis statis dan suite pengujian otomatis di ketiga paket:

```bash
cd papua_core && dart pub get && dart analyze && dart test
cd ../server  && dart pub get && dart analyze && dart test
cd ../app     && flutter pub get && flutter analyze && flutter test
```

| Paket | Analisis Statis | Jumlah Tes | Cakupan Utama |
| :--- | :--- | :---: | :--- |
| **`papua_core`** | `dart analyze`: **0 issues** | **24** | Tarif zona terversi, PBKDF2 PIN, TTL sesi, `AsyncMutex`, sanitasi foto/GPS, estafet `.plg` HMAC, kriptografi privasi & enkripsi lokal, Hub *store-and-forward*, batch bayar, MOV, CSV, ESC/POS 58mm |
| **`server`** | `dart analyze`: **0 issues** | **11** | Alur HTTP HP → Hub → Cloud, proteksi 401/403, Rate Limiter 429 & anti-*flooding eviction*, anti-spoofing `X-Forwarded-For`, SQLite WAL & auto-migrasi `cloud.json`, QR `/pairing`, `MediaFileStore`, `POST /estafet`, Auto-Backup startup & 14 hari + restore SHA-256 |
| **`app`** | `flutter analyze`: **0 error, 0 warning** | **11** | Transaksi offline, simulasi putus koneksi, konfirmasi toko, peringatan offline 7 hari, alur widget Agen hingga Struk & Thermal 58mm, Auto-Lock PIN, enkripsi Sembast + auto-migrasi DB lama, verifikasi keaslian warga, QR Pairing parser, Estafet `.plg`, & Rekap PDF |
| **Total** | **0 error, 0 warning** | **46** | **Seluruh suite terverifikasi otomatis (termasuk GitHub Actions CI)** |

---

## 7. Dokumentasi Pendukung

- [**`DEPLOY_PRODUKSI.md`**](DEPLOY_PRODUKSI.md) — Panduan pembuatan keystore Android, reverse proxy HTTPS (Caddy/Nginx), layanan `systemd`, dan SOP Backup/Restore.
- [**`UAT_CHECKLIST.md`**](UAT_CHECKLIST.md) — Daftar skenario *User Acceptance Testing* (UAT) lapangan dan panduan demo operasional 5 menit.
- [**`docs/BENCHMARK_KEAMANAN.md`**](docs/BENCHMARK_KEAMANAN.md) — Dokumentasi teknis privasi, enkripsi lokal, serta hasil *Load, Concurrency, & Chaos Benchmark* (`server/bin/benchmark.dart`).
- [**`LICENSE`**](LICENSE) — Lisensi MIT.
