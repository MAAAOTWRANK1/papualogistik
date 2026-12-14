import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'auth.dart';

/// Implementasi **Non-Interactive Zero-Knowledge Proof (Schnorr + Fiat-Shamir)**
/// di atas grup siklik prima aman (RFC 3526 MODP 1536-bit safe prime `p = 2q + 1`,
/// generator `g = 2`, orde subgrup `q` prima).
///
/// Kegunaan nyata untuk privasi PapuaLogistik (UU No. 27/2022 PDP):
/// - Membuktikan kepemilikan identitas warga (`wargaId`, `nama`, `hp`) atau
///   keabsahan klaim transaksi secara matematis **tanpa pernah membuka nama,
///   nomor HP, atau rahasia warga** ke auditor, kurir estafet, atau pihak ketiga.
class ZkpSchnorr {
  /// RFC 3526 Group 5 (1536-bit MODP Safe Prime `p = 2q + 1`).
  /// Standar kriptografi IETF untuk grup Diffie-Hellman / Schnorr.
  static final BigInt p = BigInt.parse(
    'FFFFFFFFFFFFFFFFC90FDAA22168C234C4C6628B80DC1CD1'
    '29024E088A67CC74020BBEA63B139B22514A08798E3404DD'
    'EF9519B3CD3A431B302B0A6DF25F14374FE1356D6D51C245'
    'E485B576625E7EC6F44C42E9A637ED6B0BFF5CB6F406B7ED'
    'EE386BFB5A899FA5AE9F24117C4B1FE649286651ECE45B3D'
    'C2007CB8A163BF0598DA48361C55D39A69163FA8FD24CF5F'
    '83655D23DCA3AD961C62F356208552BB9ED529077096966D'
    '670C354E4ABC9804F1746C08CA237327FFFFFFFFFFFFFFFF',
    radix: 16,
  );

  /// Orde subgrup prima `q = (p - 1) / 2`.
  static final BigInt q = (p - BigInt.one) >> 1;

  /// Generator grup `g = 4` (residu kuadratik mod p, sehingga berorde tepat `q`!).
  static final BigInt g = BigInt.from(4);

  /// Menurunkan rahasia skalar `x` (1 <= x < q) dari data identitas PII warga
  /// + salt rahasia perangkat. Nilai `x` TIDAK PERNAH keluar dari perangkat pemilik.
  static BigInt turunkanRahasiaIdentitas({
    required String wargaId,
    required String nama,
    String? hp,
    required String saltRahasia,
  }) {
    final masukan =
        'plg-zkp-id-v1|${wargaId.trim()}|${nama.trim().toLowerCase()}|${(hp ?? '').trim()}|$saltRahasia';
    final digest = sha256.convert(utf8.encode(masukan)).bytes;
    final x = _bytesToBigInt(digest) % (q - BigInt.one);
    return x + BigInt.one;
  }

  /// Menghitung komitmen publik `Y = g^x mod p` (zero PII — aman dipublikasikan
  /// di audit trail, laporan agregat, atau server verifikasi).
  static String buatKomitmenPublik(BigInt rahasiaX) {
    final y = g.modPow(rahasiaX, p);
    return y.toRadixString(16);
  }

  /// Menghasilkan bukti Zero-Knowledge non-interaktif (Fiat-Shamir) atas [konteks]
  /// (mis. ID transaksi atau ID audit). Membuktikan pengetahuan atas `rahasiaX`
  /// yang cocok dengan `Y = g^x mod p` tanpa membocorkan `rahasiaX` sedikit pun.
  static BuktiZkp buatBukti({
    required BigInt rahasiaX,
    required String konteks,
  }) {
    final y = g.modPow(rahasiaX, p);
    final k = _acakSkalar();
    final r = g.modPow(k, p);
    final c = _tantangan(y, r, konteks);
    final s = (k + c * rahasiaX) % q;
    return BuktiZkp(
      komitmenY: y.toRadixString(16),
      komitmenR: r.toRadixString(16),
      responS: s.toRadixString(16),
      konteks: konteks,
    );
  }

  /// Memverifikasi bukti Zero-Knowledge secara matematis:
  /// `g^s mod p == (R * Y^c) mod p` — tanpa perlu mengetahui PII atau `rahasiaX`.
  static bool verifikasi(BuktiZkp bukti, {String? konteksDiharapkan}) {
    if (konteksDiharapkan != null && bukti.konteks != konteksDiharapkan) {
      return false;
    }
    try {
      final y = BigInt.parse(bukti.komitmenY, radix: 16);
      final r = BigInt.parse(bukti.komitmenR, radix: 16);
      final s = BigInt.parse(bukti.responS, radix: 16);
      if (y <= BigInt.one || y >= p) return false;
      if (r <= BigInt.one || r >= p) return false;
      if (s < BigInt.zero || s >= q) return false;
      // Pastikan Y dan R berada di subgrup berorde q (Y^q mod p == 1).
      if (y.modPow(q, p) != BigInt.one) return false;
      if (r.modPow(q, p) != BigInt.one) return false;

      final c = _tantangan(y, r, bukti.konteks);
      final kiri = g.modPow(s, p);
      final kanan = (r * y.modPow(c, p)) % p;
      return kiri == kanan;
    } catch (_) {
      return false;
    }
  }

  static BigInt _tantangan(BigInt y, BigInt r, String konteks) {
    final raw =
        'plg-schnorr-v1|${y.toRadixString(16)}|${r.toRadixString(16)}|$konteks';
    final digest = sha256.convert(utf8.encode(raw)).bytes;
    return (_bytesToBigInt(digest) % (q - BigInt.one)) + BigInt.one;
  }

  static BigInt _acakSkalar() {
    final rng = Random.secure();
    final bytes = Uint8List(32);
    for (var i = 0; i < bytes.length; i++) {
      bytes[i] = rng.nextInt(256);
    }
    return (_bytesToBigInt(bytes) % (q - BigInt.one)) + BigInt.one;
  }

  static BigInt _bytesToBigInt(List<int> bytes) {
    var hasil = BigInt.zero;
    for (final b in bytes) {
      hasil = (hasil << 8) | BigInt.from(b);
    }
    return hasil;
  }
}

/// Bukti Non-Interactive Zero-Knowledge (Schnorr-Fiat-Shamir) yang aman disimpan
/// atau dikirim ke pihak ketiga tanpa membocorkan data pribadi pemilik.
class BuktiZkp {
  final String komitmenY;
  final String komitmenR;
  final String responS;
  final String konteks;

  const BuktiZkp({
    required this.komitmenY,
    required this.komitmenR,
    required this.responS,
    required this.konteks,
  });

  Map<String, Object?> toJson() => {
        'y': komitmenY,
        'r': komitmenR,
        's': responS,
        'konteks': konteks,
      };

  factory BuktiZkp.fromJson(Map<String, Object?> j) {
    final y = j['y'];
    final r = j['r'];
    final s = j['s'];
    final k = j['konteks'];
    if (y is! String || r is! String || s is! String || k is! String) {
      throw const FormatException('Struktur BuktiZkp tidak valid');
    }
    return BuktiZkp(komitmenY: y, komitmenR: r, responS: s, konteks: k);
  }
}

/// Enkripsi terautentikasi (*Encrypt-then-MAC*: SHA-256-CTR + HMAC-SHA256)
/// murni Dart tanpa dependensi native untuk mengamankan penyimpanan lokal
/// Sembast di HP Android (*data-at-rest privacy*) agar file `.db` tidak terbaca
/// bila perangkat hilang atau di-extract.
class EnkripsiLokal {
  static const _panjangNonce = 16;
  static const _panjangTag = 32;

  final Uint8List _kunciEnk;
  final Uint8List _kunciMac;

  EnkripsiLokal._(this._kunciEnk, this._kunciMac);

  /// Menurunkan pasangan kunci enkripsi & MAC terpisah dari kunci rahasia perangkat.
  factory EnkripsiLokal.dariKunci(String kunciRahasia) {
    if (kunciRahasia.trim().length < 16) {
      throw ArgumentError('Kunci enkripsi minimal 16 karakter');
    }
    final master = utf8.encode(kunciRahasia);
    final kEnk = Uint8List.fromList(
        Hmac(sha256, master).convert(utf8.encode('plg-enc-key-v1')).bytes);
    final kMac = Uint8List.fromList(
        Hmac(sha256, master).convert(utf8.encode('plg-mac-key-v1')).bytes);
    return EnkripsiLokal._(kEnk, kMac);
  }

  /// Menghasilkan kunci acak kriptografis 256-bit (64 karakter hex) untuk perangkat baru.
  static String buatKunciPerangkatBaru() => buatTokenSesi();

  /// Mengenkripsi [plaintext] dengan nonce acak 128-bit + tag HMAC-SHA256.
  /// Format keluaran base64: `nonce (16B) || ciphertext || mac (32B)`.
  String enkripsiTeks(String plaintext) {
    final rng = Random.secure();
    final nonce = Uint8List(_panjangNonce);
    for (var i = 0; i < nonce.length; i++) {
      nonce[i] = rng.nextInt(256);
    }
    final plainBytes = utf8.encode(plaintext);
    final cipher = _xorKeystream(plainBytes, nonce);
    final macInput = Uint8List(nonce.length + cipher.length)
      ..setRange(0, nonce.length, nonce)
      ..setRange(nonce.length, nonce.length + cipher.length, cipher);
    final tag = Hmac(sha256, _kunciMac).convert(macInput).bytes;

    final out = Uint8List(macInput.length + _panjangTag)
      ..setRange(0, macInput.length, macInput)
      ..setRange(macInput.length, macInput.length + _panjangTag, tag);
    return base64Encode(out);
  }

  /// Mendekripsi & memverifikasi integritas MAC (constant-time).
  /// Melempar [FormatException] jika ciphertext dimodifikasi atau kunci salah.
  String dekripsiTeks(String payloadBase64) {
    final raw = base64Decode(payloadBase64);
    if (raw.length < _panjangNonce + _panjangTag) {
      throw const FormatException('Payload enkripsi terlalu pendek atau rusak');
    }
    final batasMac = raw.length - _panjangTag;
    final macInput = Uint8List.sublistView(raw, 0, batasMac);
    final tagDiterima = Uint8List.sublistView(raw, batasMac);
    final tagDiharapkan = Hmac(sha256, _kunciMac).convert(macInput).bytes;
    if (!samaKonstanBytes(tagDiterima, tagDiharapkan)) {
      throw const FormatException(
          'Tag integritas enkripsi tidak cocok (data rusak atau kunci salah)');
    }
    final nonce = Uint8List.sublistView(raw, 0, _panjangNonce);
    final cipher = Uint8List.sublistView(raw, _panjangNonce, batasMac);
    final plain = _xorKeystream(cipher, nonce);
    return utf8.decode(plain);
  }

  Uint8List _xorKeystream(List<int> input, Uint8List nonce) {
    final out = Uint8List(input.length);
    final hmac = Hmac(sha256, _kunciEnk);
    var offset = 0;
    var counter = 0;
    final blokInput = Uint8List(nonce.length + 4)..setRange(0, nonce.length, nonce);
    while (offset < input.length) {
      blokInput[nonce.length] = (counter >> 24) & 0xff;
      blokInput[nonce.length + 1] = (counter >> 16) & 0xff;
      blokInput[nonce.length + 2] = (counter >> 8) & 0xff;
      blokInput[nonce.length + 3] = counter & 0xff;
      final ks = hmac.convert(blokInput).bytes;
      final n = (input.length - offset) < ks.length
          ? (input.length - offset)
          : ks.length;
      for (var i = 0; i < n; i++) {
        out[offset + i] = input[offset + i] ^ ks[i];
      }
      offset += n;
      counter++;
    }
    return out;
  }
}
