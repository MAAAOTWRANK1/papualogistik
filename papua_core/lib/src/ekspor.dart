import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'auth.dart';

/// Jenis laporan CSV operasional yang dapat diekspor oleh Admin Kantor.
enum JenisLaporan { transaksi, pembayaran, mov, audit }

final _angkaNegatifMurni = RegExp(r'^-\d+(\.\d+)?$');

/// Menetralkan formula spreadsheet (`=`, `+`, `-`, `@`, `\t`, `\r`) agar berkas
/// CSV aman dibuka di Excel/LibreOffice tanpa eksekusi rumus tak diinginkan.
String sanitasiSelCsv(Object? nilai) {
  if (nilai == null) return '';
  var s = '$nilai';
  if (s.isEmpty) return '';
  final trimmed = s.trimLeft();
  final pertama = trimmed.isEmpty ? s[0] : trimmed[0];
  final berisiko = pertama == '=' ||
      pertama == '+' ||
      pertama == '@' ||
      s[0] == '\t' ||
      s[0] == '\r' ||
      (pertama == '-' && !_angkaNegatifMurni.hasMatch(trimmed));
  if (berisiko) {
    s = "'$s";
  }
  final perluKutip =
      s.contains(',') || s.contains('"') || s.contains('\n') || s.contains('\r');
  if (!perluKutip) return s;
  return '"${s.replaceAll('"', '""')}"';
}

/// Membentuk teks CSV RFC 4180 (CRLF) dengan proteksi injeksi formula.
String buatCsv(List<String> header, List<List<Object?>> baris) {
  final buf = StringBuffer();
  buf.write(header.map(sanitasiSelCsv).join(','));
  buf.write('\r\n');
  for (final r in baris) {
    buf.write(r.map(sanitasiSelCsv).join(','));
    buf.write('\r\n');
  }
  return buf.toString();
}

/// Menghitung checksum SHA-256 kanonis dari objek JSON data backup.
String hitungChecksumBackup(Map<String, Object?> data) {
  final kanonis = jsonEncode(_urutkanJson(data));
  return sha256.convert(utf8.encode(kanonis)).toString();
}

Object? _urutkanJson(Object? value) {
  if (value is num && value.isFinite && value == value.truncateToDouble()) {
    return value.toInt();
  }
  if (value is Map) {
    final keys = value.keys.map((e) => '$e').toList()..sort();
    return <String, Object?>{
      for (final k in keys) k: _urutkanJson(value[k]),
    };
  }
  if (value is List) {
    return value.map(_urutkanJson).toList();
  }
  return value;
}

/// Ringkasan isi snapshot backup untuk ditampilkan di UI Kantor.
class BackupRingkasan {
  final int kampung;
  final int barang;
  final int agen;
  final int toko;
  final int warga;
  final int transaksi;
  final int batch;

  const BackupRingkasan({
    required this.kampung,
    required this.barang,
    required this.agen,
    required this.toko,
    required this.warga,
    required this.transaksi,
    required this.batch,
  });

  Map<String, Object?> toJson() => {
        'kampung': kampung,
        'barang': barang,
        'agen': agen,
        'toko': toko,
        'warga': warga,
        'transaksi': transaksi,
        'batch': batch,
      };

  factory BackupRingkasan.fromJson(Map<String, Object?> j) {
    int req(String k) {
      final v = j[k];
      if (v is int) return v;
      if (v is num && v.isFinite) return v.round();
      throw FormatException('Field ringkasan "$k" harus bilangan bulat');
    }

    return BackupRingkasan(
      kampung: req('kampung'),
      barang: req('barang'),
      agen: req('agen'),
      toko: req('toko'),
      warga: req('warga'),
      transaksi: req('transaksi'),
      batch: req('batch'),
    );
  }
}

/// Snapshot backup database `cloud.json` ber-checksum SHA-256.
/// Token sesi perangkat aktif sengaja TIDAK dimasukkan ke snapshot backup.
class BackupSnapshot {
  static const int versiSkemaSaatIni = 1;

  final int versiSkema;
  final DateTime dibuatPada;
  final String dibuatOleh;
  final String checksumSha256;
  final BackupRingkasan ringkasan;
  final Map<String, Object?> data;

  const BackupSnapshot({
    required this.versiSkema,
    required this.dibuatPada,
    required this.dibuatOleh,
    required this.checksumSha256,
    required this.ringkasan,
    required this.data,
  });

  bool get checksumValid =>
      checksumSha256.isNotEmpty &&
      samaKonstan(hitungChecksumBackup(data), checksumSha256.toLowerCase());

  Map<String, Object?> toJson() => {
        'versiSkema': versiSkema,
        'dibuatPada': dibuatPada.toIso8601String(),
        'dibuatOleh': dibuatOleh,
        'checksumSha256': checksumSha256,
        'ringkasan': ringkasan.toJson(),
        'data': data,
      };

  factory BackupSnapshot.fromJson(Map<String, Object?> j) {
    final versi = j['versiSkema'];
    final dibuat = j['dibuatPada'];
    final oleh = j['dibuatOleh'];
    final checksum = j['checksumSha256'];
    final ringkasan = j['ringkasan'];
    final data = j['data'];
    if (versi is! num ||
        dibuat is! String ||
        oleh is! String ||
        checksum is! String ||
        ringkasan is! Map ||
        data is! Map) {
      throw const FormatException('Struktur berkas backup tidak valid');
    }
    return BackupSnapshot(
      versiSkema: versi.round(),
      dibuatPada: DateTime.parse(dibuat),
      dibuatOleh: oleh,
      checksumSha256: checksum.trim().toLowerCase(),
      ringkasan: BackupRingkasan.fromJson(ringkasan.cast<String, Object?>()),
      data: data.cast<String, Object?>(),
    );
  }
}
