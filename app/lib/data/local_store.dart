import 'package:papua_core/papua_core.dart';
import 'package:sembast/sembast.dart';

/// Penyimpanan lokal perangkat (offline-first, atomik dengan transaksi Sembast).
///
/// * `kv`             pengaturan dan cache (master, warga, transaksi)
/// * `outbox_<id>`    antrean catatan yang belum terkirim, urut sesuai waktu
class LocalStore {
  final Database db;
  LocalStore(this.db);

  final _kv = StoreRef<String, Object?>('kv');
  StoreRef<int, Map<String, Object?>> _outbox(String perangkat) =>
      intMapStoreFactory.store('outbox_$perangkat');

  Future<Object?> baca(String key) => _kv.record(key).get(db);
  Future<void> tulis(String key, Object? value) =>
      _kv.record(key).put(db, value);
  Future<void> hapus(String key) => _kv.record(key).delete(db);

  Future<Map<String, Object?>?> bacaMap(String key) async {
    final v = await baca(key);
    return v is Map ? v.cast<String, Object?>() : null;
  }

  Future<List<CatatanSinkron>> outbox(String perangkat) async {
    final rs = await _outbox(perangkat).find(db,
        finder: Finder(sortOrders: [SortOrder(Field.key)]));
    final hasil = <CatatanSinkron>[];
    for (final r in rs) {
      try {
        hasil.add(CatatanSinkron.fromJson(r.value));
      } catch (_) {
        // Lewati catatan rusak tanpa membuat seluruh antrean gagal dimuat.
      }
    }
    return hasil;
  }

  Future<void> _catatPerangkat(DatabaseClient client, String perangkat) async {
    final raw = await _kv.record('daftar_perangkat').get(client);
    final set = <String>{
      if (raw is List) ...raw.map((e) => '$e'),
      perangkat,
    };
    await _kv.record('daftar_perangkat').put(client, set.toList());
  }

  Future<void> tambahOutbox(String perangkat, CatatanSinkron c) =>
      db.transaction((txn) async {
        await _catatPerangkat(txn, perangkat);
        await _outbox(perangkat).add(txn, c.toJson());
      });

  /// Menghapus catatan tertentu dari outbox perangkat.
  Future<void> hapusOutbox(String perangkat, Iterable<String> ids) async {
    final set = ids.toSet();
    if (set.isEmpty) return;
    await _outbox(perangkat).delete(db,
        finder: Finder(filter: Filter.custom((r) => set.contains(r['id']))));
  }

  /// Menyimpan hasil sinkron secara atomik: menghapus item outbox yang selesai
  /// sekaligus memperbarui cache perangkat dalam satu transaksi Sembast.
  Future<void> simpanHasilSinkron({
    required String perangkat,
    required Iterable<String> hapusIds,
    required Map<String, Object?> dataPerangkat,
  }) =>
      db.transaction((txn) async {
        await _catatPerangkat(txn, perangkat);
        final set = hapusIds.toSet();
        if (set.isNotEmpty) {
          await _outbox(perangkat).delete(txn,
              finder:
                  Finder(filter: Filter.custom((r) => set.contains(r['id']))));
        }
        await _kv.record('dev_$perangkat').put(txn, dataPerangkat);
      });

  /// Menghapus semua data lokal (dipakai "Reset demo") untuk semua perangkat
  /// yang pernah tercatat, tidak terbatas pada ID contoh.
  Future<void> kosongkan() async {
    final raw = await baca('daftar_perangkat');
    final perangkat = <String>{
      'HP-AG01',
      'HP-AG02',
      'HP-AG03',
      'HP-TK01',
      'HP-TK02',
      'HP-TK03',
      if (raw is List) ...raw.map((e) => '$e'),
    };
    await db.transaction((txn) async {
      await _kv.delete(txn);
      for (final p in perangkat) {
        await _outbox(p).delete(txn);
      }
    });
  }
}
