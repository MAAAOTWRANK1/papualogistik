import 'dart:async';
import 'dart:io';

import 'package:args/args.dart';
import 'package:papua_core/papua_core.dart';
import 'package:papualogistik_server/server.dart';
import 'package:shelf/shelf_io.dart' as io;

/// Menjalankan server PapuaLogistik Digital di laptop lokal (Wi-Fi/Hotspot) atau cloud.
///
///   # Operasional bersih (tanpa data dummy, persisten di data/cloud.json):
///   dart run bin/server.dart --mode cloud --port 8080
///
///   # Opsional menetapkan PIN Admin Kantor lewat env/argumen:
///   dart run bin/server.dart --mode cloud --port 8080 --pin-kantor 246810
///
///   # Mode demo/uji dengan riwayat contoh 30 hari:
///   dart run bin/server.dart --mode cloud --port 8080 --contoh
///
///   # Mode hub kecamatan (store & forward, persisten di data/hub.json):
///   dart run bin/server.dart --mode hub --port 8081 --upstream http://192.168.43.1:8080
Future<void> main(List<String> args) async {
  final p = ArgParser()
    ..addOption('mode', allowed: ['cloud', 'hub'], defaultsTo: 'cloud')
    ..addOption('port', defaultsTo: Platform.environment['PORT'] ?? '8080')
    ..addOption('host',
        defaultsTo: '0.0.0.0',
        help: 'Alamat bind (0.0.0.0 agar bisa diakses HP Android via Wi-Fi/Hotspot)')
    ..addOption('data',
        help: 'Berkas JSON penyimpanan (default: data/cloud.json atau data/hub.json)')
    ..addFlag('contoh',
        defaultsTo: false,
        help: 'Isi riwayat 30 hari data contoh bila berkas data belum ada')
    ..addOption('upstream', help: 'URL cloud (wajib untuk mode hub)')
    ..addOption('id', defaultsTo: 'HUB-01', help: 'ID hub (mode hub)')
    ..addOption('interval',
        defaultsTo: '60',
        help: 'Detik antar penerusan hub ke cloud (mode hub)')
    ..addOption('kunci',
        defaultsTo: Platform.environment['PLG_KUNCI'],
        help: 'Kunci API opsional tambahan untuk melindungi jaringan lokal')
    ..addOption('pin-kantor',
        defaultsTo: Platform.environment['PLG_PIN_KANTOR'],
        help: 'PIN Admin Kantor awal (4-8 digit, opsional; jika kosong bisa diklaim dari HP Kantor)')
    ..addOption('cors',
        defaultsTo: Platform.environment['PLG_CORS_ORIGIN'],
        help: 'Daftar origin CORS dipisah koma (opsional)')
    ..addFlag('help', abbr: 'h', negatable: false);
  final a = p.parse(args);
  if (a['help'] as bool) {
    stdout.writeln(p.usage);
    return;
  }
  final kunci = a['kunci'] as String?;
  final pinKantor = a['pin-kantor'] as String?;
  final corsRaw = a['cors'] as String?;
  final corsOrigins = (corsRaw == null || corsRaw.trim().isEmpty)
      ? null
      : corsRaw
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
  final port = int.parse(a['port'] as String);
  final host = a['host'] as String;

  if (a['mode'] == 'cloud') {
    final berkas = File((a['data'] as String?) ?? 'data/cloud.json');
    final dataDir = berkas.parent;
    final logger = StructuredFileLogger(
        Directory('${dataDir.path}${Platform.pathSeparator}logs'));
    final rateLimiter = AuthRateLimiter();
    final state = muatState(berkas, contoh: a['contoh'] as bool);
    final cloud = CloudService(
      state,
      pinKantorEnv: pinKantor,
      onChanged: () => simpanState(berkas, state),
    );
    simpanState(berkas, state);

    // Auto-backup harian ke data/backups/ dengan retensi 14 hari.
    final backupDir =
        Directory('${dataDir.path}${Platform.pathSeparator}backups');
    final autoBackup = AutoBackupManager(cloud, backupDir, retensiHari: 14);
    autoBackup.bersihkanBackupLama();
    autoBackup.mulaiJadwal(
      onSukses: (f) => stdout
          .writeln('[${DateTime.now()}] Auto-backup harian tersimpan: ${f.path}'),
      onGalat: (e) =>
          stderr.writeln('[${DateTime.now()}] Gagal auto-backup harian: $e'),
    );

    final s = await io.serve(
      ruteCloud(
        cloud,
        kunci: kunci,
        corsOrigins: corsOrigins,
        rateLimiter: rateLimiter,
        logger: logger,
        onBeforeRestore: () {
          final bak = cadangkanFileSebelumRestore(berkas);
          if (bak != null) {
            stdout.writeln(
                '[${DateTime.now()}] Salinan pengaman pra-restore dibuat: ${bak.path}');
          }
        },
      ),
      host,
      port,
    );
    stdout.writeln(
        'Cloud PapuaLogistik v$versiServerDefault berjalan di http://${s.address.host}:${s.port}');
    stdout.writeln('Penyimpanan persisten: ${berkas.absolute.path}');
    stdout.writeln('Log harian: ${logger.direktoriLog.absolute.path}');
    stdout.writeln('Auto-backup harian (retensi 14 hari): ${backupDir.absolute.path}');
    final auth = await cloud.statusAuth();
    stdout.writeln(auth.kantorTerdaftar
        ? 'Proteksi PIN aktif: perangkat wajib masuk dengan PIN terdaftar.'
        : 'Pengaturan awal: buka aplikasi Android sebagai Kantor untuk membuat PIN Admin pertama.');
    await _cetakAlamatLan(s.port);
  } else {
    final up = a['upstream'] as String?;
    if (up == null || up.trim().isEmpty) {
      stderr.writeln('Mode hub butuh --upstream (URL cloud)');
      exit(64);
    }
    final berkas = File((a['data'] as String?) ?? 'data/hub.json');
    final dataDir = berkas.parent;
    final logger = StructuredFileLogger(
        Directory('${dataDir.path}${Platform.pathSeparator}logs'));
    final rateLimiter = AuthRateLimiter();
    final upstreamBase = HttpCloudApi(up, kunci: kunci);
    late final HubService hub;
    hub = muatHubState(
      berkas,
      id: a['id'] as String,
      upstream: upstreamBase,
      buatUpstream: (sesi) =>
          upstreamBase.denganSesi(sesi?.token, sesi?.perangkatId),
      onChanged: () => simpanHubState(berkas, hub),
    );
    simpanHubState(berkas, hub);
    final s = await io.serve(
        ruteHub(
          hub,
          kunci: kunci,
          corsOrigins: corsOrigins,
          rateLimiter: rateLimiter,
          logger: logger,
        ),
        host,
        port);
    stdout.writeln(
        'Hub ${hub.id} berjalan di http://${s.address.host}:${s.port}, meneruskan ke $up setiap ${a['interval']} detik');
    stdout.writeln(
        'Penyimpanan antrean hub persisten: ${berkas.absolute.path} (antrean saat ini: ${hub.jumlahAntrean})');
    await _cetakAlamatLan(s.port);
    final detik = int.parse(a['interval'] as String);
    Timer.periodic(Duration(seconds: detik < 5 ? 5 : detik), (_) async {
      if (hub.sedangMeneruskan) return;
      try {
        final n = await hub.teruskan();
        if (n > 0) {
          stdout.writeln('[${DateTime.now()}] $n catatan diteruskan ke cloud');
        }
      } catch (e) {
        stdout.writeln(
            '[${DateTime.now()}] Cloud belum terjangkau, antrean (${hub.jumlahAntrean}) aman di disk: $e');
      }
    });
  }
}

/// Menampilkan IP lokal (Wi-Fi / Hotspot) laptop agar mudah dimasukkan di HP Android.
Future<void> _cetakAlamatLan(int port) async {
  try {
    final ifaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4, includeLoopback: false);
    final urls = <String>[];
    for (final iface in ifaces) {
      for (final addr in iface.addresses) {
        urls.add('  - http://${addr.address}:$port (${iface.name})');
      }
    }
    if (urls.isNotEmpty) {
      stdout.writeln(
          'Alamat yang bisa diakses dari HP Android di Wi-Fi/Hotspot yang sama:');
      for (final u in urls) {
        stdout.writeln(u);
      }
    }
  } catch (_) {}
}
