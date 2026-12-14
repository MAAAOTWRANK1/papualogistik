import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'api.dart';
import 'auth.dart';
import 'models.dart';

/// Paket berkas sinkronisasi estafet offline (`.plg`) yang membungkus antrean
/// outbox perangkat beserta identitas asal, checksum integritas SHA-256, dan
/// tanda tangan autentikasi **HMAC-SHA256** berbasis kunci perangkat.
class PaketEstafet {
  static const int versiSaatIni = 1;

  final int versi;
  final String idPaket;
  final String perangkatId;
  final Peran peran;
  final String pemilikId;
  final DateTime dibuatPada;
  final List<CatatanSinkron> catatan;
  final String checksumSha256;

  /// Tanda tangan HMAC-SHA256 atas `checksumSha256` menggunakan `kunciEstafet` perangkat asal.
  final String? tandaTanganHmac;

  const PaketEstafet({
    required this.versi,
    required this.idPaket,
    required this.perangkatId,
    required this.peran,
    required this.pemilikId,
    required this.dibuatPada,
    required this.catatan,
    required this.checksumSha256,
    this.tandaTanganHmac,
  });

  /// Menghitung tanda tangan HMAC-SHA256 untuk checksum paket estafet.
  static String hitungHmac(String checksumSha256, String kunciHmac) =>
      Hmac(sha256, utf8.encode(kunciHmac))
          .convert(utf8.encode(checksumSha256))
          .toString();

  /// Membuat paket estafet baru dengan checksum SHA-256 dan tanda tangan HMAC-SHA256.
  factory PaketEstafet.buat({
    required String idPaket,
    required String perangkatId,
    required Peran peran,
    required String pemilikId,
    required DateTime dibuatPada,
    required List<CatatanSinkron> catatan,
    String? kunciHmac,
  }) {
    final muatan = _muatanKanonik(
      versi: versiSaatIni,
      idPaket: idPaket,
      perangkatId: perangkatId,
      peran: peran,
      pemilikId: pemilikId,
      dibuatPada: dibuatPada,
      catatan: catatan,
    );
    final hash = sha256.convert(utf8.encode(jsonEncode(muatan))).toString();
    final sig = (kunciHmac != null && kunciHmac.isNotEmpty)
        ? hitungHmac(hash, kunciHmac)
        : null;
    return PaketEstafet(
      versi: versiSaatIni,
      idPaket: idPaket,
      perangkatId: perangkatId,
      peran: peran,
      pemilikId: pemilikId,
      dibuatPada: dibuatPada,
      catatan: catatan,
      checksumSha256: hash,
      tandaTanganHmac: sig,
    );
  }

  static Map<String, Object?> _muatanKanonik({
    required int versi,
    required String idPaket,
    required String perangkatId,
    required Peran peran,
    required String pemilikId,
    required DateTime dibuatPada,
    required List<CatatanSinkron> catatan,
  }) =>
      {
        'versi': versi,
        'idPaket': idPaket,
        'perangkatId': perangkatId,
        'peran': peran.name,
        'pemilikId': pemilikId,
        'dibuatPada': dibuatPada.toIso8601String(),
        'catatan': [for (final c in catatan) c.toJson()],
      };

  /// Memverifikasi integritas checksum SHA-256 (constant-time).
  bool get integritasValid {
    final muatan = _muatanKanonik(
      versi: versi,
      idPaket: idPaket,
      perangkatId: perangkatId,
      peran: peran,
      pemilikId: pemilikId,
      dibuatPada: dibuatPada,
      catatan: catatan,
    );
    final hitung = sha256.convert(utf8.encode(jsonEncode(muatan))).toString();
    return samaKonstan(hitung, checksumSha256);
  }

  /// Memverifikasi keaslian pengirim paket menggunakan HMAC-SHA256 (constant-time).
  bool verifikasiHmac(String kunciHmac) {
    final sig = tandaTanganHmac;
    if (sig == null || sig.isEmpty || kunciHmac.isEmpty) return false;
    if (!integritasValid) return false;
    return samaKonstan(hitungHmac(checksumSha256, kunciHmac), sig);
  }

  /// Mengonversi paket estafet menjadi [SyncRequest] standar untuk diproses server.
  SyncRequest keSyncRequest() => SyncRequest(
        perangkatId: perangkatId,
        peran: peran,
        pemilikId: pemilikId,
        catatan: catatan,
        waktuPerangkat: dibuatPada,
      );

  Map<String, Object?> toJson() => {
        ..._muatanKanonik(
          versi: versi,
          idPaket: idPaket,
          perangkatId: perangkatId,
          peran: peran,
          pemilikId: pemilikId,
          dibuatPada: dibuatPada,
          catatan: catatan,
        ),
        'checksumSha256': checksumSha256,
        if (tandaTanganHmac != null) 'tandaTanganHmac': tandaTanganHmac,
      };

  String encode() => jsonEncode(toJson());

  factory PaketEstafet.fromJson(Map<String, Object?> j) {
    final versi = (j['versi'] as num?)?.toInt();
    final idPaket = j['idPaket'];
    final perangkatId = j['perangkatId'];
    final peranStr = j['peran'];
    final pemilikId = j['pemilikId'];
    final dibuatStr = j['dibuatPada'];
    final checksum = j['checksumSha256'];
    final rawCatatan = j['catatan'];
    final sigRaw = j['tandaTanganHmac'];
    if (versi == null ||
        idPaket is! String ||
        idPaket.trim().isEmpty ||
        perangkatId is! String ||
        perangkatId.trim().isEmpty ||
        peranStr is! String ||
        pemilikId is! String ||
        pemilikId.trim().isEmpty ||
        dibuatStr is! String ||
        checksum is! String ||
        checksum.trim().isEmpty ||
        rawCatatan is! List) {
      throw const FormatException('Struktur berkas paket estafet (.plg) tidak valid');
    }
    final peran = Peran.values.firstWhere(
      (p) => p.name == peranStr,
      orElse: () => throw FormatException('Peran "$peranStr" tidak dikenal'),
    );
    final catatan = rawCatatan.map((e) {
      if (e is! Map) {
        throw const FormatException('Item catatan pada paket estafet harus objek');
      }
      return CatatanSinkron.fromJson(e.cast<String, Object?>());
    }).toList();
    return PaketEstafet(
      versi: versi,
      idPaket: idPaket.trim(),
      perangkatId: perangkatId.trim(),
      peran: peran,
      pemilikId: pemilikId.trim(),
      dibuatPada: DateTime.parse(dibuatStr),
      catatan: catatan,
      checksumSha256: checksum.trim(),
      tandaTanganHmac: sigRaw is String && sigRaw.trim().isNotEmpty
          ? sigRaw.trim()
          : null,
    );
  }

  /// Mem-parsing string JSON berkas `.plg` dan memvalidasi integritas checksumnya.
  factory PaketEstafet.decode(String teks) {
    final decoded = jsonDecode(teks);
    if (decoded is! Map) {
      throw const FormatException('Berkas .plg harus berupa objek JSON');
    }
    final paket = PaketEstafet.fromJson(decoded.cast<String, Object?>());
    if (!paket.integritasValid) {
      throw const ApiException(
        'Checksum integritas paket estafet (.plg) tidak cocok. Berkas rusak atau telah diubah.',
      );
    }
    return paket;
  }
}
