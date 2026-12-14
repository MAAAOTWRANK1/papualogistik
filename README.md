<div align="center">

<img src="docs/banner.jpg" alt="PapuaLogistik Digital — Offline-First Hybrid Logistics Platform" width="100%" />

<br />

# 🚚 PapuaLogistik Digital — v1.2.0

**Sistem Distribusi Logistik & Hasil Bumi *Offline-First* untuk Pegunungan Tengah Papua**

[![CI](https://github.com/MAAAOTWRANK1/papualogistik/actions/workflows/ci.yml/badge.svg)](https://github.com/MAAAOTWRANK1/papualogistik/actions/workflows/ci.yml)
[![Release](https://img.shields.io/badge/Release-v1.2.0-1B4332?logo=github&logoColor=white)](https://github.com/MAAAOTWRANK1/papualogistik/releases/tag/v1.2.0)
[![License: MIT](https://img.shields.io/badge/License-MIT-C99700.svg)](LICENSE)
[![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.8%2B-0175C2?logo=dart&logoColor=white)](https://dart.dev)
[![Android](https://img.shields.io/badge/Android-API%2023%2B%20(22.97%20MB)-3DDC84?logo=android&logoColor=white)](https://github.com/MAAAOTWRANK1/papualogistik/releases/tag/v1.0.0)
[![Tests](https://img.shields.io/badge/QA%2FQC-46%2F46%20Tests%20Passing-2ea44f?logo=checkmarx&logoColor=white)](#-ringkasan-qaqc)

*End-to-end production-ready mobile + backend monorepo (**Flutter · Dart Shelf · SQLite WAL · Offline-First**) — Final Project MPPL.*

</div>

---

## 🎯 Latar Belakang & Solusi

Distribusi hasil bumi dan kebutuhan pokok di **Pegunungan Tengah Papua** menghadapi tiga tantangan utama: konektivitas seluler yang terputus-putus (*intermittent / blank-spot*), tingginya biaya dan ketidaktransparanan ongkos angkut, serta rentannya pencatatan manual terhadap duplikasi dan selisih pembayaran.

**PapuaLogistik Digital v1.2.0** menjawab tantangan tersebut dengan arsitektur **hybrid offline-first** yang siap beroperasi di lapangan nyata:

- **100% Offline-First di Kampung:** Agen distribusi dan toko kampung tetap mencatat setor hasil bumi, kiriman barang, foto bukti, dan tag GPS tanpa sinyal hingga **7 hari** menggunakan penyimpanan lokal **Sembast**.
- **Sinkronisasi Tahan Putus & Estafet `.plg`:** Mendukung sinkronisasi Wi-Fi/Hotspot ke server laptop maupun **Estafet Offline (`.plg`)** via Bluetooth/Quick Share/WhatsApp dengan *idempotency ID* anti-duplikat.
- **Keamanan & Akuntabilitas Koperasi:** Autentikasi PIN tergaram (**PBKDF2-HMAC-SHA256**), **Rate Limiter** anti *brute-force* (HTTP 429), **Auto-Lock PIN 15 menit**, *append-only Audit Trail*, serta **Backup/Restore ber-checksum SHA-256**.

> [!NOTE]
> Seluruh nama orang, kampung, harga, dan angka transaksi bawaan pada mode demo merupakan **data contoh**.

---

## 💡 Engineering Highlights (Keputusan Arsitektur & Dampak)

Dirancang sebagai proyek *full-stack* monorepo siap produksi dengan fokus pada **reliabilitas di jaringan ekstrem**, **keamanan**, dan **efisiensi perangkat *low-end***:

- **Shared Domain Core (`papua_core`)**: Satu *codebase* Dart murni dipakai bersama oleh klien Android dan Server REST sehingga validasi tarif, RBAC, checksum integritas, dan skema JSON selalu sinkron tanpa duplikasi logika.
- **Konkurensi & Ketahanan Data**: Migrasi *zero-downtime* dari JSON ke **SQLite WAL Mode** (`PRAGMA journal_mode=WAL`) + **FIFO `AsyncMutex`** untuk mencegah *race condition* saat puluhan perangkat menyinkronkan data bersamaan, dilengkapi **Auto-Backup SHA-256** (retensi 14 hari).
- **Keamanan Berlapis**: Hashing PIN **PBKDF2-HMAC-SHA256** (10.000 iterasi, perbandingan *constant-time*), **Rate Limiter** IP+akun (HTTP `429`), **TTL Sesi** adaptif (30 hari lapangan / 7 hari kantor), **Auto-Lock PIN 15 menit** offline, serta redaksi kredensial otomatis di log server.
- **Optimasi Perangkat *Low-End***: Pengurangan ukuran APK lebih dari **60%** (dari `68,0 MB` → **`22,97 MB`** `armeabi-v7a` / **`26,50 MB`** `arm64-v8a`) melalui **R8 Minification**, **Resource Shrinking**, dan **Split-per-ABI** dengan dukungan `minSdk = 23` (Android 6.0+).
- **Privasi Kriptografis & Zero-Knowledge Proof (`UU 27/2022 PDP`)**: Implementasi **Schnorr Non-Interactive Zero-Knowledge Proof (RFC 3526 1536-bit)** untuk verifikasi identitas warga tanpa membuka PII (*prove* `1,08 ms`, *verify* `7,07 ms`) serta **Enkripsi Data-at-Rest Sembast** (*Encrypt-then-MAC* SHA-256-CTR + HMAC-SHA256, `0,100 ms/record`) agar file `.db` di HP tetap berupa *ciphertext*.
- **Teruji *Load & Chaos* ([`docs/BENCHMARK_KEAMANAN.md`](docs/BENCHMARK_KEAMANAN.md))**: 20 perangkat sinkron serentak (**100/100 transaksi dalam `16 ms`**, 0 *race condition*), uji *chaos* 40% *retry* putus koneksi (0 *data loss*, 0 duplikat), dan 100% penolakan paket `.plg` palsu.

---

## 🏗️ Arsitektur Sistem

```mermaid
flowchart LR
    subgraph Kampung["📍 Kampung (Offline-First · HP Low-End)"]
        A["📱 HP Agen Distribusi\n(Flutter + Sembast + Auto-Lock PIN)"]
        T["🏪 HP Toko Kampung\n(Pindai QR + Konfirmasi + Foto/GPS)"]
        P["🖨️ Printer Thermal 58mm\n(ESC/POS Wi-Fi/LAN / RawBT)"]
        A -.-> P
        A -. "Estafet Offline (.plg)\nBluetooth / Quick Share" .-> T
    end

    subgraph Hub["📡 Hub Kecamatan (Opsional)"]
        H["Hub Server (Dart Shelf)\nStore-and-Forward + Cache Sesi + AsyncMutex"]
    end

    subgraph Cloud["🏢 Kantor Koperasi / Server Lokal Laptop"]
        C["Cloud Server (Dart Shelf + SQLite WAL)\nSingle Source of Truth · data/media/ · data/backups/ · data/logs/"]
        K["📊 Dashboard Kantor\n(MOV, Batch Bayar, Master & PIN, CSV, Rekap PDF)"]
        K <--> C
    end

    A -->|"QR Pairing + Sinkron HTTP"| H
    T -->|"Konfirmasi QR"| H
    H -->|"Teruskan Periodik"| C
    A -.->|"Sinkron Langsung (Hotspot)"| C
    T -.->|"Sinkron Langsung (Hotspot)"| C
```

### Struktur Repositori

| Path | Peran |
| :--- | :--- |
| [`app/`](app/) | Aplikasi **Flutter** (Android API 23+ & Web) untuk peran **Agen**, **Toko Kampung**, dan **Dashboard Kantor**. |
| [`papua_core/`](papua_core/) | Paket **Dart murni** (model domain, tarif zona, PBKDF2 PIN, TTL sesi, `AsyncMutex`, sanitasi foto/GPS, estafet `.plg`, MOV, CSV, ESC/POS 58mm). |
| [`server/`](server/) | Backend **REST API** (`shelf` + `sqlite3` WAL mode) dengan auto-migrasi `cloud.json`, QR Pairing (`GET /pairing`), rate limiter 429, auto-backup 14 hari, dan structured daily logging. |
| [`mulai_server_demo.bat`](mulai_server_demo.bat) / [`.sh`](mulai_server_demo.sh) | Skrip sekali klik untuk menyalakan server lokal port `8080`, menampilkan IP Hotspot laptop, dan mencetak **ASCII QR Pairing**. |
| [`UAT_CHECKLIST.md`](UAT_CHECKLIST.md) | Daftar skenario uji lapangan (**UAT**) & naskah **Live Demo 5 Menit** untuk presentasi MPPL. |
| [`DEPLOY_PRODUKSI.md`](DEPLOY_PRODUKSI.md) | Panduan rilis produksi: keystore Android, reverse proxy HTTPS (Caddy/Nginx), `systemd`, dan SOP Backup/Restore. |
| [`docs/BENCHMARK_KEAMANAN.md`](docs/BENCHMARK_KEAMANAN.md) | Laporan riset privasi (Schnorr NIZKP & Encrypt-then-MAC) serta hasil *Load, Concurrency, & Chaos Benchmark* (`server/bin/benchmark.dart`). |

---

## ✨ Daftar Fitur Utama (Fase 1 – Fase 5)

| Modul | Fitur Terimplementasi |
| :--- | :--- |
| **Desain & UX Lapangan** | Antarmuka **Lembah Pegunungan Tengah** bermotif **Noken**, kartu barang bergambar (target catat **≤ 3 menit**), timer transaksi, peringatan offline hari ke-5 & merah hari ke-7. |
| **Keamanan & Privasi Warga** | Login **PIN PBKDF2-HMAC-SHA256** (4–8 digit) per perangkat, **Rate Limiter** (maks. 5 gagal → blokir 15 menit HTTP `429` tahan *flooding eviction*), **TTL Sesi** (30 hari lapangan / 7 hari kantor), **Auto-Lock PIN** 15 menit *background* (100% offline), **Enkripsi Database Lokal** (auto-migrasi otomatis dari `v1.0.x`), serta **Verifikasi Keaslian Warga Tanpa Buka Data Pribadi** langsung di layar Struk & Daftar Warga. |
| **Koneksi Instan (QR Pairing)** | Server mencetak **ASCII QR Code** di terminal & menyajikan `GET /pairing` di browser laptop; HP cukup ketuk **"Pindai QR Server Laptop"** tanpa mengetik IP manual. |
| **Master Data & RBAC** | CRUD Kampung/Zona, Barang & Harga, Agen, dan Toko dari Dashboard Kantor; **Soft-Delete (Aktif/Non-aktif)** yang langsung mencabut sesi HP perangkat terkait; proteksi 401/403 & cek kompatibilitas `X-App-Version` (HTTP `426`). |
| **Bukti Fisik Lapangan** | Lampiran opsional **Foto Bukti Kompresi** (JPEG maks. 1024px / ~150 KB disimpan terpisah di `data/media/`) & **Koordinat GPS Offline** (`lat`, `lng`, `akurasi`) secara *graceful* pada transaksi setor Agen & konfirmasi Toko. |
| **Sinkronisasi & Estafet `.plg`** | *Store-and-forward* anti-duplikat (idempotency ID), `AsyncMutex` FIFO anti *race condition*, serta **Ekspor/Impor Paket Estafet (`.plg`)** ber-checksum SHA-256 via Bluetooth / Quick Share / WhatsApp. |
| **Struk, Thermal, CSV & PDF** | Label **QR Kiriman**, **Cetak Struk Thermal 58mm (ESC/POS)** via Wi-Fi/LAN (port 9100) atau salin teks RawBT/SMS, **Ekspor CSV** (Transaksi, MOV, Audit, Batch, Harga), dan **Laporan Rekap PDF A4 Siap Cetak** untuk pengurus koperasi. |
| **Ketahanan Data Server** | Database **SQLite WAL Mode** (`journal_mode=WAL`, `synchronous=NORMAL`) dengan auto-migrasi dari `cloud.json`, **Auto-Backup Harian** ber-checksum **SHA-256** (retensi 14 hari) di `data/backups/`, salinan pra-restore `.bak`, & **Structured File Logging** harian dengan redaksi kredensial di `data/logs/`. |

---

## ✅ Ringkasan QA/QC

Seluruh suite pengujian otomatis dan analisis statis terverifikasi **100% hijau** pada rilis `v1.2.0`:

| Paket | Analisis Statis | Automated Test | Cakupan Pengujian |
| :--- | :---: | :---: | :--- |
| **`papua_core`** | `dart analyze`: **0 issues** | **24 / 24 Lulus** | Formula tarif zona, anti-duplikat, RBAC, PBKDF2 PIN, TTL sesi & migrasi, `AsyncMutex` penuh pada seluruh mutasi, SemVer, sanitasi foto/GPS, estafet `.plg` HMAC-SHA256 & strip PII, Schnorr NIZKP 1536-bit, Encrypt-then-MAC lokal, anti tariff-downgrade/backdating/batal pasca konfirmasi, Hub *store-and-forward*, batch bayar, MOV, ekspor CSV aman, ESC/POS 58mm |
| **`server`** | `dart analyze`: **0 issues** | **11 / 11 Lulus** | Alur HTTP HP → Hub → Cloud, proteksi 401/403 (termasuk Hub `/teruskan`), security headers & CSP, Rate Limiter 429 + global lockout & proteksi *flooding eviction*, anti `X-Forwarded-For` spoofing, bootstrap `kodeKlaim`, versi protokol 426, migrasi otomatis SQLite WAL, QR Pairing `/pairing`, `MediaFileStore`, `POST /estafet`, Auto-Backup startup & 14 hari + restore SHA-256, structured logging |
| **`app`** | `flutter analyze`: **0 error, 0 warning** | **11 / 11 Lulus** | Transaksi offline, simulasi putus koneksi, konfirmasi toko, peringatan offline 7 hari, alur widget Agen hingga Struk & Thermal 58mm, persistent Auto-Lock PIN, encrypted Sembast codec + auto-migrasi DB lama, verifikasi keaslian warga tanpa buka data pribadi, QR Pairing parser, Estafet `.plg` HMAC, & Laporan Rekap PDF |
| **Total** | **0 error, 0 warning** | **46 / 46 Lulus (100%)** | **Siap Operasional & Portofolio Engineering** |

```bash
cd papua_core && dart pub get && dart analyze && dart test
cd ../server  && dart pub get && dart analyze && dart test
cd ../app     && flutter pub get && flutter analyze && flutter test
```

---

## 📱 Target Kompatibilitas & APK Rilis v1.2.0

- **Minimum Android SDK:** `minSdk = 23` (**Android 6.0 Marshmallow** ke atas — ramah HP *low-end* lapangan).
- **Optimasi Build Produksi:** R8 *code minification* (`isMinifyEnabled = true`), *resource shrinking* (`isShrinkResources = true`), dan **split-per-ABI** untuk ukuran APK yang jauh lebih ringan:
  - `app/build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` — untuk HP Android 64-bit modern.
  - `app/build/app/outputs/flutter-apk/app-armeabi-v7a-release.apk` — untuk HP Android 32-bit lawas / *low-end*.

```bash
cd app
flutter build apk --release --split-per-abi --dart-define=MODE_PRODUKSI=true
```

---

## 🚀 Panduan Cepat Live Demo (Server Lokal Laptop + HP Android)

### 1. Menjalankan Server Lokal (Wi-Fi / Hotspot HP)
1. Nyalakan **Hotspot di HP Android**, lalu sambungkan laptop ke Hotspot tersebut.
2. **Windows:** Klik dua kali [`mulai_server_demo.bat`](mulai_server_demo.bat) *(atau di macOS/Linux: `bash mulai_server_demo.sh`)*.
3. Terminal akan menampilkan:
   - Status database **SQLite (WAL)** (`server/data/papualogistik.db`),
   - Daftar alamat IP laptop (`http://192.168.x.x:8080`),
   - **ASCII QR Code** langsung di terminal + tautan browser `http://localhost:8080/pairing`.

### 2. Instalasi APK & Koneksi Instan
1. Salin `app-arm64-v8a-release.apk` (atau `app-armeabi-v7a-release.apk` untuk HP 32-bit) ke HP Android, lalu instal (izinkan *Instal dari sumber tidak dikenal*).
2. Buka **PapuaLogistik** → ketuk **Pindai QR Server Laptop** → arahkan kamera ke QR di terminal laptop atau halaman `/pairing`.
3. Ketuk **Dashboard kantor** untuk membuat **PIN Admin pertama** (4–8 digit), lalu atur PIN untuk Agen/Toko di tab **Master**.
4. Ikuti naskah demo 5 menit dan verifikasi UAT lengkap di [**`UAT_CHECKLIST.md`**](UAT_CHECKLIST.md).

---

## 👨‍💻 Author & Lisensi

Dikembangkan oleh **Muhammad Adi Anugerah Arrahman** ([@MAAAOTWRANK1](https://github.com/MAAAOTWRANK1)) sebagai proyek *end-to-end* **PapuaLogistik Digital**.

Dirilis di bawah lisensi [**MIT License**](LICENSE).
