import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:papua_core/papua_core.dart';

/// Rate limiter in-memory anti brute-force untuk endpoint autentikasi PIN
/// (`/auth/masuk` dan `/auth/klaim-kantor`) berdasarkan kombinasi IP + pemilikId.
class AuthRateLimiter {
  final int maksGagal;
  final Duration durasiBlokir;
  final DateTime Function() clock;

  final Map<String, _RekamGagal> _rekam = {};

  AuthRateLimiter({
    this.maksGagal = 5,
    this.durasiBlokir = const Duration(minutes: 15),
    DateTime Function()? clock,
  }) : clock = clock ?? DateTime.now;

  String _kunci(String ip, String pemilikId) =>
      '${ip.trim()}|${pemilikId.trim().toUpperCase()}';

  /// Mengembalikan sisa durasi blokir bila masih diblokir, atau `null` bila diizinkan.
  Duration? sisaBlokir(String ip, String pemilikId) {
    final k = _kunci(ip, pemilikId);
    final r = _rekam[k];
    if (r == null || r.blokirSampai == null) return null;
    final sekarang = clock();
    if (!sekarang.isBefore(r.blokirSampai!)) {
      _rekam.remove(k);
      return null;
    }
    return r.blokirSampai!.difference(sekarang);
  }

  /// Mencatat satu percobaan autentikasi gagal. Bila mencapai [maksGagal],
  /// langsung mengaktifkan blokir sementara selama [durasiBlokir].
  Duration? catatGagal(String ip, String pemilikId) {
    final k = _kunci(ip, pemilikId);
    final sekarang = clock();
    final lama = _rekam[k];
    if (lama != null &&
        lama.blokirSampai != null &&
        !sekarang.isBefore(lama.blokirSampai!)) {
      _rekam.remove(k);
    }
    final baru = (_rekam[k]?.gagal ?? 0) + 1;
    if (baru >= maksGagal) {
      final sampai = sekarang.add(durasiBlokir);
      _rekam[k] = _RekamGagal(baru, sampai);
      return durasiBlokir;
    }
    _rekam[k] = _RekamGagal(baru, null);
    return null;
  }

  /// Menghapus catatan gagal setelah login berhasil.
  void reset(String ip, String pemilikId) {
    _rekam.remove(_kunci(ip, pemilikId));
  }

  /// Format pesan ramah pengguna dengan sisa waktu tunggu.
  static String formatPesanBlokir(Duration sisa) {
    final totalDetik = sisa.inSeconds < 1 ? 1 : sisa.inSeconds;
    final menit = totalDetik ~/ 60;
    final detik = totalDetik % 60;
    final waktu = menit > 0 ? '$menit menit $detik detik' : '$detik detik';
    return 'Terlalu banyak percobaan PIN gagal. Coba lagi dalam $waktu.';
  }
}

class _RekamGagal {
  final int gagal;
  final DateTime? blokirSampai;
  const _RekamGagal(this.gagal, this.blokirSampai);
}

/// Pengelola Auto-Backup harian ber-checksum SHA-256 ke folder `data/backups/`
/// dengan pembersihan otomatis backup lama melebihi [retensiHari] (default 14 hari).
class AutoBackupManager {
  final CloudService cloud;
  final Directory direktoriBackup;
  final int retensiHari;
  final DateTime Function() clock;
  Timer? _timer;

  AutoBackupManager(
    this.cloud,
    this.direktoriBackup, {
    this.retensiHari = 14,
    DateTime Function()? clock,
  }) : clock = clock ?? DateTime.now;

  /// Membuat snapshot backup ber-checksum sekarang, menyimpannya secara atomik,
  /// lalu membersihkan backup yang usianya melewati [retensiHari].
  Future<File> jalankanBackupSekarang({String oleh = 'AutoBackup'}) async {
    direktoriBackup.createSync(recursive: true);
    final snap = await cloud.buatBackup(oleh);
    final t = clock().toUtc();
    final cap = '${t.year.toString().padLeft(4, '0')}'
        '${t.month.toString().padLeft(2, '0')}'
        '${t.day.toString().padLeft(2, '0')}-'
        '${t.hour.toString().padLeft(2, '0')}'
        '${t.minute.toString().padLeft(2, '0')}'
        '${t.second.toString().padLeft(2, '0')}-'
        '${t.millisecond.toString().padLeft(3, '0')}';
    final file = File('${direktoriBackup.path}${Platform.pathSeparator}backup-$cap.json');
    final konten = jsonEncode(snap.toJson());
    final tmp = File('${file.path}.tmp')..writeAsStringSync(konten, flush: true);
    try {
      tmp.renameSync(file.path);
    } on FileSystemException {
      file.writeAsStringSync(konten, flush: true);
      if (tmp.existsSync()) tmp.deleteSync();
    }
    bersihkanBackupLama();
    return file;
  }

  /// Menghapus berkas `backup-*.json` yang lebih tua dari [retensiHari].
  int bersihkanBackupLama() {
    if (!direktoriBackup.existsSync()) return 0;
    final batas = clock().subtract(Duration(days: retensiHari));
    var terhapus = 0;
    for (final ent in direktoriBackup.listSync()) {
      if (ent is! File) continue;
      final nama = ent.uri.pathSegments.last;
      if (!nama.startsWith('backup-') || !nama.endsWith('.json')) continue;
      final stat = ent.statSync();
      if (stat.modified.isBefore(batas)) {
        try {
          ent.deleteSync();
          terhapus++;
        } catch (_) {}
      }
    }
    return terhapus;
  }

  /// Menjalankan jadwal auto-backup periodik (default setiap 24 jam).
  Timer mulaiJadwal({
    Duration interval = const Duration(hours: 24),
    void Function(File file)? onSukses,
    void Function(Object err)? onGalat,
  }) {
    _timer?.cancel();
    _timer = Timer.periodic(interval, (_) async {
      try {
        final f = await jalankanBackupSekarang();
        onSukses?.call(f);
      } catch (e) {
        onGalat?.call(e);
      }
    });
    return _timer!;
  }

  void hentikan() {
    _timer?.cancel();
    _timer = null;
  }
}

/// Kunci sensitif yang WAJIB disensor sebelum ditulis ke log.
const _kunciSensitif = {'pin', 'pinbaru', 'token', 'authorization'};

/// Menyensor field sensitif (`pin`, `pinBaru`, `token`, `authorization`) secara rekursif.
Map<String, Object?> redaksiDataSensitif(Map<String, Object?> data) {
  final out = <String, Object?>{};
  for (final e in data.entries) {
    final kLower = e.key.toLowerCase();
    if (_kunciSensitif.contains(kLower)) {
      out[e.key] = '[REDACTED]';
    } else if (e.value is Map) {
      out[e.key] = redaksiDataSensitif(
        (e.value as Map).cast<String, Object?>(),
      );
    } else if (e.value is List) {
      out[e.key] = [
        for (final item in (e.value as List))
          if (item is Map)
            redaksiDataSensitif(item.cast<String, Object?>())
          else
            item,
      ];
    } else {
      out[e.key] = e.value;
    }
  }
  return out;
}

final _polaSensitifTeks = RegExp(
  r'("?(?:pin|pinBaru|token|authorization)"?\s*[:=]\s*)(?:"[^"]*"|Bearer\s+\S+|\S+)',
  caseSensitive: false,
);

/// Menyensor pola kredensial (`pin`, `pinBaru`, `token`, `authorization`) di dalam teks log/error.
String redaksiTeksSensitif(String teks) => teks.replaceAllMapped(
      _polaSensitifTeks,
      (m) => '${m.group(1)}[REDACTED]',
    );

/// Structured JSON-lines file logger harian di folder `data/logs/`.
class StructuredFileLogger {
  final Directory direktoriLog;
  final DateTime Function() clock;

  StructuredFileLogger(
    this.direktoriLog, {
    DateTime Function()? clock,
  }) : clock = clock ?? DateTime.now;

  File berkasHariIni([DateTime? waktu]) {
    final t = (waktu ?? clock()).toUtc();
    final tgl = '${t.year.toString().padLeft(4, '0')}-'
        '${t.month.toString().padLeft(2, '0')}-'
        '${t.day.toString().padLeft(2, '0')}';
    return File('${direktoriLog.path}${Platform.pathSeparator}server-$tgl.log');
  }

  void catatRequest({
    required String method,
    required String path,
    required int status,
    required int durasiMs,
    String? perangkatId,
    String? ip,
    Object? error,
    Map<String, Object?>? ekstra,
  }) {
    try {
      direktoriLog.createSync(recursive: true);
      final sekarang = clock().toUtc();
      final entri = <String, Object?>{
        'ts': sekarang.toIso8601String(),
        'method': method,
        'path': path,
        'status': status,
        'perangkatId': perangkatId ?? '-',
        if (ip != null && ip.isNotEmpty) 'ip': ip,
        'durasiMs': durasiMs,
        if (error != null) 'error': redaksiTeksSensitif('$error'),
        if (ekstra != null) ...redaksiDataSensitif(ekstra),
      };
      berkasHariIni(sekarang).writeAsStringSync(
        '${jsonEncode(entri)}\n',
        mode: FileMode.append,
        flush: true,
      );
    } catch (_) {
      // Kegagalan menulis log tidak boleh menjatuhkan request operasional.
    }
  }
}

/// Penyimpanan berkas foto bukti lapangan di `data/media/` agar tidak membebani SQLite.
class MediaFileStore {
  final Directory direktoriMedia;

  MediaFileStore(this.direktoriMedia);

  static final _polaAman = RegExp(r'[^A-Za-z0-9_-]');

  /// Menyimpan payload foto base64 tervalidasi ke `data/media/<id>.jpg` (atau `.png`).
  /// Mengembalikan nama berkas tersimpan atau `null` bila payload tidak valid.
  String? simpanBase64(String id, String fotoBase64) {
    final bersih = sanitasiFotoBase64(fotoBase64);
    if (bersih == null) return null;
    try {
      final bytes = base64Decode(bersih);
      final ext = (bytes[0] == 0x89 && bytes[1] == 0x50) ? 'png' : 'jpg';
      final safeId = id.replaceAll(_polaAman, '_');
      if (safeId.isEmpty) return null;
      direktoriMedia.createSync(recursive: true);
      final nama = '$safeId.$ext';
      final file = File('${direktoriMedia.path}${Platform.pathSeparator}$nama');
      file.writeAsBytesSync(bytes, flush: true);
      return nama;
    } catch (_) {
      return null;
    }
  }
}
