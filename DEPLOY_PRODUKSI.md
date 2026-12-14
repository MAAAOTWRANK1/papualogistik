# Panduan Rilis & Operasional Produksi — PapuaLogistik Digital

Dokumen ini menjadi panduan standar (SOP) untuk menyiapkan **APK Rilis Produksi Android**, mendeploy **Server Cloud / Hub di VPS ber-HTTPS**, serta menjalankan **SOP Backup, Restore, dan Pemantauan Log** di lapangan (Pegunungan Tengah Papua).

---

## 1. Penyiapan Keystore & Build APK Rilis Android

### 1.1 Membuat Keystore Produksi (Cukup Sekali)
Jalankan perintah berikut di terminal (membutuhkan JDK / `keytool`):

```bash
keytool -genkey -v -keystore papualogistik-release.jks \
  -keyalg RSA -keysize 2048 -validity 10000 \
  -alias papualogistik
```

> [!CAUTION]
> **Simpan file `papualogistik-release.jks` dan kata sandinya di lokasi offline yang aman (misalnya flashdisk terenkripsi koperasi).** Jangan pernah memasukkan file `.jks` atau `key.properties` ke repository Git! Jika keystore hilang, aplikasi tidak dapat diperbarui (*update*) di HP agen yang sudah terpasang.

### 1.2 Konfigurasi `app/android/key.properties`
Salin `papualogistik-release.jks` ke `app/android/app/papualogistik-release.jks`, lalu buat file `app/android/key.properties`:

```properties
storePassword=GANTI_DENGAN_PASSWORD_STORE_ANDA
keyPassword=GANTI_DENGAN_PASSWORD_KEY_ANDA
keyAlias=papualogistik
storeFile=papualogistik-release.jks
```

File `app/android/app/build.gradle.kts` otomatis membaca `key.properties`, mengaktifkan **R8 minification (`isMinifyEnabled = true`)**, **resource shrinking (`isShrinkResources = true`)**, dan aturan `proguard-rules.pro`.

### 1.3 Build APK / App Bundle Produksi
```bash
cd app
flutter pub get
flutter build apk --release --dart-define=MODE_PRODUKSI=true
# Output: app/build/app/outputs/flutter-apk/app-release.apk
```

> [!IMPORTANT]
> Saat migrasi penuh dari jaringan Hotspot lokal (`http://192.168.x.x:8080`) ke server VPS berdomain **HTTPS**, ubah `android:usesCleartextTraffic="false"` di `app/android/app/src/main/AndroidManifest.xml` dan `cleartextTrafficPermitted="false"` di `app/android/app/src/main/res/xml/network_security_config.xml`.

---

## 2. Deployment Server Cloud di VPS (Linux + HTTPS)

### 2.1 Kompilasi Binary Native Dart (Hemat RAM & Cepat)
```bash
cd server
dart pub get
dart compile exe bin/server.dart -o papualogistik_server
```

### 2.2 Menjalankan sebagai Layanan `systemd`
Buat `/etc/systemd/system/papualogistik.service`:

```ini
[Unit]
Description=PapuaLogistik Digital Cloud Server
After=network.target

[Service]
Type=simple
User=papualogistik
WorkingDirectory=/opt/papualogistik
Environment="PLG_KUNCI=GANTI_KUNCI_API_ACAK_PANJANG"
Environment="PLG_CORS_ORIGIN=https://kantor.papualogistik.id"
Environment="PLG_KODE_KLAIM=GANTI_KODE_BOOTSTRAP_ADMIN"
ExecStart=/opt/papualogistik/papualogistik_server --mode cloud --host 127.0.0.1 --port 8080 --trust-proxy --data /opt/papualogistik/data/papualogistik.db
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
```

Aktifkan layanan:
```bash
sudo systemctl daemon-reload
sudo systemctl enable --now papualogistik
sudo systemctl status papualogistik
```

### 2.3 Reverse Proxy HTTPS — Opsi A: Caddy (Direkomendasikan, TLS Otomatis)
Install Caddy, lalu isi `/etc/caddy/Caddyfile`:

```caddyfile
api.papualogistik.id {
    encode gzip
    reverse_proxy 127.0.0.1:8080 {
        header_up X-Forwarded-For {remote_host}
    }
}
```

### 2.4 Reverse Proxy HTTPS — Opsi B: Nginx + Certbot
Isi `/etc/nginx/sites-available/papualogistik`:

```nginx
server {
    listen 80;
    server_name api.papualogistik.id;

    client_max_body_size 6M;

    location / {
        proxy_pass http://127.0.0.1:8080;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
    }
}
```

Lalu aktifkan HTTPS:
```bash
sudo ln -s /etc/nginx/sites-available/papualogistik /etc/nginx/sites-enabled/
sudo nginx -t && sudo systemctl reload nginx
sudo certbot --nginx -d api.papualogistik.id
```

---

## 3. Fitur Keamanan & Ketahanan Fase 4

| Mekanisme | Pengaturan Default | Fungsi |
| :--- | :--- | :--- |
| **Rate Limiter PIN** | Maks. 5 gagal / IP + `pemilikId` → blokir **15 menit** (HTTP `429`) | Mencegah *brute-force* PIN di `/auth/masuk` & `/auth/klaim-kantor`. |
| **TTL Sesi Perangkat** | **30 hari** (Agen/Toko), **7 hari** (Kantor); otomatis diperpanjang saat sinkronisasi berhasil | Menjaga HP lapangan tetap lancar tanpa sering login ulang, sekaligus membatasi sesi yang lama tidak aktif. |
| **Versi Protokol** | Header `X-App-Version` + `minAppVersion` di `/status` (HTTP `426` jika terlalu lama) | Mencegah APK lawas merusak skema data server. |
| **Async Write Mutex** | Antrean FIFO pada `CloudService` & `HubService` | Mencegah *race condition* saat puluhan HP menyinkronkan data bersamaan. |
| **Auto-Lock PIN HP** | Kunci otomatis setelah aplikasi di *background* **> 15 menit** (offline via PBKDF2 lokal) | Melindungi data koperasi jika HP agen tertinggal atau dipinjam orang lain. |
| **Global Error Handler** | Menangkap error UI/async & menyimpan ringkasan ke Sembast lokal | Mencegah *crash screen* merah dan memudahkan diagnosis lapangan. |

---

## 4. SOP Backup, Restore, & Pemantauan Log

### 4.1 Auto-Backup Harian
- Server Cloud otomatis membuat snapshot JSON ber-checksum **SHA-256** setiap 24 jam ke folder `data/backups/backup-YYYYMMDD-HHmmss.json`.
- Backup yang usianya melewati **14 hari** dibersihkan secara otomatis.
- **Disarankan:** Salin folder `data/backups/` secara berkala (mingguan) ke media eksternal / penyimpanan cloud terpisah.

### 4.2 SOP Restore (Pemulihan Database)
1. **Via Dashboard Kantor (Direkomendasikan):**
   - Masuk sebagai **Admin Kantor** → tab **Master › Data** → pilih **Pulihkan Backup**, lalu tempel/pilih JSON snapshot dari `data/backups/`.
   - Server otomatis memverifikasi **checksum SHA-256** dan membuat salinan pengaman `cloud.json.bak.<timestamp>` di disk sebelum menimpa database.
   - Seluruh sesi Agen/Toko lama dicabut otomatis demi konsistensi data; sesi Admin Kantor pemanggil tetap aktif.
2. **Rollback Darurat di Disk (jika server gagal start):**
   ```bash
   sudo systemctl stop papualogistik
   cp /opt/papualogistik/data/cloud.json.bak.<timestamp> /opt/papualogistik/data/cloud.json
   sudo systemctl start papualogistik
   ```

### 4.3 Pemantauan Log Harian
- Log terstruktur (JSON-lines) ditulis setiap hari ke `data/logs/server-YYYY-MM-DD.log` berisi `ts`, `method`, `path`, `status`, `perangkatId`, `ip`, `durasiMs`, dan `error`.
- Seluruh field sensitif (`pin`, `pinBaru`, `token`, `authorization`) **otomatis disensor (`[REDACTED]`)** sebelum ditulis ke disk.
- Contoh memantau error (`status >= 400`) di Linux:
  ```bash
  grep -E '"status":[45][0-9]{2}' /opt/papualogistik/data/logs/server-$(date -u +%F).log
  ```
