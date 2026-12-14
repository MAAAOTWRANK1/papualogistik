import 'dart:async';
import 'dart:io';

import 'package:args/args.dart';
import 'package:papua_core/papua_core.dart';
import 'package:papualogistik_server/server.dart';
import 'package:shelf/shelf_io.dart' as io;

/// Menjalankan server PapuaLogistik Digital di laptop lokal (Wi-Fi/Hotspot) atau cloud.
///
///   # Operasional bersih (SQLite WAL di data/papualogistik.db, auto-migrasi dari data/cloud.json):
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
        help:
            'Berkas penyimpanan (default: data/papualogistik.db untuk cloud, data/hub.json untuk hub)')
    ..addFlag('contoh',
        defaultsTo: false,
        help: 'Isi riwayat 30 hari data contoh bila berkas data belum ada')
    ..addFlag('seed-demo',
        defaultsTo: false,
        help:
            'Isi data demo realistis (3 distrik, warga, transaksi, & 8 akun RBAC) bila DB kosong')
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
        help:
            'PIN Admin Kantor awal (4-8 digit, opsional; jika kosong bisa diklaim dari HP Kantor)')
    ..addOption('cors',
        defaultsTo: Platform.environment['PLG_CORS_ORIGIN'],
        help: 'Daftar origin CORS dipisah koma (opsional)')
    ..addFlag('trust-proxy',
        defaultsTo: false,
        help:
            'Percayai header X-Forwarded-For hanya bila di belakang reverse proxy lokal (Caddy/Nginx)')
    ..addOption('kode-klaim',
        defaultsTo: Platform.environment['PLG_KODE_KLAIM'],
        help:
            'Kode bootstrap opsional untuk melindungi /auth/klaim-kantor pertama kali')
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
  final trustProxy = a['trust-proxy'] as bool;
  final kodeKlaim = a['kode-klaim'] as String?;
  final daftarLan = await _daftarAlamatLan(port);
  final pairingUrl = daftarLan.isNotEmpty ? daftarLan.first : 'http://localhost:$port';

  if (a['mode'] == 'cloud') {
    final dataArg = a['data'] as String?;
    final berkasDb = File(
      (dataArg == null || dataArg.trim().isEmpty)
          ? 'data/papualogistik.db'
          : (dataArg.endsWith('.json')
              ? '${dataArg.substring(0, dataArg.length - 5)}.db'
              : dataArg),
    );
    final berkasLegacyJson = File(
      (dataArg != null && dataArg.endsWith('.json'))
          ? dataArg
          : '${berkasDb.parent.path}${Platform.pathSeparator}cloud.json',
    );
    final dataDir = berkasDb.parent;
    final logger = StructuredFileLogger(
        Directory('${dataDir.path}${Platform.pathSeparator}logs'));
    final rateLimiter = AuthRateLimiter();

    final seedDemo = (a['seed-demo'] as bool) || (a['contoh'] as bool);
    final sqliteStore = SqliteCloudStore(berkasDb);
    final state = sqliteStore.muat(
      contoh: seedDemo,
      berkasJsonLama: berkasLegacyJson,
      onInfo: (msg) => stdout.writeln('[${DateTime.now()}] $msg'),
    );
    final mediaDir =
        Directory('${dataDir.path}${Platform.pathSeparator}media');
    final mediaStore = MediaFileStore(mediaDir);
    final cloud = CloudService(
      state,
      pinKantorEnv: pinKantor,
      onChanged: () => sqliteStore.simpan(state),
      onSimpanMedia: mediaStore.simpanBase64,
    );
    sqliteStore.simpan(state);

    // Auto-backup harian ke data/backups/ dengan retensi 14 hari.
    // Jalankan segera saat startup bila hari ini belum ada backup (aman untuk laptop non-24/7).
    final backupDir =
        Directory('${dataDir.path}${Platform.pathSeparator}backups');
    final autoBackup = AutoBackupManager(cloud, backupDir, retensiHari: 14);
    final bakAwal = await autoBackup.jalankanJikaBelumBackupHariIni();
    if (bakAwal != null) {
      stdout.writeln(
          '[${DateTime.now()}] Auto-backup harian awal tersimpan: ${bakAwal.path}');
    }
    autoBackup.mulaiJadwal(
      onSukses: (f) => stdout.writeln(
          '[${DateTime.now()}] Auto-backup harian tersimpan: ${f.path}'),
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
        mediaStore: mediaStore,
        pairingUrl: pairingUrl,
        pairingAlternatif: daftarLan,
        trustProxy: trustProxy,
        kodeKlaim: kodeKlaim,
        onBeforeRestore: () {
          final bak = sqliteStore.cadangkanSebelumRestore();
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
    stdout.writeln(
        'Database SQLite (${sqliteStore.journalMode.toUpperCase()}): ${berkasDb.absolute.path}');
    stdout.writeln('Log harian: ${logger.direktoriLog.absolute.path}');
    stdout.writeln(
        'Auto-backup harian (retensi 14 hari): ${backupDir.absolute.path}');
    final auth = await cloud.statusAuth();
    stdout.writeln(auth.kantorTerdaftar
        ? 'Proteksi PIN aktif: perangkat wajib masuk dengan PIN terdaftar.'
        : 'Pengaturan awal: buka aplikasi Android sebagai Kantor untuk membuat PIN Admin pertama.');
    _cetakInfoPairing(pairingUrl, daftarLan, s.port);
    if (seedDemo) {
      stdout.writeln('');
      stdout.writeln('========================================================');
      stdout.writeln('  AKUN DEMO SIAP LOGIN (--seed-demo) · PIN: $pinDemoDefault');
      stdout.writeln('========================================================');
      stdout.writeln('  AG01   : Agen Distribusi (Yosep Wenda · Kurima)');
      stdout.writeln('  AG02   : Agen Distribusi (Maria Kogoya · Bokondini)');
      stdout.writeln('  TK01   : Toko Kampung (Toko Kurima Jaya)');
      stdout.writeln('  TK02   : Toko Kampung (Kios Kayo)');
      stdout.writeln('  KEU01  : Keuangan (Batch Pembayaran & CSV Keuangan)');
      stdout.writeln('  LOG01  : Logistik (Status Kiriman & Estafet)');
      stdout.writeln('  MUTU01 : Petugas Mutu (Stock Opname, Kinerja & Audit)');
      stdout.writeln('  MGR01  : Manajer Koperasi (Akses Penuh, Tarif, Master, PDF)');
      stdout.writeln('========================================================');
    }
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
        pairingUrl: pairingUrl,
        pairingAlternatif: daftarLan,
        trustProxy: trustProxy,
      ),
      host,
      port,
    );
    stdout.writeln(
        'Hub ${hub.id} berjalan di http://${s.address.host}:${s.port}, meneruskan ke $up setiap ${a['interval']} detik');
    stdout.writeln(
        'Penyimpanan antrean hub persisten: ${berkas.absolute.path} (antrean saat ini: ${hub.jumlahAntrean})');
    _cetakInfoPairing(pairingUrl, daftarLan, s.port);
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

/// Mengembalikan daftar URL LAN IPv4 laptop, memprioritaskan adaptor fisik
/// Wi-Fi/Hotspot & Ethernet serta menyingkirkan adaptor virtual (VMware, WSL,
/// VirtualBox, Hyper-V, Docker, VPN) dari pilihan utama QR Pairing.
Future<List<String>> _daftarAlamatLan(int port) async {
  try {
    final ifaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4, includeLoopback: false);
    final kandidat = <({int skor, String url})>[];
    for (final iface in ifaces) {
      final nama = iface.name.toLowerCase();
      final isVirtual = _kataVirtual.any(nama.contains);
      final isWifi = nama.contains('wi-fi') ||
          nama.contains('wifi') ||
          nama.contains('wlan') ||
          nama.contains('wireless') ||
          nama == 'en0';
      final isEthernet = nama.contains('ethernet') ||
          nama.startsWith('eth') ||
          nama.startsWith('enp');
      for (final addr in iface.addresses) {
        final ip = addr.address;
        if (ip.startsWith('169.254.')) continue; // link-local tanpa DHCP
        final isPrivate = ip.startsWith('192.168.') ||
            ip.startsWith('10.') ||
            ip.startsWith('172.');
        var skor = 0;
        if (isVirtual) {
          skor = 100; // fallback paling akhir
        } else if (isWifi && isPrivate) {
          skor = 0; // prioritas tertinggi (Wi-Fi / Hotspot HP)
        } else if (isEthernet && isPrivate) {
          skor = 10; // prioritas kedua (LAN fisik)
        } else if (isPrivate) {
          skor = 20;
        } else {
          skor = 50;
        }
        kandidat.add((skor: skor, url: 'http://$ip:$port'));
      }
    }
    kandidat.sort((a, b) => a.skor.compareTo(b.skor));
    final fisik = kandidat.where((k) => k.skor < 100).map((k) => k.url).toList();
    if (fisik.isNotEmpty) return fisik;
    return kandidat.map((k) => k.url).toList();
  } catch (_) {
    return const [];
  }
}

const _kataVirtual = [
  'vmware',
  'vmnet',
  'virtualbox',
  'vbox',
  'vethernet',
  'wsl',
  'hyper-v',
  'docker',
  'vpn',
  'tun',
  'tap',
  'bluetooth',
  'hamachi',
  'radmin',
  'tailscale',
  'zerotier',
  'loopback',
];

/// Mencetak daftar IP LAN, tautan `/pairing`, dan ASCII QR Code di terminal.
void _cetakInfoPairing(String pairingUrl, List<String> daftarLan, int port) {
  if (daftarLan.isNotEmpty) {
    stdout.writeln(
        'Alamat yang bisa diakses dari HP Android di Wi-Fi/Hotspot yang sama:');
    for (final u in daftarLan) {
      stdout.writeln('  - $u');
    }
  }
  stdout.writeln('Halaman QR Pairing (browser laptop): http://localhost:$port/pairing');
  stdout.writeln(
      'Pindai QR Pairing berikut dari HP Android (Payload: ${buatPayloadPairing(pairingUrl)}):');
  stdout.write(renderAsciiQr(buatPayloadPairing(pairingUrl)));
}
