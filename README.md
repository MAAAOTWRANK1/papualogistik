# PapuaLogistik Digital

Prototipe aplikasi untuk Final Project MPPL, studi kasus PapuaLogistik Digital
(Varian C, distribusi kebutuhan pokok). Aplikasi ini mengikuti dokumen
*Rancangan Sistem PapuaLogistik Digital*: arsitektur hybrid offline-first
(kampung, hub kecamatan, cloud), warga dilayani lewat agen, satu sumber data
di cloud dengan audit trail, dan data mengalir periodik (store and forward)
dengan batch pembayaran harian.

Semua nama orang, kampung, harga, dan angka transaksi adalah **data contoh**.

## Isi repositori

| Folder | Isi |
|---|---|
| `app/` | Aplikasi Flutter (Android, juga bisa di-build ke web untuk demo). Tiga peran: agen, toko kampung, kantor. |
| `papua_core/` | Logika inti dalam Dart murni: model data, formula tarif, sinkronisasi anti-duplikat, validasi cloud, batch bayar, indikator MOV. Dipakai bersama oleh aplikasi dan server. |
| `server/` | Server REST (Dart + shelf). Bisa jalan sebagai **cloud** (data resmi) atau **hub kecamatan** (store and forward ke cloud). |

## Fitur yang dibuat (kebutuhan Must dan Should, Soal 5)

| Kebutuhan | Di mana |
|---|---|
| Registrasi warga dan lokasi | Agen › Warga › *Warga baru* (dengan persetujuan UU 27/2022) |
| Pencatatan transaksi offline | Agen › *Setor hasil bumi* / *Kirim ke toko*. Tersimpan di HP (sembast), tetap jalan tanpa sinyal |
| Antarmuka bergambar, target ≤3 menit | Kartu barang bergambar, tombol besar, penghitung waktu di layar transaksi |
| Label QR | Struk dan label kiriman berisi QR (`PLG\|kirim\|ID\|TOKO`) |
| Sinkronisasi | Layar *Sinkron*: HP → hub → cloud. ID unik per transaksi; kiriman ulang dikenali sebagai duplikat |
| Offline 7 hari | Peringatan mulai hari ke-5 tanpa sinkron, merah di hari ke-7 |
| Formula tarif transparan | `tarif = biaya tetap + (berat dibulatkan ke atas) × tarif per kg zona`, dicetak di struk, dihitung ulang di cloud |
| Ketepatan kirim | Toko › *Barang datang: pindai QR* › sesuai / tidak sesuai (+ alasan). Terlambat >3 hari dihitung tidak standar |
| Monitoring dan batch pembayaran | Kantor › *Bayar*: buat batch harian → setujui → tandai dibayar |
| Laporan indikator MOV | Kantor › *MOV*: 5 indikator MOV + 2 indikator pendukung, 30 hari terakhir |
| Audit trail | Kantor › *Audit*: log hanya-tambah (sinkron, transaksi, tolak, duplikat, batal, tarif, batch) |
| Akses berbasis peran | Agen hanya melihat warga/transaksinya; toko hanya kirimannya; cloud menolak data atas nama pihak lain |
| Data tidak diubah setelah sinkron | Pembatalan dicatat sebagai catatan baru (tekan lama transaksi di Riwayat) |
| Struk cetak dan SMS (Should) | Struk tampil di layar; SMS disimulasikan sebagai entri `SMS` di audit (nomor disamarkan) |
| Harga hanya agregat | Kantor › *Tarif*: harga per kampung, kelompok <3 warga disembunyikan |

## Menjalankan aplikasi

Butuh [Flutter](https://docs.flutter.dev/get-started/install) versi 3.50 atau lebih baru
(dikembangkan dengan Flutter 3.50.2 / Dart 3.14) dan Android Studio + Android SDK.

```bash
cd app
flutter pub get
flutter run            # ke emulator atau HP Android yang tersambung
```

### Build APK

```bash
cd app
flutter build apk --release
# hasil: app/build/app/outputs/flutter-apk/app-release.apk
```

Salin APK ke HP lalu pasang (izinkan "instal dari sumber tidak dikenal").
APK ini memakai kunci debug, cukup untuk demo dan tugas.

### Mode demo vs mode server

Saat pertama dibuka, pilih **Koneksi**:

* **Demo**: hub dan cloud berjalan di dalam aplikasi. Tidak perlu server.
  Sinyal bisa dimatikan dengan mengetuk pita di atas layar. Menu ⚙ berisi
  *Majukan waktu 1 hari* dan *Reset data demo*.
* **Server**: isi URL hub atau cloud. Dari emulator Android, laptop diakses
  lewat `http://10.0.2.2:8080`. Dari HP sungguhan, pakai IP laptop di jaringan
  yang sama, mis. `http://192.168.1.10:8080`.

## Menjalankan server

```bash
cd server
dart pub get
# Cloud (data disimpan di data/cloud.json, diisi data contoh 30 hari)
dart run bin/server.dart --mode cloud --port 8080
# Hub kecamatan: menampung data agen, meneruskan ke cloud tiap 60 detik
dart run bin/server.dart --mode hub --port 8081 --upstream http://localhost:8080 --interval 60
```

Opsi `--kunci RAHASIA` (atau variabel `PLG_KUNCI`) mewajibkan header
`Authorization: Bearer RAHASIA`. Isi kunci yang sama di aplikasi.

Endpoint cloud: `GET /status`, `GET /master`, `POST /sinkron`, `GET /dashboard`,
`POST /input`, `GET|POST /batch`, `POST /batch/{id}/setujui`,
`POST /batch/{id}/bayar`, `GET /batch/{id}/transaksi`, `GET /kiriman`,
`GET /audit`, `POST /tarif`, `GET /harga`. Hub: `GET /status`, `GET /master`,
`POST /sinkron`, `POST /teruskan`.

## Pengujian

```bash
cd papua_core && dart test     # 10 tes: tarif, anti-duplikat, RBAC, hub, batch, MOV
cd server && dart test         # 3 tes: alur HTTP HP → hub → cloud → batch bayar
cd app && flutter test         # 5 tes: offline, putus koneksi, toko, peringatan 7 hari, alur layar
```

## Skenario demo untuk presentasi (±5 menit)

1. Pilih **Demo**, masuk sebagai agen **Yosep Wenda**.
2. Ketuk pita hijau sampai menjadi abu-abu (**tanpa sinyal**).
3. *Setor hasil bumi* › pilih warga › ketuk Kopi biji beberapa kali. Tunjukkan
   tarif muncul otomatis dengan rumusnya dan penghitung waktu. *Simpan dan cetak*.
4. *Kirim ke toko* › Toko Kurima Jaya › Beras 2 › simpan. Label QR tampil.
5. *Sinkron* › gagal karena tanpa sinyal, data tetap di HP. Nyalakan sinyal,
   coba *Simulasi: koneksi putus di tengah kirim*, lalu kirim lagi: cloud
   melaporkan kiriman ulang sebagai duplikat, tidak ada data ganda.
6. ⚙ › *Ganti peran* › **Toko Kurima Jaya** › kiriman beras muncul › konfirmasi
   *Tidak sesuai* (barang rusak) › Sinkron.
7. ⚙ › *Ganti peran* › **Dashboard kantor**: lihat 5 indikator MOV (data contoh
   disusun mendekati hasil evaluasi Soal 10), buat batch bayar hari ini,
   setujui, tandai dibayar; lihat kiriman tidak standar dan audit trail.
8. Opsional: Kantor › Tarif › *Tetapkan tarif baru*, lalu agen sinkron dan
   tarif baru langsung dipakai di transaksi berikutnya.

## Batasan prototipe

* Cetak struk ke printer termal Bluetooth belum dibuat (tombol *Cetak* hanya
  memberi tahu). Struk dan QR tampil di layar.
* SMS tidak benar-benar dikirim; gateway SMS disimulasikan sebagai log audit.
* Enkripsi data lokal di HP belum diterapkan. Rencananya: kunci dari Android
  Keystore (mis. `flutter_secure_storage`) dan codec terenkripsi sembast.
* Autentikasi masih sederhana (satu kunci API). Login per pengguna dan peran
  di server perlu ditambahkan sebelum dipakai sungguhan.
* Antrean hub di mode demo hanya ada di memori; di mode server hub berjalan
  sebagai proses tersendiri.
* Relai antarkampung (tindakan korektif bulan ke-4) belum disimulasikan.
* Di luar cakupan pilot sesuai dokumen: prediksi permintaan ML, pelacakan
  pesawat, integrasi bank.
