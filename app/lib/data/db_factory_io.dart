import 'dart:io';

import 'package:papua_core/papua_core.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sembast/sembast_io.dart';

import 'sembast_enkripsi.dart';

/// Membuka basis data lokal Sembast terenkripsi (Encrypt-then-MAC) di
/// penyimpanan privat aplikasi Android (`allowBackup="false"`).
Future<Database> bukaDatabase() async {
  final dir = await getApplicationSupportDirectory();
  final berkasKunci = File(p.join(dir.path, '.plg_vault.key'));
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
  return databaseFactoryIo.openDatabase(
    p.join(dir.path, 'papualogistik_enc.db'),
    codec: buatSembastCodecTerenkripsi(kunci),
  );
}
