# Laporan Riset Keamanan, Privasi (ZKP), & Benchmark Performa — PapuaLogistik Digital `v1.1.0`

Dokumen ini merangkum hasil pengujian kuantitatif (*Load, Concurrency, & Chaos Testing*) serta arsitektur kriptografi privasi (**Zero-Knowledge Proof** & **Enkripsi Data-at-Rest**) yang diimplementasikan di **PapuaLogistik Digital**.

---

## 1. Arsitektur Privasi & Kriptografi (`UU No. 27/2022 PDP`)

### 1.1 Non-Interactive Zero-Knowledge Proof (Schnorr + Fiat-Shamir)
- **Implementasi:** [`papua_core/lib/src/zkp_privasi.dart`](../papua_core/lib/src/zkp_privasi.dart) (`ZkpSchnorr` & `BuktiZkp`).
- **Parameter Matematis:** Grup siklik prima aman standar IETF **RFC 3526 Group 5 (1536-bit MODP safe prime)** $p = 2q + 1$, generator $g = 4$ (residu kuadratik berorde tepat $q$).
- **Mekanisme:**
  1. Perangkat pemegang data menurunkan skalar rahasia $x \in [1, q-1]$ dari identitas PII warga + *salt* lokal perangkat. Nilai $x$ **tidak pernah meninggalkan perangkat**.
  2. Komitmen publik $Y = g^x \bmod p$ disimpan tanpa PII (*zero PII*).
  3. Untuk membuktikan kepemilikan/keabsahan klaim pada konteks tertentu (mis. ID transaksi / audit), perangkat membangkitkan bukti non-interaktif $(R, s)$:
     - $R = g^k \bmod p$ dengan $k$ acak kriptografis (`Random.secure()`),
     - $c = \text{SHA-256}(\text{domain} \parallel Y \parallel R \parallel \text{konteks}) \bmod q$,
     - $s = (k + c \cdot x) \bmod q$.
  4. Auditor/server memverifikasi keabsahan tanpa pernah melihat nama atau nomor HP warga:
     $$g^s \bmod p \stackrel{?}{=} (R \cdot Y^c) \bmod p$$

### 1.2 Enkripsi Data-at-Rest Lokal Android (Encrypt-then-MAC)
- **Implementasi:** [`papua_core/lib/src/zkp_privasi.dart`](../papua_core/lib/src/zkp_privasi.dart) (`EnkripsiLokal`) & [`app/lib/data/sembast_enkripsi.dart`](../app/lib/data/sembast_enkripsi.dart) (`buatSembastCodecTerenkripsi`).
- **Mekanisme:** Setiap record database lokal Sembast (`papualogistik_enc.db`) dienkripsi memakai skema **Encrypt-then-MAC** (SHA-256-CTR *keystream* + **128-bit random nonce** per record + **256-bit HMAC-SHA256** authentication tag, diverifikasi secara *constant-time*).
- **Dampak Privasi:** Jika berkas `.db` diambil langsung dari penyimpanan perangkat, seluruh PII warga, token sesi, hash PIN, kunci estafet, dan antrean transaksi 100% berupa *ciphertext* yang tahan modifikasi (*tamper-evident*).

---

## 2. Hasil Benchmark Kuantitatif (Terukur Langsung via `server/bin/benchmark.dart`)

Dijalankan langsung menggunakan `cd server && dart run bin/benchmark.dart`:

### 2.1 Storage Write Latency: SQLite WAL vs JSON Monolithic
| Skala Data | JSON Monolithic (p50) | Ukuran JSON | SQLite WAL Mode (p50) | Ukuran SQLite | Catatan Arsitektur |
| :---: | :---: | :---: | :---: | :---: | :--- |
| **500 transaksi** | `6,77 ms` | 165,8 KB | `11,27 ms` | 288,0 KB | Sangat cepat; SQLite WAL memberi jaminan ACID tahan mati listrik |
| **2.000 transaksi** | `13,44 ms` | 646,7 KB | `28,05 ms` | 920,0 KB | Tetap < 30 ms per sinkronisasi untuk 1 koperasi aktif |
| **5.000 transaksi** | `36,20 ms` | 1.610,6 KB | `68,99 ms` | 2.180,0 KB | Batas transisi rekomendasi menuju *incremental SQL write* untuk > 10.000 tx |

### 2.2 Concurrent Sync Stress Test (20 Perangkat Serentak)
- **Skenario:** 20 perangkat Android virtual mengirim 5 transaksi masing-masing secara serentak (**100 transaksi paralel**) melewati `AsyncMutex` FIFO + `CloudService`.
- **Hasil:** **100 / 100 diterima**, **0 ditolak**, **0 *race condition***, selesai dalam **`16 ms`**.

### 2.3 Chaos & Fault-Injection Test
- **Skenario:** 50 transaksi unik + **40% simulasi koneksi putus** (memicu *retry* duplikat) + **10 paket `.plg` palsu** (HMAC salah).
- **Hasil:**
  - Transaksi unik tersimpan: **50 / 50 (0 *data loss*)**
  - Kiriman ulang tertahan sebagai duplikat: **22 / 22 (0 data ganda)**
  - Paket estafet `.plg` palsu ditolak (HTTP `403`): **10 / 10 (100% terblokir)**

### 2.4 Latensi Kriptografi Privasi (Ramah HP *Low-End*)
| Operasi Kriptografi | Latensi Terukur | Status |
| :--- | :---: | :--- |
| **Schnorr NIZKP (1536-bit) — Prove** | **`1,08 ms`** (p50) | Sangat ringan untuk HP *low-end* |
| **Schnorr NIZKP (1536-bit) — Verify** | **`7,07 ms`** (p50) | 100% valid, **0 PII terbuka** |
| **Encrypt-then-MAC Lokal (1000× roundtrip)** | **`0,100 ms / record`** | ~10.000 record/detik, *overhead* nyaris nol |
