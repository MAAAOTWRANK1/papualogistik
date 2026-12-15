# DOKUMEN RANCANGAN SISTEM (SYSTEM DESIGN DOCUMENT)
## PapuaLogistik Digital — Sistem Distribusi Logistik & Hasil Bumi *Offline-First*

| Atribut | Keterangan |
| :--- | :--- |
| **Nama Sistem** | PapuaLogistik Digital |
| **Versi Rilis** | `v1.3.1` (Aplikasi Android `1.3.1+6` · Server `0.4.0`) |
| **Platform** | Android API 23+ (Flutter) & Backend REST API (Dart Shelf + SQLite WAL) |
| **Arsitektur Utama** | Hybrid *Offline-First*, *Hub Store-and-Forward*, & Estafet Berkas `.plg` |
| **Repositori** | https://github.com/MAAAOTWRANK1/papualogistik |
| **Tanggal Dokumen** | 15 Desember 2026 |

---

## 1. Ringkasan Eksekutif & Ruang Lingkup

**PapuaLogistik Digital** adalah sistem informasi distribusi hasil bumi dan kebutuhan pokok yang dirancang khusus untuk operasional koperasi di wilayah **Pegunungan Tengah Papua** (melayani 2.400 warga melalui Agen Distribusi dan Toko Kampung). Sistem menjawab empat tantangan utama lapangan: pencatatan manual dengan selisih 14%, keterlambatan pembayaran warga hingga 14 hari, 17% kiriman tidak memenuhi standar, serta 39% wilayah mengalami koneksi tidak stabil (*blank spot*).

### Ruang Lingkup Sistem
- **Termasuk dalam sistem (`In Scope`):**
  1. Aplikasi mobile Android *offline-first* (tahan hingga 7 hari tanpa sinyal, sesi lapangan 30 hari) untuk **Agen Distribusi**, **Toko Kampung**, dan **4 Peran Kantor** (*Keuangan, Logistik, Petugas Mutu, Manajer Koperasi*).
  2. Server lokal berbasis laptop/VPS (mode `cloud`) dan server perantara distrik (mode `hub` *store-and-forward*) dengan **QR Pairing** otomatis tanpa mengetik IP manual.
  3. Pencatatan setor hasil bumi & kirim kebutuhan pokok dengan rumus **tarif zona terversi**, foto bukti terkompresi, koordinat GPS offline, cetak struk thermal 58mm (ESC/POS), pratinjau SMS transparansi warga, serta verifikasi keaslian identitas tanpa membuka data pribadi.
  4. Alur **Batch Pembayaran harian** (Buat → Verifikasi Barang/GPS/Foto → Setujui / Tolak dengan alasan → Dibayar), ekspor CSV, cetak Rekap PDF A4, dan Auto-Backup ber-checksum SHA-256.
- **Di luar ruang lingkup (`Out of Scope`):**
  - Aplikasi mandiri untuk warga (layanan tetap berbasis *assisted service* melalui agen).
  - Prediksi permintaan atau rekomendasi stok berbasis *machine learning*.
  - Pelacakan jadwal/posisi penerbangan perintis secara *real-time*.
  - Integrasi *payment gateway* atau transfer perbankan otomatis.

---

## 2. Spesifikasi Kebutuhan Sistem

### 2.1 Kebutuhan Fungsional (Functional Requirements)

| Kode | Modul | Deskripsi Kebutuhan |
| :--- | :--- | :--- |
| **FR-01** | Autentikasi & RBAC | Pengguna masuk memakai **ID Pengguna + PIN (4–8 digit)**; server otomatis mengenali peran (6 peran) dan menerapkan pemisahan wewenang (*Separation of Duties*). |
| **FR-02** | Koneksi Instan | Server mencetak ASCII QR Code di terminal & halaman `GET /pairing` menggunakan IP Wi-Fi/Hotspot fisik; aplikasi memindai QR untuk mengisi URL server otomatis. |
| **FR-03** | Registrasi Warga | Agen dapat mendaftarkan warga baru secara offline dengan persetujuan pencatatan (UU PDP 27/2022) dan pembentukan kode komitmen privasi otomatis. |
| **FR-04** | Transaksi Offline | Agen dapat mencatat transaksi **Setor Hasil Bumi** dan **Kirim Kebutuhan Pokok** secara offline lengkap dengan perhitungan tarif zona otomatis, foto kompresi, & GPS. |
| **FR-05** | Struk, QR & SMS | Aplikasi menghasilkan struk digital bermotif Noken, label QR unik, cetak thermal 58mm (ESC/POS), pratinjau teks SMS warga, dan tombol cek keaslian identitas warga. |
| **FR-06** | Konfirmasi Toko | Toko Kampung memindai QR label kiriman dan mengonfirmasi mutu penerimaan (sesuai/tidak sesuai standar + alasan + foto + GPS) secara offline maupun online. |
| **FR-07** | Sinkronisasi & Estafet | Sinkronisasi *idempotent* anti-duplikat melalui Wi-Fi/Hotspot, Hub Kecamatan (*store-and-forward*), atau ekspor/impor **Paket Estafet (`.plg`)** bertanda tangan HMAC-SHA256. |
| **FR-08** | Batch Pembayaran | Keuangan membuat batch pembayaran harian, memeriksa rincian barang/GPS/foto bukti, lalu **Menyetujui**, **Menolak** (dengan alasan & melepas transaksi untuk batch revisi), atau **Menandai Dibayar**. |
| **FR-09** | Pemantauan Kiriman | Logistik memantau status & ketepatan kiriman (filter *Semua / Belum Dipindai / Bermasalah*), mengecek foto/GPS kirim-terima, dan menyalin tautan Google Maps. |
| **FR-10** | Mutu & Audit Trail | Petugas Mutu mencatat *Stock Opname* & biaya operasional, memantau Dashboard Kinerja 30 hari, serta menelusuri **Audit Trail** (*append-only*) dengan kolom pencarian. |
| **FR-11** | Master Data & Tarif | Manajer Koperasi mengelola CRUD & status Aktif/Non-aktif Kampung, Barang, Agen, Toko, menetapkan versi Tarif Zona baru, serta mengatur PIN seluruh agen, toko, & 4 staf kantor. |
| **FR-12** | Pelaporan & Cadangan | Ekspor CSV (Transaksi, Pembayaran, Kinerja, Audit), cetak Laporan Rekap PDF A4, laporan harga agregat (min. 3 warga), serta Backup & Restore ber-checksum SHA-256. |

### 2.2 Kebutuhan Non-Fungsional (Non-Functional Requirements)

| Kode | Kategori | Target Terukur |
| :--- | :--- | :--- |
| **NFR-01** | Ketahanan Offline | Aplikasi tetap beroperasi penuh tanpa sinyal (peringatan hari ke-5, kritis hari ke-7, toleransi sesi & transaksi server hingga 30 hari). |
| **NFR-02** | Kompatibilitas Perangkat | Berjalan di Android 6.0+ (`minSdk = 23`), APK ramping *split-per-ABI* (`23.25 MB` `armeabi-v7a`, `26.79 MB` `arm64-v8a`) dengan R8 *minification*. |
| **NFR-03** | Integritas & Konkurensi | Anti-duplikat (*idempotency ID*), `AsyncMutex` FIFO anti *race condition*, dan SQLite WAL Mode tahan listrik padam. |
| **NFR-04** | Keamanan | PIN PBKDF2-HMAC-SHA256 (10.000 iterasi), Rate Limiter 429 (5 gagal → blokir 15 menit), Auto-Lock 15 menit offline, enkripsi DB lokal Sembast. |
| **NFR-05** | Privasi Data | Kepatuhan UU PDP 27/2022, laporan harga agregat (*k-anonymity* ≥ 3 warga), *strip PII* pada respons estafet, dan verifikasi keaslian tanpa membuka PII. |
| **NFR-06** | Efisiensi Media | Kompresi foto lapangan maks. 1024px (~150–220 KB JPEG) disimpan terpisah di `data/media/` agar database SQLite tetap ringan. |

---

## 3. Arsitektur Sistem

### 3.1 Arsitektur High-Level (Hybrid Offline-First)

```mermaid
flowchart LR
    W["Warga Kampung (Tatap Muka)"]
    AG["Aplikasi Agen - Flutter Android (Sembast Terenkripsi)"]
    TK["Aplikasi Toko - Flutter Android (Pindai QR + Sembast)"]
    HUB["Hub Kecamatan - Dart Shelf (Store-and-Forward)"]
    EST["Paket Estafet .plg (Bluetooth / Quick Share / WA)"]
    SRV["Server Kantor - Dart Shelf + SQLite WAL + MediaStore"]
    KTR["Dashboard Kantor - RBAC 4 Peran (KEU / LOG / MUTU / MGR)"]

    W -->|"Setor hasil bumi & terima struk 58mm + SMS"| AG
    AG -->|"Antar kebutuhan pokok berlabel QR"| TK
    AG -->|"Wi-Fi / Hotspot (QR Pairing)"| SRV
    AG -->|"Jalur lokal distrik"| HUB
    AG -.->|"Area tanpa sinyal sama sekali"| EST
    TK -->|"Konfirmasi QR & mutu"| SRV
    TK -->|"Jalur lokal distrik"| HUB
    HUB -->|"Teruskan periodik"| SRV
    EST -.->|"Diimpor oleh Logistik / Manajer"| SRV
    SRV <-->|"REST API + Media + PDF/CSV"| KTR
```

### 3.2 Struktur Monorepo 3 Paket

| Paket | Teknologi | Tanggung Jawab Utama |
| :--- | :--- | :--- |
| **`papua_core/`** | Dart Murni (`^3.8.0`) | Domain model, rumus tarif zona terversi, PBKDF2 PIN, TTL sesi, `AsyncMutex`, sanitasi foto/GPS, Estafet `.plg` HMAC-SHA256, kriptografi privasi (Schnorr NIZKP & Encrypt-then-MAC), `CloudService`, `HubService`, MOV/Kinerja, CSV, & ESC/POS 58mm. |
| **`server/`** | Dart `shelf` + `sqlite3` (WAL) | REST API terautentikasi, RBAC 6 peran, `AuthRateLimiter`, `SqliteCloudStore` (WAL + auto-migrasi `cloud.json`), `MediaFileStore`, `AutoBackupManager` (14 hari), `StructuredFileLogger`, QR Pairing (`GET /pairing`), serta mode `--seed-demo` dan `--mode hub`. |
| **`app/`** | Flutter `3.x` + `sembast` | Aplikasi Android & Web dengan penyimpanan lokal terenkripsi (`papualogistik_enc.db` + auto-migrasi DB lama), UI kontras tinggi bermotif Noken, lampu indikator koneksi bulat ala BCA Mobile, pemindai QR, kamera/GPS, cetak Thermal 58mm, & Rekap PDF A4. |

---

## 4. Rancangan Peran & Hak Akses (RBAC — Separation of Duties)

Sistem memisahkan wewenang operasional menjadi **6 peran** untuk mencegah konflik kepentingan dan kecurangan internal:

| ID Standar | Peran | Wewenang Utama | Pembatasan Akses (HTTP `403`) |
| :--- | :--- | :--- | :--- |
| `AG01`, `AG02`, ... | **Agen Distribusi** (`agen`) | Registrasi warga, setor hasil bumi, kirim kebutuhan pokok, foto/GPS, cetak struk 58mm, SMS warga, cek keaslian, ekspor `.plg`. | Tidak dapat mengakses data agen lain atau endpoint kantor. |
| `TK01`, `TK02`, ... | **Toko Kampung** (`toko`) | Pindai QR kiriman, konfirmasi mutu & selisih fisik (foto/GPS), ekspor `.plg`. | Hanya dapat mengonfirmasi kiriman yang ditujukan ke tokonya sendiri. |
| `KEU01` | **Keuangan** (`keuangan`) | Buat, **Setujui**, **Tolak (dengan alasan)**, & tandai **Dibayar** Batch harian; inspeksi barang/GPS/foto bukti; ekspor CSV Pembayaran & Transaksi; lihat Kinerja (*read-only*). | Ditolak `403` untuk ubah tarif, master data, input mutu, audit, & backup/restore. |
| `LOG01` | **Logistik** (`logistik`) | Pantau status & filter kiriman, inspeksi foto/GPS kirim-terima, impor Paket Estafet `.plg`, ekspor CSV Transaksi, lihat Kinerja (*read-only*). | Ditolak `403` untuk batch pembayaran, ubah tarif, master data, & audit. |
| `MUTU01` | **Petugas Mutu** (`mutu`) | Input *Stock Opname* & biaya bulanan, pantau Dashboard Kinerja, telusuri **Audit Trail**, lihat Kiriman & Batch (*read-only*), ekspor CSV Kinerja & Audit. | Ditolak `403` untuk batch pembayaran, ubah tarif, master data, & backup/restore. |
| `MGR01` | **Manajer Koperasi** (`manajer`) | Akses penuh: Kinerja, Bayar, Kirim, Audit, penetapan **Tarif Zona**, CRUD Master Data & **PIN seluruh perangkat/staf**, Laporan Harga Agregat, Cetak PDF A4, Backup & Restore. | Memegang kendali tata kelola & audit penuh. |

---

## 5. Rancangan Basis Data & Penyimpanan

### 5.1 Entity Relationship Diagram (ERD)

```mermaid
erDiagram
    KAMPUNG ||--o{ WARGA : "domisili"
    KAMPUNG ||--o{ TOKO : "lokasi"
    KAMPUNG ||--o{ TRANSAKSI : "zona_tarif"
    AGEN ||--o{ WARGA : "dampingan"
    AGEN ||--o{ TRANSAKSI : "mencatat"
    WARGA ||--o{ TRANSAKSI : "setor_hasil_bumi"
    TOKO ||--o{ TRANSAKSI : "tujuan_kiriman"
    TRANSAKSI ||--o| KONFIRMASI : "diverifikasi_qr"
    BATCH_BAYAR ||--o{ TRANSAKSI : "membayar"
    TARIF_VERSI ||--o{ TRANSAKSI : "mengunci_tarif"

    KAMPUNG {
        string id PK
        string nama
        string distrik
        int zona
        bool aktif
    }
    BARANG {
        string id PK
        string nama
        string satuan
        double kgPerSatuan
        int harga
        string jenis
        bool aktif
    }
    AGEN {
        string id PK
        string nama
        string kampungIds
        bool aktif
    }
    TOKO {
        string id PK
        string nama
        string kampungId FK
        bool aktif
    }
    WARGA {
        string id PK
        string nama
        string kampungId FK
        string hp
        string agenId FK
        string komitmenPrivasi
    }
    TRANSAKSI {
        string id PK
        string jenis
        string agenId FK
        string kampungId FK
        string wargaId FK
        string tokoId FK
        int tarifVersi
        int tarif
        string status
        string batchId FK
        string gps
        string fotoId
    }
    KONFIRMASI {
        string id PK
        string kirimanId FK
        string tokoId FK
        bool sesuaiStandar
        string alasan
        string gps
        string fotoId
    }
    BATCH_BAYAR {
        string id PK
        datetime tanggal
        int total
        string status
        string penyetuju
        string alasanTolak
        datetime dibayar
    }
    TARIF_VERSI {
        int versi PK
        int biayaTetap
        string perKgZona
        string dibuatOleh
    }
```

### 5.2 Strategi Penyimpanan (Server & Perangkat)

1. **Server (`server/data/papualogistik.db` — SQLite WAL Mode):**
   - Konfigurasi: `PRAGMA journal_mode=WAL;`, `PRAGMA synchronous=NORMAL;`, `PRAGMA busy_timeout=5000;`.
   - Tabel: `meta`, `warga`, `transaksi`, `konfirmasi`, `batch_bayar`, `audit_log`, `sesi`, `pin_hash`, `diproses`.
   - Auto-migrasi otomatis dari berkas legacy `data/cloud.json` (diarsipkan menjadi `cloud.json.migrated`).
   - Berkas foto bukti disimpan terpisah di `server/data/media/<id>.jpg` agar ukuran database SQLite tetap kecil.
2. **Perangkat Android (`papualogistik_enc.db` — Sembast Terenkripsi):**
   - Store `kv` menyimpan pengaturan, cache master, sesi terverifikasi PIN, hash PIN lokal, dan kunci privasi perangkat.
   - Store `outbox_<perangkatId>` menyimpan antrean catatan offline secara berurutan dan atomik.
   - Dilindungi codec **Encrypt-then-MAC** (nonce acak per record) dengan auto-migrasi otomatis dari `papualogistik.db` versi lama (`v1.0.x`).

---

## 6. Rancangan Alur Proses Utama

### 6.1 Alur Setor Hasil Bumi Offline → Verifikasi & Pembayaran Keuangan

```mermaid
sequenceDiagram
    actor Warga
    participant Agen as Aplikasi Agen (Offline)
    participant DB as Sembast Lokal (Terenkripsi)
    participant Srv as Server Kantor (SQLite WAL)
    participant Keu as Keuangan (KEU01)

    Warga->>Agen: Setor kopi 4 kg di kampung (tanpa sinyal)
    Agen->>DB: Simpan transaksi + foto kompresi + GPS ke outbox
    Agen-->>Warga: Struk 58mm + Pratinjau SMS + Cek Keaslian Identitas
    Note over Agen,Srv: Masuk area Wi-Fi / Hotspot kantor
    Agen->>Srv: POST /sinkron (Bearer Token + X-Perangkat-Id + Idempotency ID)
    Srv->>Srv: AsyncMutex + simpan SQLite WAL + simpan JPEG di data/media/
    Srv-->>Agen: Diterima + perpanjang TTL sesi + master terbaru
    Agen->>DB: Hapus item outbox terkirim secara atomik
    Keu->>Srv: POST /batch & GET /media/fotoId
    Srv-->>Keu: Rincian barang, potongan zona, GPS, & foto bukti
    alt Data & Foto Valid
        Keu->>Srv: POST /batch/setujui & POST /batch/bayar
    else Data / Foto Bermasalah
        Keu->>Srv: POST /batch/tolak (dengan alasan)
        Srv->>Srv: Lepas batchId transaksi & catat di Audit Trail
    end
```

### 6.2 Siklus Hidup Batch Pembayaran (State Diagram)

```mermaid
stateDiagram-v2
    [*] --> menunggu : Staf buat batch harian (B-YYYYMMDD)
    menunggu --> disetujui : Kepala Keuangan klik Setujui
    menunggu --> ditolak : Kepala Keuangan klik Tolak (wajib alasan)
    ditolak --> [*] : Transaksi dilepas (batchId = null) -> boleh buat batch revisi (-R2)
    disetujui --> dibayar : Staf Keuangan tandai Dibayar
    dibayar --> [*] : Status final & tercatat di Audit Trail
```

### 6.3 Alur Kiriman Kebutuhan Pokok & Konfirmasi QR Toko

```mermaid
sequenceDiagram
    participant Agen as Agen (AG01)
    participant Toko as Toko Kampung (TK01)
    participant Srv as Server Kantor
    participant Log as Logistik (LOG01)

    Agen->>Agen: Catat kirim barang pokok + cetak label QR unik
    Agen->>Srv: Sinkron kiriman (+ foto & GPS kirim)
    Agen->>Toko: Antar fisik barang berlabel QR
    Toko->>Toko: Pindai QR label -> pilih Sesuai / Tidak Sesuai + foto & GPS
    Toko->>Srv: Sinkron konfirmasi penerimaan
    Log->>Srv: GET /kiriman (filter Semua / Belum Dipindai / Bermasalah)
    Srv-->>Log: Status ketepatan (batas <= 3 hari), GPS, & foto kirim/terima
```

---

## 7. Rancangan Antarmuka API (REST API)

Seluruh endpoint terproteksi mewajibkan header `Authorization: Bearer <token>`, `X-Perangkat-Id: <id>`, dan `X-App-Version: <semver>`.

| Metode & Path | Hak Akses | Fungsi |
| :--- | :--- | :--- |
| `GET /status` | Publik | Cek status server, mode (`cloud`/`hub`), `serverVersion`, & `minAppVersion`. |
| `GET /pairing` | Publik (LAN) | Halaman HTML QR Pairing otomatis berisi payload `{"url":"http://<IP>:8080"}`. |
| `GET /master`, `GET /auth/status` | Publik (LAN) | Mengunduh katalog master & status pendaftaran PIN (tanpa membocorkan hash). |
| `POST /auth/klaim-kantor` | Publik (Bootstrap) | Aktivasi PIN Manajer pertama (`MGR01`) saat server baru (dilindungi `kodeKlaim` & Rate Limiter). |
| `POST /auth/masuk` | Publik | Login dengan `pemilikId` + `pin` (server otomatis kenali peran; Rate Limit 5x → HTTP `429`). |
| `POST /auth/keluar` | Semua Sesi | Mengakhiri & mencabut token sesi aktif. |
| `POST /auth/pin` | `manajer` | Mengatur/mereset PIN Agen, Toko, atau 4 Staf Kantor + mencabut sesi lama. |
| `POST /sinkron` | `agen`, `toko` | Sinkronisasi *idempotent* outbox perangkat (warga, transaksi, konfirmasi, pembatalan). |
| `POST /estafet` | `manajer`, `logistik`, `agen`, `toko` | Meneruskan berkas **Paket Estafet (`.plg`)** bertanda tangan HMAC-SHA256 (*strip PII*). |
| `POST/PUT /master/{kampung,barang,agen,toko}` | `manajer` | CRUD & *soft-delete* (Aktif/Non-aktif) Master Data; nonaktif agen/toko langsung cabut sesi. |
| `GET /dashboard` | Semua Kantor | Mengambil data ringkasan operasional 30 hari & indikator kinerja. |
| `POST /input` | `mutu`, `manajer` | Memperbarui data *Stock Opname* gudang, transaksi di luar sistem, & biaya operasional. |
| `GET /batch`, `GET /batch/<id>/transaksi` | `keuangan`, `mutu`, `manajer` | Daftar batch pembayaran & rincian transaksi di dalam batch. |
| `POST /batch`, `/setujui`, `/tolak`, `/bayar` | `keuangan`, `manajer` | Siklus hidup batch pembayaran harian (termasuk penolakan beralasan & batch revisi). |
| `GET /kiriman` | `logistik`, `mutu`, `manajer` | Daftar kiriman beserta status konfirmasi QR toko & selisih hari. |
| `GET /audit` | `mutu`, `manajer` | Daftar **Audit Trail** (*append-only*) maksimal 1.000 entri terbaru. |
| `POST /tarif`, `GET /harga` | `manajer` | Penetapan versi Tarif Zona baru & laporan harga agregat (minimal 3 warga). |
| `GET /media/<nama>` | Semua Kantor | Mengunduh foto bukti JPEG/PNG dari `data/media/` (validasi nama file anti *path traversal*). |
| `GET /laporan/ekspor?jenis=...` | RBAC Kantor | Ekspor CSV ter-sanitasi anti *CSV injection* sesuai wewenang peran. |
| `GET /admin/backup`, `POST /admin/restore` | `manajer` | Unduh snapshot backup & pulihkan database dengan verifikasi checksum SHA-256. |

---

## 8. Rancangan Keamanan, Privasi & Ketahanan Data

1. **Autentikasi & Anti Brute-Force:** PIN di-hash dengan **PBKDF2-HMAC-SHA256** (10.000 iterasi, salt acak 16-byte) dan dibandingkan secara *constant-time*. `AuthRateLimiter` memblokir 15 menit (HTTP `429`) setelah 5 gagal, kebal *spoofing* `X-Forwarded-For`, dan melindungi entri blokir aktif dari *flooding eviction*.
2. **Keamanan Perangkat Lapangan:** Database lokal Sembast dienkripsi dengan **Encrypt-then-MAC** (nonce acak 128-bit), dilindungi **Auto-Lock PIN offline** setelah 15 menit di *background* dan saat *cold-start*.
3. **Privasi Warga (UU PDP 27/2022):** Persetujuan warga wajib dicentang saat pendaftaran, nomor HP disamarkan di audit log, laporan harga menerapkan ambang **minimal 3 warga**, dan verifikasi keaslian identitas warga di struk memakai **Schnorr NIZKP 1536-bit** (disajikan dengan bahasa awam *"Cek Keaslian Tanpa Buka Data Pribadi"*).
4. **Ketahanan Server:** SQLite WAL Mode, `AsyncMutex` FIFO pada seluruh penulisan, **Auto-Backup harian** saat startup & terjadwal (retensi 14 hari) di `data/backups/`, salinan pra-restore `.bak`, serta *structured daily logging* di `data/logs/` yang menyensor `pin`, `pinBaru`, `token`, dan `authorization`.

---

## 9. Rancangan Antarmuka Pengguna (UI/UX)

- **Identitas Visual:** Palet warna *Lembah Pegunungan Tengah* (Merah Tanah, Kayu Honai, Hijau Hutan, Emas) dengan ornamen grafis **Noken** (`NokenPatternHeader` & `NokenDivider`) berlatar kontras tinggi agar jelas di bawah sinar matahari lapangan.
- **Lampu Indikator Koneksi ala BCA Mobile:** Titik indikator bulat ringkas (`14dp`) di AppBar/header — **Hijau** (Terhubung & tersinkron), **Kuning** (Offline / antrean di HP), **Merah** (Gagal / lewat batas offline 7 hari) — yang membuka *bottom-sheet* detail & tombol sinkron cepat saat diketuk.
- **Layar Masuk Realistis:** Kartu Koneksi Server + **Pindai QR Server Laptop** yang dapat dilipat, diikuti form **ID Pengguna + PIN** (serta *bottom-sheet* Daftar Akun Demo khusus saat `!modeProduksi`).
- **Dashboard Kinerja Operasional:** Menampilkan ringkasan 30 hari real-time (total transaksi, grid 2×2 *Menunggu Bayar / Kiriman Berjalan / Antrean Hub / Kampung Aktif*, kartu Tarif & Komoditas Aktif, serta status Kesehatan Layanan).

---

## 10. Pengujian (QA/QC) & Rancangan Deployment

### 10.1 Hasil Verifikasi Otomatis (GitHub Actions CI)

| Paket | Analisis Statis | Automated Test | Cakupan Utama |
| :--- | :--- | :---: | :--- |
| **`papua_core`** | `dart analyze`: **0 issues** | **25 / 25 Lulus** | Tarif zona, PBKDF2, TTL sesi, `AsyncMutex`, tolak batch & revisi, sanitasi foto/GPS, Estafet `.plg` HMAC, Schnorr NIZKP, Encrypt-then-MAC, Hub, MOV, CSV, ESC/POS 58mm. |
| **`server`** | `dart analyze`: **0 issues** | **12 / 12 Lulus** | Alur HP → Hub → Cloud, RBAC 4 peran (HTTP `403`), Rate Limit `429` & anti-*eviction*, anti-*spoofing*, SQLite WAL & auto-migrasi, QR `/pairing`, `MediaFileStore`, `POST /estafet`, Auto-Backup & Restore SHA-256. |
| **`app`** | `flutter analyze`: **0 error, 0 warning** | **11 / 11 Lulus** | Transaksi offline, konfirmasi toko, peringatan offline 7 hari, alur widget Login ID+PIN hingga Struk & Pratinjau SMS, Auto-Lock PIN, enkripsi Sembast + auto-migrasi DB lama, verifikasi privasi, QR Pairing, Estafet `.plg`, & Rekap PDF. |
| **Total** | **0 error, 0 warning** | **48 / 48 Lulus (100%)** | **Terverifikasi otomatis di GitHub Actions CI** |

### 10.2 Paket Rilis & Opsi Deployment

- **APK Rilis Android `v1.3.1` (`minSdk = 23`):**
  - `app-armeabi-v7a-release.apk` (**23.25 MB**) — HP Android 32-bit / *low-end*
  - `app-arm64-v8a-release.apk` (**26.79 MB**) — HP Android 64-bit modern
  - `app-x86_64-release.apk` (**29.04 MB**) — Emulator / x86_64
- **Mode Deployment Operasional:**
  1. **Tahap Pilot (Lokal Kantor):** Menjalankan `server` di laptop kantor pada jaringan Wi-Fi/Hotspot lokal (sekali klik via `mulai_server_demo.bat` / `.sh`).
  2. **Tahap Skala Penuh (Hybrid Cloud + Hub):** Deploy binary `server` di **VPS Linux + Caddy/Nginx HTTPS** sebagai server pusat (`--mode cloud`), sementara laptop di tiap distrik berjalan sebagai **Hub Kecamatan** (`--mode hub --upstream https://...`) untuk menjamin operasional tetap berjalan saat internet distrik terputus.
