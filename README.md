<div align="center">

# 🚚 PapuaLogistik Digital

**Sistem Distribusi Logistik & Hasil Bumi *Offline-First* untuk Pegunungan Tengah Papua**

[![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.8%2B-0175C2?logo=dart&logoColor=white)](https://dart.dev)
[![Tests](https://img.shields.io/badge/Tests-38%2F38%20Passing-2ea44f?logo=checkmarx&logoColor=white)](#-pengujian--qaqc)
[![Architecture](https://img.shields.io/badge/Architecture-Offline--First%20Hybrid-FF8C00)](#-arsitektur-sistem)
[![Course](https://img.shields.io/badge/MPPL-Final%20Project-6f42c1)](#-skenario-live-demo-5-menit)

*Prototipe produksi untuk Final Project **MPPL (Manajemen Proyek Perangkat Lunak)** — Studi Kasus PapuaLogistik Digital (Varian C: Distribusi Kebutuhan Pokok & Hasil Bumi).*

</div>

---

## 📖 Ringkasan

**PapuaLogistik Digital** dirancang khusus untuk wilayah dengan konektivitas terbatas di Pegunungan Tengah Papua. Aplikasi menerapkan arsitektur **hybrid offline-first** (*Kampung → Hub Kecamatan → Cloud*):

- **Tetap berjalan tanpa sinyal** — transaksi disimpan lokal di perangkat (Sembast) hingga 7 hari dengan peringatan otomatis.
- **Anti-duplikat & tahan putus koneksi** — *store-and-forward* dengan ID transaksi unik dan deteksi duplikat di server.
- **Keamanan & akuntabilitas** — autentikasi PIN per peran/perangkat, pencabutan sesi instan (*soft-delete*), dan *append-only audit trail*.
- **Transparansi tarif & pelaporan** — formula tarif otomatis per zona, struk QR + cetak thermal ESC/POS 58mm, ekspor CSV, serta backup/restore terverifikasi SHA-256.

> [!NOTE]
> Seluruh nama orang, kampung, harga, dan angka transaksi bawaan pada mode demo merupakan **data contoh**.

---

## 🏗️ Arsitektur Sistem

```mermaid
flowchart LR
    subgraph Kampung["📍 Kampung (Offline-First)"]
        A["📱 HP Agen Distribusi\n(Setor & Kirim · Sembast DB)"]
        T["🏪 HP Toko Kampung\n(Pindai QR & Konfirmasi)"]
        P["🖨️ Printer Thermal 58mm\n(ESC/POS Wi-Fi/LAN)"]
        A -.-> P
    end

    subgraph Hub["📡 Hub Kecamatan (Opsional)"]
        H["Hub Server (Dart Shelf)\nStore-and-Forward + Cache Sesi"]
    end

    subgraph Cloud["🏢 Kantor Koperasi / Cloud"]
        C["Cloud Server (Dart Shelf)\nSingle Source of Truth · Audit Trail · Backup SHA-256"]
        K["📊 Dashboard Kantor\n(MOV, Batch Bayar, Master & PIN, CSV)"]
        K <--> C
    end

    A -->|"Sinkron HTTP / Wi-Fi"| H
    T -->|"Konfirmasi QR"| H
    H -->|"Teruskan Periodik"| C
    A -.->|"Sinkron Langsung (Hotspot)"| C
    T -.->|"Sinkron Langsung (Hotspot)"| C
```

---

## 📂 Struktur Repositori

| Path | Deskripsi |
| :--- | :--- |
| [`app/`](app/) | Aplikasi **Flutter** (Android & Web) untuk tiga peran: **Agen Distribusi**, **Toko Kampung**, dan **Dashboard Kantor**. |
| [`papua_core/`](papua_core/) | Paket **Dart murni** berisi model domain, autentikasi PIN, formula tarif zona, sinkronisasi anti-duplikat, batch pembayaran, indikator MOV, ekspor CSV, dan generator struk ESC/POS 58mm. |
| [`server/`](server/) | Backend **REST API** (`dart` + `shelf` + `shelf_router`) yang dapat berjalan sebagai **Cloud Server** (sumber data resmi) atau **Hub Kecamatan** (*store-and-forward* persisten ke disk). |
| [`mulai_server_demo.bat`](mulai_server_demo.bat) | Skrip cepat **Windows** (klik dua kali) untuk menyalakan server lokal di port `8080` sekaligus menampilkan IP Hotspot laptop. |
| [`mulai_server_demo.sh`](mulai_server_demo.sh) | Skrip cepat **macOS / Linux** untuk menyalakan server lokal di port `8080`. |
| [`DEPLOY_PRODUKSI.md`](DEPLOY_PRODUKSI.md) | Panduan lengkap rilis produksi: pembuatan keystore Android, reverse proxy HTTPS (Caddy/Nginx), systemd, dan SOP backup/restore. |

---

## ✨ Fitur Utama

| Kategori | Fitur | Lokasi di Aplikasi |
| :--- | :--- | :--- |
| **Autentikasi & RBAC** | Login ber-PIN (4–8 digit) per peran/perangkat, klaim PIN Admin Kantor pertama, pencabutan sesi otomatis saat akun dinonaktifkan (*soft-delete*) | Layar Awal & Kantor › *Master* |
| **Offline-First & Sinkron** | Pencatatan transaksi tanpa sinyal (Sembast), deteksi duplikat di cloud, peringatan offline hari ke-5 & merah di hari ke-7 | Agen › *Setor* / *Kirim* / *Sinkron* |
| **Registrasi Warga** | Pendaftaran warga + persetujuan privasi **UU No. 27/2022 (PDP)** | Agen › *Warga* › *Warga baru* |
| **Transaksi Cepat (≤3 menit)** | Antarmuka kartu barang bergambar, penghitung durasi catat, kalkulasi tarif otomatis | Agen › *Setor hasil bumi* / *Kirim ke toko* |
| **Tarif Transparan** | `tarif = biaya tetap + ceil(berat kg) × tarif zona`, dihitung ulang & divalidasi di cloud | Struk & Kantor › *Tarif* |
| **QR & Cetak Thermal** | Label QR (`PLG\|kirim\|ID\|TOKO`), cetak langsung **Thermal 58mm ESC/POS** via Wi-Fi/LAN, atau salin teks struk untuk RawBT / SMS | Agen › *Struk Digital* |
| **Konfirmasi Toko** | Pemindaian QR barang datang (`mobile_scanner`), status *Sesuai* / *Tidak Sesuai* + alasan, deteksi keterlambatan >3 hari | Toko › *Pindai QR* |
| **Keuangan & MOV** | Batch pembayaran harian (*Buat → Setujui → Dibayar*), 5 indikator **MOV** + 2 indikator pendukung (30 hari terakhir), agregasi harga anonim (`<3` warga disembunyikan) | Kantor › *Bayar* / *MOV* / *Tarif* |
| **Master, Audit & Backup** | CRUD Kampung, Barang, Agen, Toko; *append-only* Audit Trail; Ekspor Laporan **CSV**; **Backup & Restore JSON** terverifikasi checksum **SHA-256**; **SQLite WAL Mode** dengan auto-migrasi | Kantor › *Master* / *Audit* |
| **Field-Grade UX (Fase 5)** | **QR Pairing** (`GET /pairing` + ASCII QR di terminal), **Foto Bukti Kompresi + GPS Offline** (disimpan di `data/media/`), **Estafet Offline (`.plg`)**, & **Laporan Rekap PDF Siap Cetak** | Layar Awal, Transaksi, Sinkron, & Kantor |

---

## 🚀 Panduan Cepat (Live Demo via Hotspot HP)

### 1. Jalankan Server Lokal di Laptop
Sambungkan laptop ke **Hotspot HP Android**, lalu:
- **Windows:** Klik dua kali [`mulai_server_demo.bat`](mulai_server_demo.bat)
- **macOS / Linux:** Jalankan `bash mulai_server_demo.sh`

Terminal akan otomatis menampilkan alamat IP laptop (mis. `http://192.168.43.xxx:8080`) dan menjalankan:
```bash
cd server
dart run bin/server.dart --mode cloud --port 8080
```

> [!TIP]
> Untuk menjalankan mode **Hub Kecamatan** (*store-and-forward* ke Cloud):
> ```bash
> dart run bin/server.dart --mode hub --port 8081 --upstream http://localhost:8080 --interval 60
> ```
> Tambahkan `--kunci RAHASIA` (atau env `PLG_KUNCI`) bila ingin mengaktifkan lapisan kunci API tambahan.

### 2. Jalankan / Build Aplikasi Android
**Prasyarat:** [Flutter SDK](https://docs.flutter.dev/get-started/install) (Dart `^3.8.0`) & Android SDK.

```bash
cd app
flutter pub get

# Jalankan langsung ke HP / Emulator
flutter run

# Build APK Produksi (mode server lapangan tanpa data demo)
flutter build apk --release --dart-define=MODE_PRODUKSI=true
# Output: app/build/app/outputs/flutter-apk/app-release.apk
```

### 3. Pengaturan Awal Perangkat (Mode Produksi)
1. Buka aplikasi **PapuaLogistik** di HP → masukkan `http://<IP-Laptop>:8080` → ketuk **Tes & Muat Daftar Perangkat**.
2. Ketuk **Dashboard kantor** (*Buat PIN Admin pertama*) → buat PIN Admin Kantor (4–8 digit).
3. Masuk ke tab **Master › Agen** (dan **Toko**) → ketuk tombol **PIN** untuk mengatur PIN tiap akun agen/toko atau tambah akun baru.
4. Keluar/ganti peran (atau buka dari HP lain) → login sebagai **Agen** / **Toko** memakai PIN yang telah ditetapkan.

---

## 🔌 Ringkasan REST API

<details>
<summary><b>Klik untuk melihat daftar endpoint Cloud & Hub</b></summary>

### Cloud Server (`--mode cloud`)
- **Publik / Auth:** `GET /status`, `GET /master`, `GET /auth/status`, `POST /auth/klaim-kantor`, `POST /auth/masuk`, `POST /auth/keluar`
- **Operasional:** `POST /sinkron`, `GET /dashboard`, `POST /input`, `GET /kiriman`, `GET /audit`, `GET /harga`
- **Keuangan & Tarif:** `GET|POST /batch`, `POST /batch/{id}/setujui`, `POST /batch/{id}/bayar`, `GET /batch/{id}/transaksi`, `POST /tarif`
- **Admin Kantor (Master, PIN, Ekspor, Backup):**
  - `POST /admin/pin`, `POST /admin/kampung`, `POST /admin/barang`, `POST /admin/agen`, `POST /admin/toko`
  - `GET /admin/ekspor/{jenis}` (`transaksi`, `mov`, `audit`, `batch`, `harga`)
  - `POST /admin/backup`, `POST /admin/restore`

### Hub Kecamatan (`--mode hub`)
- `GET /status`, `GET /master`, `GET /auth/status`, `POST /auth/masuk`, `POST /auth/keluar`, `POST /sinkron`, `POST /teruskan`

</details>

---

## ✅ Pengujian & QA/QC

Seluruh paket telah diverifikasi melalui analisis statis dan *automated test suite*:

| Paket | Perintah | Hasil | Cakupan Pengujian |
| :--- | :--- | :---: | :--- |
| `papua_core` | `dart analyze && dart test` | **21 / 21 Lulus** | Tarif zona, anti-duplikat, RBAC, auth PIN, TTL sesi, AsyncMutex, SemVer, sanitasi foto/GPS, estafet `.plg`, hub store-and-forward, batch bayar, indikator MOV, ekspor CSV, ESC/POS |
| `server` | `dart analyze && dart test` | **9 / 9 Lulus** | Alur HTTP HP → Hub → Cloud, proteksi 401/403, rate limiter 429, versi protokol 426, SQLite WAL & auto-migrasi, QR Pairing `/pairing`, media store, `POST /estafet`, auto-backup 14 hari & restore SHA-256, structured logging |
| `app` | `flutter analyze && flutter test` | **8 / 8 Lulus** | Transaksi offline, simulasi putus koneksi, konfirmasi toko, peringatan offline 7 hari, alur UI Agen hingga Struk & Thermal 58mm, Auto-Lock PIN 15 menit, QR Pairing, estafet `.plg`, & Laporan Rekap PDF |

```bash
cd papua_core && dart pub get && dart analyze && dart test
cd ../server  && dart pub get && dart analyze && dart test
cd ../app     && flutter pub get && flutter analyze && flutter test
```

---

## 🎬 Skenario Live Demo (±5 Menit)

1. **Setup & Keamanan:** Nyalakan server lokal via `mulai_server_demo.bat`, hubungkan HP ke IP Hotspot, masuk sebagai **Kantor** (atau mode Demo) dan tunjukkan proteksi PIN perangkat.
2. **Transaksi Offline (Agen):** Matikan sinyal/Wi-Fi di HP, catat **Setor hasil bumi** (pilih warga → ketuk *Kopi biji* → tunjukkan kalkulasi tarif zona & timer ≤3 menit → *Simpan dan Cetak*).
3. **Label QR & Thermal:** Catat **Kirim ke toko** → tampilkan **Struk Digital + QR Code** dan panel **Cetak Thermal 58mm (ESC/POS)**.
4. **Sinkronisasi Anti-Duplikat:** Nyalakan kembali koneksi → buka layar **Sinkron** → kirim antrean ke server laptop (kirim ulang tidak menimbulkan data ganda).
5. **Konfirmasi Toko:** Masuk sebagai **Toko Kampung** → pindai QR barang datang → konfirmasi *Sesuai* / *Tidak Sesuai*.
6. **Dashboard Kantor:** Tampilkan 5 indikator **MOV**, buat & setujui **Batch Pembayaran**, ekspor **CSV**, backup **SHA-256**, dan tinjau **Audit Trail**.

---

## ⚠️ Batasan Prototipe & Pengembangan Lanjutan

- **Gateway SMS:** Disimulasikan sebagai entri log `SMS` pada Audit Trail (dengan nomor HP disamarkan).
- **Enkripsi Penyimpanan Lokal HP:** Database Sembast lokal belum dienkripsi menggunakan Android Keystore (`flutter_secure_storage`).
- **Printer Thermal Bluetooth:** Cetak langsung saat ini mendukung printer thermal ESC/POS **Wi-Fi / LAN (TCP port 9100)** dan salin teks 58mm untuk **RawBT**; dukungan Bluetooth Classic/BLE dapat ditambahkan pada fase berikutnya.
- **Di luar cakupan pilot:** Prediksi permintaan berbasis ML, pelacakan pesawat/kargo udara, dan integrasi payment gateway bank.
