import 'dart:io';

import 'package:papua_core/papua_core.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sembast/sembast_io.dart';

import 'sembast_enkripsi.dart';

/// Membuka basis data lokal Sembast terenkripsi (Encrypt-then-MAC) di
/// penyimpanan privat aplikasi Android (`allowBackup="false"`).
/// Jika ditemukan database lama tanpa enkripsi (`papualogistik.db`), seluruh
/// catatan `kv` dan `outbox_*` dimigrasikan otomatis ke `papualogistik_enc.db`
/// lalu file lama dihapus agar tidak ada outbox offline yang hilang saat upgrade.
Future<Database> bukaDatabase() async {
  final dir = await getApplicationSupportDirectory();
  return bukaDatabaseDiDirektori(dir.path);
}

/// Helper terpisah agar migrasi database terenkripsi dapat diuji langsung di unit test.
Future<Database> bukaDatabaseDiDirektori(String dirPath) async {
  final berkasKunci = File(p.join(dirPath, '.plg_vault.key'));
  String kunci;
  if (berkasKunci.existsSync()) {
    kunci = berkasKunci.readAsStringSync().trim();
    if (kunci.length < 16) {
      kunci = EnkripsiLokal.buatKunciPerangkatBaru();
      berkasKunci.writeAsStringSync(kunci, flush: true);
    }
  } else {
    kunci = EnkripsiLokal.buatKunciPerangkatBaru();
    berkasKunci.writeAsStringSync(kunci, flush: true);
  }

  final encPath = p.join(dirPath, 'papualogistik_enc.db');
  final legacyFile = File(p.join(dirPath, 'papualogistik.db'));
  final perluMigrasi = !File(encPath).existsSync() && legacyFile.existsSync();

  final encDb = await databaseFactoryIo.openDatabase(
    encPath,
    codec: buatSembastCodecTerenkripsi(kunci),
  );

  if (perluMigrasi) {
    await _migrasikanDbLama(legacyFile, encDb);
  }
  return encDb;
}

Future<void> _migrasikanDbLama(File legacyFile, Database encDb) async {
  Database? oldDb;
  try {
    oldDb = await databaseFactoryIo.openDatabase(legacyFile.path);
    final kv = StoreRef<String, Object?>('kv');
    final kvRecords = await kv.find(oldDb);
    final daftarPerangkat = <String>{
      'HP-AG01',
      'HP-AG02',
      'HP-AG03',
      'HP-TK01',
      'HP-TK02',
      'HP-TK03',
    };
    final rawDaftar = await kv.record('daftar_perangkat').get(oldDb);
    if (rawDaftar is List) {
      daftarPerangkat.addAll(rawDaftar.map((e) => '$e'));
    }

    final outboxMap = <String, List<Map<String, Object?>>>{};
    for (final dev in daftarPerangkat) {
      final st = intMapStoreFactory.store('outbox_$dev');
      final rs = await st.find(oldDb,
          finder: Finder(sortOrders: [SortOrder(Field.key)]));
      if (rs.isNotEmpty) {
        outboxMap[dev] = [for (final r in rs) Map<String, Object?>.of(r.value)];
      }
    }

    await encDb.transaction((txn) async {
      for (final r in kvRecords) {
        await kv.record(r.key).put(txn, r.value);
      }
      for (final entry in outboxMap.entries) {
        final st = intMapStoreFactory.store('outbox_${entry.key}');
        for (final item in entry.value) {
          await st.add(txn, item);
        }
      }
    });
  } catch (_) {
    // Jangan gagalkan startup jika file lama rusak; biarkan database baru tetap jalan.
    return;
  } finally {
    await oldDb?.close();
  }
  try {
    if (legacyFile.existsSync()) legacyFile.deleteSync();
  } catch (_) {}
}
