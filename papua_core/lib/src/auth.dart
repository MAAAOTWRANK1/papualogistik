import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'api.dart';

/// Jumlah iterasi PBKDF2-HMAC-SHA256 untuk hashing PIN perangkat.
const _pbkdf2Iterasi = 10000;

/// Panjang garam (salt) kriptografis dalam byte.
const _panjangSalt = 16;

/// Panjang kunci turunan dalam byte (SHA-256 = 32 byte).
const _panjangKunci = 32;

/// PIN contoh khusus untuk Mode Demo (TIDAK pernah dipakai di produksi).
const pinDemoDefault = '1234';

/// Versi protokol / aplikasi & versi server saat ini (SemVer).
const versiServerDefault = '0.4.0';
const versiAplikasiDefault = '0.4.0';
const minVersiAplikasiDefault = '0.2.0';

/// ID akun standar untuk 4 peran operasional kantor (Separation of Duties).
const idAkunKeuangan = 'KEU01';
const idAkunLogistik = 'LOG01';
const idAkunMutu = 'MUTU01';
const idAkunManajer = 'MGR01';

/// Daftar akun operasional kantor default beserta label deskripsinya.
const daftarAkunKantorDefault = <(Peran, String, String)>[
  (Peran.keuangan, idAkunKeuangan, 'Staf / Kepala Keuangan'),
  (Peran.logistik, idAkunLogistik, 'Petugas Logistik'),
  (Peran.mutu, idAkunMutu, 'Petugas Mutu & Audit'),
  (Peran.manajer, idAkunManajer, 'Manajer / Ketua Koperasi'),
];

/// Masa berlaku sesi perangkat (TTL).
/// Perangkat lapangan (Agen/Toko) diberi 30 hari agar tahan offline panjang;
/// Peran Kantor diberi 7 hari demi keamanan operasional.
const ttlSesiLapangan = Duration(days: 30);
const ttlSesiKantor = Duration(days: 7);

Duration ttlSesiUntukPeran(Peran peran) =>
    peran.adalahKantor ? ttlSesiKantor : ttlSesiLapangan;

/// Membandingkan dua string versi SemVer (`major.minor.patch`, mengabaikan `+build`/`-pre`).
/// Mengembalikan `< 0` jika [a] < [b], `0` jika sama, `> 0` jika [a] > [b].
int bandingkanSemver(String a, String b) {
  List<int> parse(String v) {
    final inti = v.trim().split(RegExp(r'[+-]')).first;
    final parts = inti.split('.');
    return [
      for (var i = 0; i < 3; i++)
        i < parts.length ? (int.tryParse(parts[i]) ?? 0) : 0,
    ];
  }

  final pa = parse(a);
  final pb = parse(b);
  for (var i = 0; i < 3; i++) {
    if (pa[i] != pb[i]) return pa[i].compareTo(pb[i]);
  }
  return 0;
}

/// Mengembalikan `true` jika [appVersion] memenuhi batas minimal [minVersion].
bool versiKompatibel(String appVersion, String minVersion) =>
    bandingkanSemver(appVersion, minVersion) >= 0;

final _polaPin = RegExp(r'^\d{4,8}$');

/// Memvalidasi format PIN perangkat (4 sampai 8 digit angka).
void validasiFormatPin(String pin) {
  if (!_polaPin.hasMatch(pin)) {
    throw const ApiException('PIN harus berupa 4 sampai 8 digit angka');
  }
}

/// Kunci unik penyimpanan hash PIN berdasarkan peran dan pemilik.
String kunciPinPeran(Peran peran, String pemilikId) {
  final id = pemilikId.trim().toUpperCase();
  if (peran == Peran.manajer && (id.isEmpty || id == 'KANTOR')) {
    return '${peran.name}:$idAkunManajer';
  }
  return '${peran.name}:$id';
}

/// Perbandingan byte konstan untuk mencegah timing side-channel.
bool samaKonstanBytes(List<int> a, List<int> b) {
  var diff = a.length ^ b.length;
  final maxLen = a.length > b.length ? a.length : b.length;
  for (var i = 0; i < maxLen; i++) {
    final ca = i < a.length ? a[i] : 0;
    final cb = i < b.length ? b[i] : 0;
    diff |= ca ^ cb;
  }
  return diff == 0;
}

/// Perbandingan string konstan untuk kunci API dan token sesi.
bool samaKonstan(String a, String b) =>
    samaKonstanBytes(utf8.encode(a), utf8.encode(b));

/// Menghasilkan hash PIN tergaram (salted PBKDF2-HMAC-SHA256).
String hashPin(String pin) {
  validasiFormatPin(pin);
  final rng = Random.secure();
  final salt = Uint8List(_panjangSalt);
  for (var i = 0; i < salt.length; i++) {
    salt[i] = rng.nextInt(256);
  }
  final dk = _pbkdf2HmacSha256(
    utf8.encode(pin),
    salt,
    _pbkdf2Iterasi,
    _panjangKunci,
  );
  return 'pbkdf2\$$_pbkdf2Iterasi\$${base64Url.encode(salt)}\$${base64Url.encode(dk)}';
}

/// Memverifikasi PIN terhadap hash tersimpan dengan perbandingan konstan.
bool verifikasiPin(String pin, String storedHash) {
  final bagian = storedHash.split(r'$');
  if (bagian.length != 4 || bagian[0] != 'pbkdf2') return false;
  final iterasi = int.tryParse(bagian[1]);
  if (iterasi == null || iterasi < 1000) return false;
  try {
    final salt = base64Url.decode(bagian[2]);
    final expected = base64Url.decode(bagian[3]);
    final actual = _pbkdf2HmacSha256(
      utf8.encode(pin),
      salt,
      iterasi,
      expected.length,
    );
    return samaKonstanBytes(actual, expected);
  } catch (_) {
    return false;
  }
}

/// Membuat token sesi acak kriptografis (256-bit / 64 karakter hex).
String buatTokenSesi() {
  final rng = Random.secure();
  final buf = StringBuffer();
  for (var i = 0; i < 32; i++) {
    buf.write(rng.nextInt(256).toRadixString(16).padLeft(2, '0'));
  }
  return buf.toString();
}

Uint8List _pbkdf2HmacSha256(
  List<int> password,
  List<int> salt,
  int iterations,
  int keyLength,
) {
  final hmac = Hmac(sha256, password);
  const hashLen = 32;
  final numBlocks = (keyLength + hashLen - 1) ~/ hashLen;
  final out = Uint8List(numBlocks * hashLen);

  for (var block = 1; block <= numBlocks; block++) {
    final blockBytes = Uint8List(salt.length + 4)
      ..setRange(0, salt.length, salt);
    blockBytes[salt.length] = (block >> 24) & 0xff;
    blockBytes[salt.length + 1] = (block >> 16) & 0xff;
    blockBytes[salt.length + 2] = (block >> 8) & 0xff;
    blockBytes[salt.length + 3] = block & 0xff;

    var u = hmac.convert(blockBytes).bytes;
    final t = Uint8List.fromList(u);
    for (var i = 1; i < iterations; i++) {
      u = hmac.convert(u).bytes;
      for (var j = 0; j < hashLen; j++) {
        t[j] ^= u[j];
      }
    }
    out.setRange((block - 1) * hashLen, block * hashLen, t);
  }
  return Uint8List.sublistView(out, 0, keyLength);
}

/// Status pendaftaran PIN pada server (tanpa membocorkan nilai PIN atau hash).
class StatusAuth {
  final bool kantorTerdaftar;
  final Map<String, bool> pinAktif;

  const StatusAuth({
    required this.kantorTerdaftar,
    required this.pinAktif,
  });

  bool punyaPin(Peran peran, String pemilikId) =>
      (peran == Peran.manajer &&
              (pemilikId.trim().toUpperCase() == 'KANTOR' ||
                  pemilikId.trim().toUpperCase() == idAkunManajer))
          ? kantorTerdaftar
          : (pinAktif[kunciPinPeran(peran, pemilikId)] ?? false);

  Map<String, Object?> toJson() => {
        'kantorTerdaftar': kantorTerdaftar,
        'pinAktif': pinAktif,
      };

  factory StatusAuth.fromJson(Map<String, Object?> j) {
    final raw = j['pinAktif'];
    final map = <String, bool>{};
    if (raw is Map) {
      for (final e in raw.entries) {
        map['${e.key}'] = e.value == true;
      }
    }
    return StatusAuth(
      kantorTerdaftar: j['kantorTerdaftar'] == true,
      pinAktif: map,
    );
  }
}

/// Menurunkan kunci HMAC-SHA256 khusus Estafet `.plg` untuk satu akun/perangkat
/// secara deterministik dari `pinHash` tersimpan di server.
/// Otomatis ikut hangus bila Admin Kantor mengganti PIN akun tersebut.
String turunkanKunciEstafet(String pinHash, Peran peran, String pemilikId) {
  final hmac = Hmac(sha256, utf8.encode(pinHash));
  return hmac
      .convert(utf8.encode('plg-estafet-v1:${kunciPinPeran(peran, pemilikId)}'))
      .toString();
}

/// Sesi perangkat yang telah terverifikasi PIN di server lokal / cloud.
class SesiPerangkat {
  final String token;
  final Peran peran;
  final String pemilikId;
  final String perangkatId;
  final DateTime dibuat;
  final DateTime kedaluwarsa;

  /// Kunci rahasia per perangkat untuk menandatangani paket estafet `.plg` (HMAC-SHA256).
  final String? kunciEstafet;

  SesiPerangkat({
    required this.token,
    required this.peran,
    required this.pemilikId,
    required this.perangkatId,
    required this.dibuat,
    DateTime? kedaluwarsa,
    this.kunciEstafet,
  }) : kedaluwarsa = kedaluwarsa ?? dibuat.add(ttlSesiUntukPeran(peran));

  /// Benar jika sesi sudah melewati batas masa berlaku (`kedaluwarsa`).
  bool sudahKedaluwarsa(DateTime sekarang) => !sekarang.isBefore(kedaluwarsa);

  /// Memperpanjang masa berlaku sesi mulai dari [sekarang].
  SesiPerangkat perpanjang(DateTime sekarang) => SesiPerangkat(
        token: token,
        peran: peran,
        pemilikId: pemilikId,
        perangkatId: perangkatId,
        dibuat: dibuat,
        kedaluwarsa: sekarang.add(ttlSesiUntukPeran(peran)),
        kunciEstafet: kunciEstafet,
      );

  Map<String, Object?> toJson() => {
        'token': token,
        'peran': peran.name,
        'pemilikId': pemilikId,
        'perangkatId': perangkatId,
        'dibuat': dibuat.toIso8601String(),
        'kedaluwarsa': kedaluwarsa.toIso8601String(),
        if (kunciEstafet != null) 'kunciEstafet': kunciEstafet,
      };

  factory SesiPerangkat.fromJson(Map<String, Object?> j) {
    final token = j['token'];
    final peranStr = j['peran'];
    final pemilikId = j['pemilikId'];
    final perangkatId = j['perangkatId'];
    final dibuatStr = j['dibuat'];
    if (token is! String ||
        token.isEmpty ||
        peranStr is! String ||
        pemilikId is! String ||
        perangkatId is! String ||
        dibuatStr is! String) {
      throw const FormatException('Data SesiPerangkat tidak lengkap');
    }
    final peran = parsePeran(peranStr);
    final dibuat = DateTime.parse(dibuatStr);
    final kedaluwarsaRaw = j['kedaluwarsa'];
    // Migrasi otomatis data sesi Fase 1-3 yang belum memiliki field `kedaluwarsa`.
    final kedaluwarsa = kedaluwarsaRaw is String && kedaluwarsaRaw.isNotEmpty
        ? DateTime.parse(kedaluwarsaRaw)
        : dibuat.add(ttlSesiUntukPeran(peran));
    final kunciEstafetRaw = j['kunciEstafet'];
    return SesiPerangkat(
      token: token,
      peran: peran,
      pemilikId: pemilikId,
      perangkatId: perangkatId,
      dibuat: dibuat,
      kedaluwarsa: kedaluwarsa,
      kunciEstafet: kunciEstafetRaw is String && kunciEstafetRaw.isNotEmpty
          ? kunciEstafetRaw
          : null,
    );
  }
}
