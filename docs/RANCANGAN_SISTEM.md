# DOKUMEN RANCANGAN SISTEM & NILAI BISNIS
## PapuaLogistik Digital — Platform Distribusi Logistik & Hasil Bumi *Offline-First*

| Atribut | Keterangan |
| :--- | :--- |
| **Nama Sistem** | PapuaLogistik Digital |
| **Versi Rilis** | `v1.4.0` (Aplikasi Android `1.4.0+9` · Server `0.4.0`) |
| **Konteks Bisnis** | Koperasi Distribusi Hasil Bumi & Kebutuhan Pokok Pegunungan Tengah Papua (2.400 warga) |
| **Arsitektur Utama** | Hybrid *Offline-First*, *Hub Store-and-Forward*, & Estafet Berkas `.plg` |
| **Repositori** | https://github.com/MAAAOTWRANK1/papualogistik |
| **Tanggal Dokumen** | 15 Desember 2026 |

---

## 1. Konteks Bisnis & Proposisi Nilai (*Business Value*)

**PapuaLogistik Digital** tidak dirancang sekadar sebagai aplikasi pencatat transaksi, melainkan sebagai **infrastruktur rantai pasok dua arah (*two-way rural supply chain*)** yang menyelamatkan margin koperasi, mempercepat perputaran uang petani, dan membangun kepercayaan 2.400 warga di wilayah Pegunungan Tengah Papua.

### 1.1 Aliran Nilai Bisnis Dua Arah (*Two-Way Value Chain*)

```mermaid
flowchart LR
    subgraph HULU["Arus Hulu: Monetisasi Hasil Bumi Warga"]
        W1["2.400 Warga Petani (Kopi, Kakao, Ubi, Buah Merah)"]
        A1["Agen Distribusi (Timbang, Foto/GPS, Struk 58mm + SMS)"]
        K1["Koperasi - Keuangan (Verifikasi & Batch Bayar <= 7 Hari)"]
        W1 -->|"Setor hasil bumi"| A1
        A1 -->|"Data terverifikasi"| K1
        K1 -->|"Pembayaran tepat waktu & transparan"| W1
    end

    subgraph HILIR["Arus Hilir: Pemerataan Kebutuhan Pokok"]
        K2["Gudang Koperasi (Beras, Gula, Minyak, Garam, Sabun)"]
        L2["Logistik & Agen (Tarif Zona Terukur + Label QR)"]
        T2["Toko Kampung (Pindai QR & Konfirmasi Mutu <= 3 Hari)"]
        K2 -->|"Kirim berlabel QR"| L2
        L2 -->|"Tiba sesuai standar"| T2
    end
```

### 1.2 Akar Masalah Bisnis & Nilai Ekonomi yang Diciptakan

| Masalah Bisnis Saat Ini (*As-Is*) | Dampak Kerugian Bisnis | Solusi Sistem (*To-Be*) | Nilai Bisnis & Dampak Terukur |
| :--- | :--- | :--- | :--- |
| **Selisih catatan 14%** akibat rekap manual (*spreadsheet* & WhatsApp) | Kebocoran kas & stok koperasi, sengketa nominal dengan warga, laporan sulit diaudit | Pencatatan digital *offline-first* (Sembast), validasi otomatis, anti-duplikat, *Stock Opname* Mutu, & *Audit Trail* | Menekan selisih catatan menjadi **≤ 5%**, langsung menyelamatkan margin koperasi & akurasi buku kas |
| **Pembayaran warga memakan waktu 14 hari** karena persetujuan manual lambat | Petani kecil kesulitan likuiditas & berisiko beralih menjual hasil bumi ke tengkulak luar | Monitoring real-time & **Batch Pembayaran Harian** (Verifikasi Foto/GPS → Setujui / Tolak → Bayar) | Mempercepat pencairan **2× lipat (≤ 7 hari)**, meningkatkan loyalitas & retensi 2.400 anggota |
| **17% pengiriman tidak memenuhi standar** (terlambat/rusak/kurang) & sulit dilacak | Biaya *spoilage/shrinkage* tinggi pada jalur logistik pegunungan yang mahal | **Label QR unik per kiriman**, pemindaian & konfirmasi mutu oleh **Toko Kampung**, serta foto + GPS kirim/terima | Menekan kegagalan kiriman menjadi **≤ 10%** & menghadirkan akuntabilitas per kiriman |
| **39% wilayah koneksi tidak stabil** (*blank spot* & cuaca) | Sistem online biasa lumpuh; agen kembali ke catatan kertas sehingga kebocoran terulang | Arsitektur **Offline-First (tahan 7–30 hari)**, **Hub Kecamatan**, & **Estafet Berkas `.plg`** via Bluetooth/Quick Share | **Kontinuitas bisnis 100%** tanpa bergantung sinyal internet di kampung |
| **Warga tidak memiliki smartphone memadai & literasi beragam** | Proyek digital gagal adopsi jika warga diwajibkan membeli HP baru | Model ***Assisted Service*** melalui Agen & Toko + **Struk Thermal 58mm** + **Pratinjau SMS Warga** + UI kontras tinggi | ***Zero-CAPEX* bagi warga**; investasi perangkat hanya pada agen & toko menggunakan HP *low-end* (`minSdk 23`) |
| **Tarif angkut kurang transparan & kekhawatiran kebocoran data harga** | Ketidakpercayaan warga terhadap potongan ongkos & risiko *price discrimination* | **Formula tarif zona terversi** tercetak di struk, **laporan harga agregat (≥ 3 warga)**, & **cek keaslian tanpa buka data pribadi** | **Kepercayaan (*trust*) sebagai keunggulan koperasi** & kepatuhan penuh **UU PDP No. 27/2022** |
| **Risiko *fraud* internal & agen berbohong soal penyerahan tunai** | Agen mengklaim sudah menyerahkan uang ke warga yang tidak punya akun/aplikasi, padahal uang belum diterima | **Pemisahan 4 peran kantor (RBAC)** + pilihan metode bayar (**Transfer Rekening** / **Tunai via Agen**) dengan **Kode Klaim 6-Digit Warga (OTP)** + **Foto Bukti & GPS Serah Terima** | Menutup total celah agen berbohong sekaligus memastikan nominal diterima warga 100% utuh |

### 1.3 Efisiensi Biaya Kepemilikan (*Total Cost of Ownership / TCO*) & Batasan Ruang Lingkup

- **Biaya Infrastruktur Awal Rp 0/bulan (Tahap Pilot):** Server berjalan langsung di laptop koperasi yang sudah ada (Dart Shelf + SQLite WAL, tanpa lisensi database berbayar & tanpa ketergantungan cloud).
- **Skalabilitas Hemat Biaya (Tahap Ekspansi):** Saat koperasi berkembang lintas kabupaten, backend yang sama langsung bisa dipasang di VPS Linux (~Rp 50–100 ribu/bulan + Caddy HTTPS) dengan laptop distrik berfungsi sebagai Hub lokal—tanpa tulis ulang kode.
- **Disiplin Ruang Lingkup (*Out of Scope* v1.x):** Demi menjaga *Return on Investment* (ROI), kecepatan adopsi, dan kestabilan di HP *low-end*, fitur berikut sengaja **tidak** dibangun di fase awal: *aplikasi mandiri warga, prediksi stok berbasis machine learning, pelacakan penerbangan perintis real-time, dan integrasi payment gateway/perbankan*.

---

## 2. Transformasi Proses Bisnis (*As-Is* vs *To-Be*) & Pemetaan Arsitektur

### 2.1 Perbandingan Alur Bisnis Utama

| Tahap Bisnis | Proses Lama (*As-Is* — Manual) | Proses Baru (*To-Be* — PapuaLogistik Digital) |
| :--- | :--- | :--- |
| **1. Penerimaan Setor Warga** | Dicatat di buku tulis, tarif dihitung manual (rawan beda antar agen), warga tidak pegang rincian tarif zona. | Agen catat di HP (offline), tarif zona otomatis terkunci, ambil foto timbangan & GPS, cetak **Struk 58mm + Pratinjau SMS**. |
| **2. Pelaporan ke Kantor** | Agen kirim foto catatan lewat WhatsApp saat dapat sinyal; staf mengetik ulang ke *spreadsheet* (selisih **14%**). | Sinkronisasi atomik 1-klik (QR Pairing / Hub / Estafet `.plg`), anti-duplikat, langsung masuk SQLite WAL kantor (**≤ 5%**). |
| **3. Verifikasi & Pembayaran** | Persetujuan manual berjenjang tanpa bukti fisik terstruktur; warga menunggu hingga **14 hari**. | Keuangan buka **Batch Harian**, cek barang, GPS (tautan Maps), & **Foto Bukti**, lalu klik **Setujui / Tolak** → cair **≤ 7 hari**. |
| **4. Distribusi ke Toko** | Barang dikirim tanpa pelacakan per resi; kerusakan/keterlambatan baru ketahuan saat komplain (**17%** tak standar). | Kiriman berlabel **QR unik**; Toko Kampung pindai QR, lapor mutu + foto terima; Logistik pantau real-time (**≤ 10%**). |
| **5. Evaluasi Pengurus** | Rekap laporan pengurus butuh berhari-hari menyatukan file Excel. | Dashboard **Kinerja Operasional 30 Hari** real-time, **Laporan Harga Agregat**, ekspor CSV, & **Rekap PDF A4** sekali klik. |

### 2.2 Matriks Keterkaitan Keputusan Teknis terhadap Nilai Bisnis (*Business-to-Architecture Traceability*)

| Keputusan Arsitektur / Teknis | Alasan & Nilai Bisnis di Baliknya |
| :--- | :--- |
| **Monorepo 1 Logika Inti (`papua_core`)** | Rumus tarif zona & validasi transaksi di HP dan Server identik 100%, menghilangkan sengketa hitung antara agen, warga, dan keuangan. |
| **Offline-First Sembast + Estafet `.plg`** | Transaksi tetap menghasilkan nilai ekonomi meski menara BTS mati berhari-hari; kurir perintis dapat membawa berkas `.plg` ber-HMAC tanpa risiko pemalsuan. |
| **RBAC 4 Peran Kantor + Hak Tolak Batch** | Menjamin tata kelola koperasi (*good cooperative governance*): pencatat, pengirim, pemeriksa gudang, dan pencair dana saling mengawasi (*checks & balances*). |
| **Agen Tidak Membayar Tunai Langsung** | Menghilangkan risiko keamanan fisik membawa uang tunai jutaan rupiah di pegunungan sekaligus mencegah transaksi fiktif sebelum verifikasi bukti foto/GPS. |
| **APK Split-per-ABI (`23,25 MB`, `minSdk 23`)** | Memastikan koperasi tidak perlu membeli HP mahal; HP Android 6.0+ ber-RAM kecil milik agen tetap berjalan lancar dan hemat baterai. |
| **SQLite WAL + Auto-Backup SHA-256** | Mencegah kehilangan catatan keuangan saat listrik kantor padam mendadak atau laptop rusak—melindungi aset data koperasi jangka panjang. |

---

## 3. Spesifikasi Kebutuhan Sistem

### 3.1 Kebutuhan Fungsional (Functional Requirements)

| Kode | Modul | Deskripsi Kebutuhan | Nilai Bisnis Terkait |
| :--- | :--- | :--- | :--- |
| **FR-01** | Autentikasi & RBAC | Login memakai **ID Pengguna + PIN (4–8 digit)**; server otomatis mengenali 6 peran & membatasi wewenang (HTTP `403`). | Mencegah akses tidak sah & konflik kepentingan internal. |
| **FR-02** | QR Pairing Instan | Server mendeteksi IP Wi-Fi/Hotspot fisik & mencetak QR Pairing (`GET /pairing`); HP pindai QR tanpa ketik IP manual. | Menurunkan hambatan teknis & kesalahan konfigurasi staf lapangan. |
| **FR-03** | Registrasi Warga | Agen mendaftarkan warga offline dengan persetujuan UU PDP 27/2022 & pembuatan kode komitmen privasi otomatis. | Mempercepat pendataan 2.400 warga secara patuh regulasi. |
| **FR-04** | Transaksi Offline | Pencatatan **Setor Hasil Bumi** & **Kirim Pokok** offline dengan tarif zona otomatis, foto bukti terkompresi, & GPS. | Menjaga transaksi berjalan 100% di area *blank spot*. |
| **FR-05** | Struk, QR & SMS | Cetak thermal 58mm (ESC/POS), label QR unik, pratinjau SMS warga, & tombol cek keaslian identitas tanpa buka data pribadi. | Transparansi langsung ke warga & membangun kepercayaan anggota. |
| **FR-06** | Konfirmasi Toko | Toko Kampung memindai QR kiriman & mengonfirmasi mutu penerimaan (sesuai/tidak sesuai + alasan + foto + GPS). | Menekan kiriman bermasalah & mempercepat klaim selisih. |
| **FR-07** | Sinkron & Estafet | Sinkronisasi *idempotent* anti-duplikat via Wi-Fi/Hotspot, Hub Kecamatan, atau berkas **Estafet `.plg`** ber-HMAC. | Memastikan tidak ada pembayaran ganda maupun data hilang. |
| **FR-08** | Batch & Serah Tunai | Keuangan memilih metode bayar (**Transfer Rekening** atau **Tunai via Agen**). Untuk **Tunai**, server membuat tugas **Serah Terima Tunai** di HP Agen dengan **kode klaim 6-digit warga** (verifikasi hash offline), wajib foto/GPS, & tombol **Tandai Sengketa**. | Mencegah agen berbohong sudah membayar warga yang tidak memiliki akun aplikasi. |
| **FR-09** | Pemantauan Kiriman | Logistik memantau ketepatan kirim (filter *Semua / Belum Dipindai / Bermasalah*), foto kirim/terima, & salin Google Maps GPS. | Mengontrol SLA distribusi (≤ 3 hari) & mempercepat penanganan kendala. |
| **FR-10** | Mutu, Stok & Audit | Petugas Mutu & Logistik mengelola **Kartu Stok Gudang** (saldo real-time, stok masuk/opname, & peringatan stok menipis), *Stock Opname*, & **Audit Trail**. | Mengukur selisih stok fisik vs digital & mencegah kekosongan barang pokok. |
| **FR-11** | Master Data & Tarif | Manajer mengelola CRUD & status Aktif/Non-aktif Kampung, Barang, Agen, Toko, versi Tarif Zona, serta PIN agen/toko/4 staf kantor. | Fleksibilitas penyesuaian harga komoditas & tata kelola akun cepat. |
| **FR-12** | Laporan & Cadangan | Ekspor CSV sesuai peran, cetak **Rekap PDF A4**, **Laporan Harga Agregat (≥ 3 warga)**, serta Backup & Restore SHA-256. | Mempercepat pertanggungjawaban pengurus & ketahanan data bisnis. |

### 3.2 Kebutuhan Non-Fungsional (Non-Functional Requirements)

| Kode | Kategori | Target Terukur |
| :--- | :--- | :--- |
| **NFR-01** | Ketahanan Offline | Peringatan offline hari ke-5, kritis hari ke-7, sesi perangkat lapangan & toleransi server hingga 30 hari. |
| **NFR-02** | Kompatibilitas Perangkat | Android 6.0+ (`minSdk = 23`), APK *split-per-ABI* (`23.25 MB` `armeabi-v7a`, `26.79 MB` `arm64-v8a`), R8 *minification*. |
| **NFR-03** | Integritas & Konkurensi | Idempotency ID, `AsyncMutex` FIFO pada seluruh penulisan server, dan SQLite WAL Mode (*ACID* tahan listrik padam). |
| **NFR-04** | Keamanan | PBKDF2-HMAC-SHA256 (10.000 iterasi), Rate Limiter 429 (5 gagal → blokir 15 menit), Auto-Lock 15 menit offline, enkripsi DB lokal. |
| **NFR-05** | Privasi Data | Kepatuhan UU PDP 27/2022, *k-anonymity* harga (≥ 3 warga), *strip PII* estafet, verifikasi keaslian tanpa buka PII. |
| **NFR-06** | Efisiensi Media | Foto dikompresi maks. 1024px (~150–220 KB JPEG) disimpan terpisah di `data/media/` agar SQLite tetap cepat. |

---

## 4. Arsitektur Sistem & Peran Pengguna

### 4.1 Arsitektur High-Level (Hybrid Offline-First)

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

### 4.2 Matriks RBAC (*Separation of Duties* — 6 Peran)

| ID Standar | Peran | Wewenang Utama | Pembatasan Akses (HTTP `403`) |
| :--- | :--- | :--- | :--- |
| `AG01`, `AG02` | **Agen Distribusi** | Registrasi warga, setor hasil bumi, kirim pokok, foto/GPS, struk 58mm, SMS, cek keaslian, ekspor `.plg`. | Tidak bisa akses data agen lain atau endpoint kantor. |
| `TK01`, `TK02` | **Toko Kampung** | Pindai QR kiriman, konfirmasi mutu (foto/GPS), ekspor `.plg`. | Hanya bisa konfirmasi kiriman untuk tokonya sendiri. |
| `KEU01` | **Keuangan** | Buat, **Setujui**, **Tolak (dengan alasan)**, & tandai **Dibayar** Batch harian; cek barang/GPS/foto; ekspor CSV Keuangan; Kinerja (*read-only*). | Ditolak `403` untuk ubah tarif, master data, input mutu, audit, & backup. |
| `LOG01` | **Logistik** | Pantau & filter kiriman, kelola **Stok Gudang & Kartu Stok**, cek foto/GPS, impor `.plg`, ekspor CSV Transaksi, Kinerja (*read-only*). | Ditolak `403` untuk batch pembayaran, ubah tarif, master data, & audit. |
| `MUTU01` | **Petugas Mutu** | Input *Stock Opname* & biaya bulanan, kelola **Kartu Stok**, pantau Kinerja, telusuri **Audit Trail**, ekspor CSV Kinerja & Audit. | Ditolak `403` untuk batch pembayaran, ubah tarif, master data, & backup. |
| `MGR01` | **Manajer Koperasi** | Akses penuh: Kinerja, Bayar, Kirim, **Stok & Batas Minimum**, Audit, **Tarif Zona**, CRUD Master & **PIN staf**, Harga Agregat, PDF A4, Backup. | Pemegang kendali tata kelola & audit penuh. |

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
    BARANG ||--o{ MUTASI_STOK : "kartu_stok"
    BATCH_BAYAR ||--o{ TRANSAKSI : "membayar"
    BATCH_BAYAR ||--o{ PENYERAHAN_TUNAI : "pencairan_tunai"
    PENYERAHAN_TUNAI {
        string id PK
        string batchId FK
        string agenId FK
        string wargaId FK
        int nominal
        string status
        string kodeHash
        bool terverifikasiKode
        string gps
        string fotoId
    }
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
        double stokMinimum
        bool aktif
    }
    MUTASI_STOK {
        string id PK
        string barangId FK
        string jenis
        double qty
        double saldoSetelah
        string keterangan
        string oleh
        datetime waktu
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
   - `PRAGMA journal_mode=WAL; PRAGMA synchronous=NORMAL; PRAGMA busy_timeout=5000;` (tahan mati listrik & cepat).
   - Tabel: `meta`, `warga`, `transaksi`, `konfirmasi`, `batch_bayar`, `audit_log`, `sesi`, `pin_hash`, `diproses`.
   - Foto bukti disimpan terpisah di `server/data/media/<id>.jpg`; auto-migrasi otomatis dari `cloud.json` lama.
2. **Perangkat Android (`papualogistik_enc.db` — Sembast Terenkripsi):**
   - Store `kv` (pengaturan, cache master, sesi, hash PIN lokal) dan `outbox_<perangkatId>` (antrean transaksi offline atomik).
   - Codec **Encrypt-then-MAC** (nonce acak per record) + auto-migrasi otomatis dari database versi lama (`v1.0.x`).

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
| `GET /status`, `GET /pairing` | Publik (LAN) | Cek status/versi server & halaman QR Pairing otomatis. |
| `GET /master`, `GET /auth/status` | Publik (LAN) | Unduh katalog master & status pendaftaran PIN. |
| `POST /auth/klaim-kantor` | Publik (Bootstrap) | Aktivasi PIN Manajer pertama (`MGR01`) saat server baru. |
| `POST /auth/masuk`, `/auth/keluar` | Publik / Sesi | Login otomatis dari ID + PIN (Rate Limit 5× → `429`) & keluar sesi. |
| `POST /auth/pin` | `manajer` | Atur/reset PIN Agen, Toko, & 4 Staf Kantor + cabut sesi lama. |
| `POST /sinkron` | `agen`, `toko` | Sinkronisasi *idempotent* outbox perangkat. |
| `POST /estafet` | `manajer`, `logistik`, `agen`, `toko` | Impor **Paket Estafet (`.plg`)** bertanda tangan HMAC-SHA256 (*strip PII*). |
| `POST/PUT /master/{kampung,barang,agen,toko}` | `manajer` | CRUD & Aktif/Non-aktif Master Data (nonaktif langsung cabut sesi). |
| `GET /dashboard`, `POST /input` | Kantor / `mutu`, `manajer` | Dashboard Kinerja 30 hari & input *Stock Opname* / biaya bulanan. |
| `GET /stok`, `/stok/mutasi`, `POST /stok/mutasi`, `/stok/minimum` | Kantor / `logistik`, `mutu`, `manajer` | Saldo stok gudang real-time, kartu stok, mutasi masuk/opname, & batas minimum. |
| `GET/POST /batch`, `/setujui`, `/tolak`, `/bayar` | `keuangan`, `manajer` | Siklus hidup batch pembayaran (termasuk pilihan metode `tunai`/`rekening` & tolak beralasan). |
| `GET /serah-tunai`, `POST /serah-tunai/<id>/sengketa` | `keuangan`, `mutu`, `manajer` | Pantau status penyerahan tunai agen ke warga, lihat foto/GPS, & tandai sengketa. |
| `GET /kiriman`, `GET /audit` | RBAC Kantor | Daftar kiriman (konfirmasi QR) & **Audit Trail** (*append-only*). |
| `POST /tarif`, `GET /harga` | `manajer` | Penetapan versi Tarif Zona baru & laporan harga agregat (≥ 3 warga). |
| `GET /media/<nama>` | Semua Kantor | Unduh foto bukti JPEG/PNG dari `data/media/` (anti *path traversal*). |
| `GET /laporan/ekspor?jenis=...` | RBAC Kantor | Ekspor CSV ter-sanitasi anti *CSV injection* sesuai peran. |
| `GET /admin/backup`, `POST /admin/restore` | `manajer` | Snapshot backup & pemulihan database ber-checksum SHA-256. |

---

## 8. Rancangan Keamanan, Privasi, UI/UX, & Kualitas

### 8.1 Keamanan & Ketahanan Data (*Defense-in-Depth*)
- **Autentikasi & Anti Brute-Force:** PIN di-hash **PBKDF2-HMAC-SHA256** (10.000 iterasi), validasi *constant-time*, `AuthRateLimiter` (5 gagal → blokir 15 menit HTTP `429`, anti *X-Forwarded-For spoofing* & anti *flooding eviction*).
- **Keamanan Perangkat:** Enkripsi database lokal Sembast (**Encrypt-then-MAC** + auto-migrasi), **Auto-Lock PIN offline** setelah 15 menit *background* & saat *cold-start*.
- **Privasi Warga (UU PDP 27/2022):** Persetujuan pencatatan, nomor HP disamarkan di log, **Laporan Harga Agregat (≥ 3 warga)**, dan verifikasi keaslian identitas tanpa membuka PII (**Schnorr NIZKP 1536-bit** dengan bahasa awam di UI).
- **Ketahanan Server:** SQLite WAL Mode, `AsyncMutex` FIFO, **Auto-Backup harian** saat startup & terjadwal (retensi 14 hari), salinan pra-restore `.bak`, & *structured daily log* dengan redaksi kredensial.

### 8.2 Prinsip UI/UX Lapangan
- **Identitas Visual:** Palet warna *Lembah Pegunungan Tengah* bermotif **Noken** berkontras tinggi untuk keterbacaan di luar ruangan.
- **Lampu Indikator Koneksi ala BCA Mobile:** Titik indikator bulat (`14dp`) Hijau/Kuning/Merah di AppBar dengan *bottom-sheet* detail & tombol sinkron cepat.
- **Layar Masuk & Dashboard Operasional:** Login realistis ID Pengguna + PIN, serta Dashboard **Kinerja** kontekstual per peran (arus kas 30 hari, total tonase kg, rekap per distrik, top komoditas, kinerja agen lapangan, peringatan stok menipis, kartu tarif aktif, & kesehatan layanan).

### 8.3 Pengujian QA/QC & Strategi Deployment

| Paket | Analisis Statis | Automated Test | Cakupan Utama |
| :--- | :--- | :---: | :--- |
| **`papua_core`** | `dart analyze`: **0 issues** | **27 / 27 Lulus** | Tarif zona, PBKDF2, TTL sesi, `AsyncMutex`, tolak batch & revisi, **skema bayar Tunai/Rekening & anti-fraud OTP warga**, **Kartu Stok gudang**, sanitasi foto/GPS, Estafet `.plg`, Schnorr NIZKP, Encrypt-then-MAC, Hub, Kinerja, CSV, ESC/POS 58mm. |
| **`server`** | `dart analyze`: **0 issues** | **12 / 12 Lulus** | Alur HP → Hub → Cloud, RBAC 4 peran (`403` termasuk `/stok/mutasi` & `/serah-tunai`), Rate Limit `429` & anti-*eviction*, SQLite WAL & auto-migrasi, QR `/pairing`, `MediaFileStore`, `POST /estafet`, Auto-Backup & Restore SHA-256. |
| **`app`** | `flutter analyze`: **0 error, 0 warning** | **11 / 11 Lulus** | Transaksi offline, konfirmasi toko, peringatan 7 hari, widget Login ID+PIN → Struk & Pratinjau SMS, Auto-Lock, Sembast terenkripsi + auto-migrasi, privasi, QR Pairing, `.plg`, & PDF. |
| **Total** | **0 error, 0 warning** | **50 / 50 Lulus (100%)** | **Terverifikasi otomatis di GitHub Actions CI** |

- **Paket Rilis APK `v1.3.1` (`minSdk = 23`):** `23.25 MB` (`armeabi-v7a` 32-bit *low-end*), `26.79 MB` (`arm64-v8a` 64-bit), `29.04 MB` (`x86_64`).
- **Jalur Deployment:** Mulai **Tahap Pilot** di laptop koperasi (Rp 0 biaya cloud, sekali klik `mulai_server_demo.bat`), lalu naik ke **Tahap Skala Penuh** memakai **VPS Linux + Caddy HTTPS** (server pusat) dipadukan laptop distrik sebagai **Hub Store-and-Forward** tanpa ubah kode.
