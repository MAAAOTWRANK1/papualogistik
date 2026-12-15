import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:papua_core/papua_core.dart';
import 'package:sqlite3/open.dart';
import 'package:sqlite3/sqlite3.dart';

bool _sqliteSiap = false;

/// Memastikan pustaka native SQLite termuat dengan fallback aman di Windows
/// (sqlite3.dll lokal -> Python312 DLL -> winsqlite3.dll bawaan Windows 10/11).
void _pastikanSqliteSiap() {
  if (_sqliteSiap) return;
  if (Platform.isWindows) {
    open.overrideFor(OperatingSystem.windows, () {
      final kandidat = [
        'sqlite3.dll',
        r'C:\Python312\DLLs\sqlite3.dll',
        '${Platform.environment['LOCALAPPDATA'] ?? ''}\\Programs\\Python\\Python312\\DLLs\\sqlite3.dll',
        'winsqlite3.dll',
      ];
      Object? lastErr;
      for (final path in kandidat) {
        if (path.trim().isEmpty) continue;
        try {
          return DynamicLibrary.open(path);
        } catch (e) {
          lastErr = e;
        }
      }
      throw StateError(
          'Tidak dapat memuat sqlite3.dll / winsqlite3.dll: $lastErr');
    });
  }
  _sqliteSiap = true;
}

/// Penyimpanan persisten Cloud Server berbasis SQLite dalam mode WAL
/// (`PRAGMA journal_mode=WAL; PRAGMA synchronous=NORMAL;`) yang tahan mati listrik,
/// cepat, dan mendukung auto-migrasi dari berkas monolithic `cloud.json`.
class SqliteCloudStore {
  final File berkasDb;
  late final Database _db;

  SqliteCloudStore(this.berkasDb) {
    _pastikanSqliteSiap();
    berkasDb.parent.createSync(recursive: true);
    _db = sqlite3.open(berkasDb.path);
    _db.execute('PRAGMA journal_mode=WAL;');
    _db.execute('PRAGMA synchronous=NORMAL;');
    _db.execute('PRAGMA busy_timeout=5000;');
    _db.execute('PRAGMA foreign_keys=ON;');
    _buatSkema();
  }

  void _buatSkema() {
    _db.execute('''
      CREATE TABLE IF NOT EXISTS kv_meta (
        k TEXT PRIMARY KEY,
        v TEXT NOT NULL
      );
      CREATE TABLE IF NOT EXISTS warga (
        id TEXT PRIMARY KEY,
        json TEXT NOT NULL
      );
      CREATE TABLE IF NOT EXISTS transaksi (
        id TEXT PRIMARY KEY,
        dibuat TEXT NOT NULL,
        json TEXT NOT NULL
      );
      CREATE TABLE IF NOT EXISTS konfirmasi (
        id TEXT PRIMARY KEY,
        json TEXT NOT NULL
      );
      CREATE TABLE IF NOT EXISTS batch_pembayaran (
        id TEXT PRIMARY KEY,
        json TEXT NOT NULL
      );
      CREATE TABLE IF NOT EXISTS audit_log (
        seq INTEGER PRIMARY KEY AUTOINCREMENT,
        json TEXT NOT NULL
      );
      CREATE TABLE IF NOT EXISTS diproses (
        id TEXT PRIMARY KEY
      );
      CREATE TABLE IF NOT EXISTS sesi (
        token TEXT PRIMARY KEY,
        json TEXT NOT NULL
      );
    ''');
  }

  /// Mengembalikan mode jurnal aktif (seharusnya `'wal'`).
  String get journalMode {
    final rs = _db.select('PRAGMA journal_mode;');
    if (rs.isEmpty) return '';
    return '${rs.first.values.first}'.toLowerCase();
  }

  /// Benar jika database belum memiliki data operasional (baru dibuat).
  bool get kosong {
    final rs = _db.select("SELECT 1 FROM kv_meta WHERE k = 'tarif' LIMIT 1;");
    return rs.isEmpty;
  }

  /// Memuat [CloudState] dari SQLite.
  /// Jika DB masih kosong dan [berkasJsonLama] ada, otomatis memigrasikan
  /// seluruh data dari JSON ke SQLite lalu mengarsipkannya menjadi `.migrated`.
  CloudState muat({
    required bool contoh,
    File? berkasJsonLama,
    void Function(String pesan)? onInfo,
  }) {
    if (!kosong) {
      return _bacaDariDb();
    }
    if (berkasJsonLama != null && berkasJsonLama.existsSync()) {
      final raw = (jsonDecode(berkasJsonLama.readAsStringSync()) as Map)
          .cast<String, Object?>();
      final state = CloudState.fromJson(raw);
      simpan(state);
      final arsip = File('${berkasJsonLama.path}.migrated');
      try {
        if (arsip.existsSync()) arsip.deleteSync();
        berkasJsonLama.renameSync(arsip.path);
      } on FileSystemException {
        berkasJsonLama.copySync(arsip.path);
        berkasJsonLama.deleteSync();
      }
      onInfo?.call(
        'Auto-migrasi selesai: ${berkasJsonLama.path} -> ${berkasDb.path} '
        '(arsip lama: ${arsip.path})',
      );
      return state;
    }
    final awal = contoh
        ? buatDataContoh(DateTime.now(), denganRiwayat: true)
        : buatStateProduksi(DateTime.now());
    simpan(awal);
    return awal;
  }

  CloudState _bacaDariDb() {
    final meta = <String, Object?>{};
    for (final row in _db.select('SELECT k, v FROM kv_meta;')) {
      meta[row['k'] as String] = jsonDecode(row['v'] as String);
    }
    final j = <String, Object?>{
      'kampung': meta['kampung'] ?? const [],
      'barang': meta['barang'] ?? const [],
      'agen': meta['agen'] ?? const [],
      'toko': meta['toko'] ?? const [],
      'tarif': meta['tarif'] ?? const [],
      'input': meta['input'] ?? const {},
      'pinHash': meta['pinHash'] ?? const {},
      'stok': meta['stok'] ?? const {},
      'mutasiStok': meta['mutasiStok'] ?? const [],
      'serahTunai': meta['serahTunai'] ?? const [],
      'warga': [
        for (final r in _db.select('SELECT json FROM warga;'))
          jsonDecode(r['json'] as String),
      ],
      'transaksi': [
        for (final r in _db.select('SELECT json FROM transaksi ORDER BY dibuat;'))
          jsonDecode(r['json'] as String),
      ],
      'konfirmasi': [
        for (final r in _db.select('SELECT json FROM konfirmasi;'))
          jsonDecode(r['json'] as String),
      ],
      'batch': [
        for (final r in _db.select('SELECT json FROM batch_pembayaran;'))
          jsonDecode(r['json'] as String),
      ],
      'audit': [
        for (final r in _db.select('SELECT json FROM audit_log ORDER BY seq;'))
          jsonDecode(r['json'] as String),
      ],
      'diproses': [
        for (final r in _db.select('SELECT id FROM diproses;'))
          r['id'] as String,
      ],
      'sesi': [
        for (final r in _db.select('SELECT json FROM sesi;'))
          jsonDecode(r['json'] as String),
      ],
    };
    return CloudState.fromJson(j);
  }

  /// Menyimpan seluruh [CloudState] secara atomik dalam satu transaksi SQLite WAL.
  /// Seluruh `PreparedStatement` ditutup di dalam `finally` agar bebas kebocoran handle.
  void simpan(CloudState s) {
    final j = s.toJson();
    _db.execute('BEGIN IMMEDIATE;');
    try {
      final upsertMeta =
          _db.prepare('INSERT OR REPLACE INTO kv_meta (k, v) VALUES (?, ?);');
      try {
        for (final key in const [
          'kampung',
          'barang',
          'agen',
          'toko',
          'tarif',
          'input',
          'pinHash',
          'stok',
          'mutasiStok',
          'serahTunai',
        ]) {
          upsertMeta.execute([key, jsonEncode(j[key])]);
        }
      } finally {
        upsertMeta.dispose();
      }

      _db.execute('DELETE FROM warga;');
      final insWarga =
          _db.prepare('INSERT INTO warga (id, json) VALUES (?, ?);');
      try {
        for (final w in s.warga.values) {
          insWarga.execute([w.id, jsonEncode(w.toJson())]);
        }
      } finally {
        insWarga.dispose();
      }

      _db.execute('DELETE FROM transaksi;');
      final insTx = _db.prepare(
          'INSERT INTO transaksi (id, dibuat, json) VALUES (?, ?, ?);');
      try {
        for (final t in s.transaksi.values) {
          insTx.execute([t.id, t.dibuat.toIso8601String(), jsonEncode(t.toJson())]);
        }
      } finally {
        insTx.dispose();
      }

      _db.execute('DELETE FROM konfirmasi;');
      final insKonf =
          _db.prepare('INSERT INTO konfirmasi (id, json) VALUES (?, ?);');
      try {
        for (final k in s.konfirmasi.values) {
          insKonf.execute([k.kirimanId, jsonEncode(k.toJson())]);
        }
      } finally {
        insKonf.dispose();
      }

      _db.execute('DELETE FROM batch_pembayaran;');
      final insBatch =
          _db.prepare('INSERT INTO batch_pembayaran (id, json) VALUES (?, ?);');
      try {
        for (final b in s.batch) {
          insBatch.execute([b.id, jsonEncode(b.toJson())]);
        }
      } finally {
        insBatch.dispose();
      }

      _db.execute('DELETE FROM audit_log;');
      final insAudit =
          _db.prepare('INSERT INTO audit_log (json) VALUES (?);');
      try {
        for (final a in s.audit) {
          insAudit.execute([jsonEncode(a.toJson())]);
        }
      } finally {
        insAudit.dispose();
      }

      _db.execute('DELETE FROM diproses;');
      final insDiproses =
          _db.prepare('INSERT OR IGNORE INTO diproses (id) VALUES (?);');
      try {
        for (final id in s.diproses) {
          insDiproses.execute([id]);
        }
      } finally {
        insDiproses.dispose();
      }

      _db.execute('DELETE FROM sesi;');
      final insSesi =
          _db.prepare('INSERT INTO sesi (token, json) VALUES (?, ?);');
      try {
        for (final sesi in s.sesi.values) {
          insSesi.execute([sesi.token, jsonEncode(sesi.toJson())]);
        }
      } finally {
        insSesi.dispose();
      }

      _db.execute('COMMIT;');
    } catch (_) {
      _db.execute('ROLLBACK;');
      rethrow;
    }
  }

  /// Menjalankan checkpoint WAL dan membuat salinan `.db.bak.<timestamp>` sebelum restore.
  File? cadangkanSebelumRestore() {
    if (!berkasDb.existsSync()) return null;
    try {
      _db.execute('PRAGMA wal_checkpoint(TRUNCATE);');
    } catch (_) {}
    final cap = DateTime.now().toUtc().millisecondsSinceEpoch;
    final salinan = File('${berkasDb.path}.bak.$cap');
    berkasDb.copySync(salinan.path);
    return salinan;
  }

  void tutup() {
    _db.dispose();
  }
}
