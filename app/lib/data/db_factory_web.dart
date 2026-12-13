import 'package:sembast/sembast_memory.dart';
import 'package:sembast_web/sembast_web.dart';

/// Basis data lokal di IndexedDB peramban (untuk demo build web).
/// Bila IndexedDB tidak tersedia (mis. frame tersandbox), memakai memori.
Future<Database> bukaDatabase() async {
  try {
    return await databaseFactoryWeb
        .openDatabase('papualogistik')
        .timeout(const Duration(seconds: 3));
  } catch (_) {
    return databaseFactoryMemory.openDatabase('papualogistik');
  }
}
