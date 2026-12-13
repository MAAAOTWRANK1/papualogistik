# UAT Checklist & Naskah Live Demo (5 Menit) — PapuaLogistik Digital v1.0.0

Dokumen ini digunakan sebagai panduan **User Acceptance Testing (UAT)** lapangan sekaligus alur **Live Demo 5 Menit** untuk penilaian Final Project MPPL.

---

## 1. Persiapan Sebelum Demo (1 Menit)

- [ ] Nyalakan **Hotspot HP Android** dan sambungkan laptop ke Hotspot tersebut.
- [ ] Jalankan [`mulai_server_demo.bat`](mulai_server_demo.bat) (Windows) atau `bash mulai_server_demo.sh` (Mac/Linux).
- [ ] Pastikan terminal menampilkan `Database SQLite (WAL)`, IP Hotspot laptop (`http://192.168.x.x:8080`), dan **ASCII QR Pairing**.
- [ ] *(Opsional)* Buka `http://localhost:8080/pairing` di browser laptop agar QR tampil besar di layar proyektor.
- [ ] Pastikan APK rilis `v1.0.0` (`app-arm64-v8a-release.apk` atau `app-armeabi-v7a-release.apk`) sudah terpasang di HP Android.

---

## 2. Tabel Skenario Uji Lapangan (UAT Checklist)

| No | Modul | Skenario Uji | Ekspektasi Hasil | Status |
| :---: | :--- | :--- | :--- | :---: |
| **UAT-01** | **SQLite WAL & Auto-Migrasi** | Nyalakan server di laptop saat `data/cloud.json` lama ada (atau database baru). | Server membuat `data/papualogistik.db` dalam mode `WAL`, memigrasikan `cloud.json` → `cloud.json.migrated` tanpa kehilangan data. | `[ ]` |
| **UAT-02** | **QR Pairing Instan** | Di layar awal HP, ketuk **Pindai QR Server Laptop** dan arahkan ke QR terminal / `/pairing`. | Kolom URL terisi otomatis (`http://192.168.x.x:8080`), daftar perangkat (Agen, Toko, Kantor) langsung termuat tanpa ketik IP manual. | `[ ]` |
| **UAT-03** | **Klaim PIN & CRUD Kantor** | Masuk **Dashboard kantor** → buat PIN Admin pertama → buka tab **Master › Agen** → atur PIN untuk `AG01` (atau tambah agen baru). | PIN tersimpan dalam hash PBKDF2, status agen berubah menjadi **PIN Aktif**. | `[ ]` |
| **UAT-04** | **Soft-Delete & Cabut Sesi** | Di tab **Master › Agen**, nonaktifkan satu akun agen yang sedang login. | Sesi HP agen tersebut langsung ditolak (`401/403`) saat mencoba sinkron; riwayat transaksi lama tetap utuh. | `[ ]` |
| **UAT-05** | **Transaksi Offline-First + Foto & GPS** | Matikan Wi-Fi/Hotspot (atau mode pesawat) di HP Agen → masuk **Setor Hasil Bumi** → pilih warga → pilih *Kopi biji* → ambil **Foto Bukti** & **Tag GPS** (opsional) → **Simpan dan Cetak**. | Transaksi tersimpan aman di Sembast lokal (≤ 3 menit), tampil **Struk Digital + QR**, dan masuk antrean `Outbox` tanpa error meski tanpa sinyal/GPS. | `[ ]` |
| **UAT-06** | **Cetak Struk Thermal 58mm** | Di layar Struk Digital, ketuk **Cetak Thermal 58mm (ESC/POS)** atau **Salin Teks Struk (RawBT / SMS)**. | Pratinjau struk 58mm + ukuran payload byte ESC/POS tampil; siap kirim ke printer Wi-Fi/LAN port `9100` atau salin ke clipboard. | `[ ]` |
| **UAT-07** | **Sinkronisasi Anti-Duplikat & Media** | Nyalakan kembali koneksi ke laptop → buka layar **Sinkron** → ketuk **Kirim catatan** (coba kirim ulang jika perlu). | Transaksi masuk ke SQLite server, foto bukti tersimpan di `server/data/media/`, dan kiriman ulang dikenali sebagai duplikat (tidak ganda). | `[ ]` |
| **UAT-08** | **Estafet Offline (`.plg`)** | Saat offline, di layar **Sinkron** ketuk **Ekspor Estafet (.plg)** → bagikan via Bluetooth/Quick Share → impor file `.plg` dari HP lain atau ikon folder di **Kantor**. | Server memverifikasi checksum SHA-256 paket `.plg`, meneruskan catatan ke Cloud, mencatat log `ESTAFET`, dan menolak paket yang dimodifikasi. | `[ ]` |
| **UAT-09** | **Konfirmasi QR Toko** | Login sebagai **Toko Kampung** → pindai QR label kiriman → pilih *Sesuai* / *Tidak sesuai* (+ alasan & foto/GPS opsional) → **Sinkron**. | Status kiriman terperbarui di Dashboard Kantor (`Kirim` & indikator `MOV`). | `[ ]` |
| **UAT-10** | **Batch Bayar, CSV, & Rekap PDF** | Di **Dashboard Kantor**: buat & setujui **Batch Bayar** (tab *Bayar*), ekspor **CSV** (tab *Master › Data*), lalu ketuk ikon **PDF** di AppBar. | Batch bayar tersimpan dengan audit trail; CSV terunduh rapi; PDF A4 siap cetak memuat Kop Koperasi, berat per distrik/kampung, batch bayar, MOV, dan tanda tangan pengurus. | `[ ]` |
| **UAT-11** | **Auto-Lock PIN (Offline)** | Biarkan aplikasi di *background* > 15 menit lalu buka kembali. | Layar terkunci otomatis (*Layar Terkunci Otomatis*) dan hanya terbuka dengan PIN lokal yang benar secara 100% offline. | `[ ]` |
| **UAT-12** | **Rate Limiter PIN (HTTP 429)** | Masukkan PIN salah **5 kali berturut-turut** pada akun yang sama di layar login. | Percobaan ke-6 diblokir sementara **15 menit** dengan HTTP `429` dan pesan sisa waktu tunggu; akun lain tetap bisa login normal. | `[ ]` |

---

## 3. Alur Live Demo 5 Menit (Naskah Presentasi)

1. **Menit 0:00 – 0:45 | Koneksi Instan QR Pairing & SQLite WAL**
   - Tunjukkan terminal server (`mulai_server_demo.bat`) yang berjalan dengan **SQLite WAL** dan **ASCII QR Code** (plus `http://localhost:8080/pairing`).
   - Di HP Android, ketuk **Pindai QR Server Laptop** → langsung terhubung tanpa ketik IP.
2. **Menit 0:45 – 1:30 | Keamanan PIN & CRUD Master Kantor**
   - Masuk **Dashboard Kantor**, tunjukkan pengaturan **PIN Perangkat** di tab **Master › Agen**, serta fitur aktif/non-aktif akun (*soft-delete*).
3. **Menit 1:30 – 2:45 | Skenario Offline-First Agen (Setor + Foto/GPS + Struk Thermal)**
   - Login sebagai **Agen (`AG01`)**, matikan sinyal/Wi-Fi HP.
   - Catat **Setor Hasil Bumi** (*Kopi biji*), tunjukkan perhitungan tarif zona otomatis, timer ≤ 3 menit, dan kartu **Bukti Fisik Lapangan (Foto & GPS)**.
   - Ketuk **Simpan dan Cetak** → tunjukkan **Struk Digital + QR Code** dan panel **Cetak Thermal 58mm (ESC/POS)**.
4. **Menit 2:45 – 3:45 | Sinkronisasi & Estafet Offline (`.plg`)**
   - Buka layar **Sinkron**: tunjukkan antrean `Outbox` yang aman di HP, demonstrasikan tombol **Ekspor Estafet (.plg)** (untuk kondisi tanpa sinyal berkepanjangan via Bluetooth/Quick Share).
   - Nyalakan kembali koneksi → ketuk **Kirim catatan** → tunjukkan data langsung masuk ke server laptop (dan foto tersimpan di `server/data/media/`).
5. **Menit 3:45 – 5:00 | Dashboard Kantor: MOV, Batch Bayar, Rekap PDF, & Keamanan**
   - Buka **Dashboard Kantor**: tampilkan 5 indikator **MOV**, proses **Batch Pembayaran**, **Ekspor CSV**, serta ketuk ikon **PDF** untuk menampilkan **Laporan Rekap Koperasi A4 Siap Cetak**.
   - Tutup dengan menunjukkan bukti **Rate Limiter (HTTP 429)** atau **Auto-Backup SHA-256** (`server/data/backups/`) serta hasil **38/38 automated tests passing**.
