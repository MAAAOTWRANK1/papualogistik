import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:papua_core/papua_core.dart';
import 'package:papualogistik_server/server.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'package:test/test.dart';

void main() {
  late HttpServer cloudSrv, hubSrv;
  late CloudService cloud;
  late HubService hub;
  late HttpCloudApi hubUpstream;

  setUp(() async {
    cloud = CloudService(buatDataContoh(DateTime.now()));
    cloudSrv = await io.serve(ruteCloud(cloud, kunci: 'rahasia'), 'localhost', 0);
    hubUpstream =
        HttpCloudApi('http://localhost:${cloudSrv.port}', kunci: 'rahasia');
    hub = HubService(
      'HUB-T',
      hubUpstream,
      buatUpstream: (sesi) =>
          hubUpstream.denganSesi(sesi?.token, sesi?.perangkatId),
    );
    hubSrv = await io.serve(ruteHub(hub, kunci: 'rahasia'), 'localhost', 0);
  });
  tearDown(() async {
    hubUpstream.close();
    await hubSrv.close(force: true);
    await cloudSrv.close(force: true);
  });

  test('alur lengkap lewat HTTP: login PIN -> hub -> cloud -> batch bayar',
      () async {
    final kantorApi =
        HttpCloudApi('http://localhost:${cloudSrv.port}', kunci: 'rahasia');
    final agenViaHub =
        HttpCloudApi('http://localhost:${hubSrv.port}', kunci: 'rahasia');
    addTearDown(() {
      kantorApi.close();
      agenViaHub.close();
    });

    // Login PIN Kantor & Agen
    final sesiKantor = await kantorApi.masuk(
      peran: Peran.manajer,
      pemilikId: 'KANTOR',
      perangkatId: 'HP-KANTOR',
      pin: pinDemoDefault,
    );
    kantorApi.aturSesi(
        token: sesiKantor.token, idPerangkat: sesiKantor.perangkatId);

    final sesiAgen = await agenViaHub.masuk(
      peran: Peran.agen,
      pemilikId: 'AG01',
      perangkatId: 'HP1',
      pin: pinDemoDefault,
    );
    agenViaHub.aturSesi(
        token: sesiAgen.token, idPerangkat: sesiAgen.perangkatId);

    final m = await kantorApi.master();
    final items = [ItemTransaksi('kopi', 2, 55000)];
    final t = Transaksi(
      id: 'AG01-99999-TEST',
      jenis: JenisTransaksi.setor,
      agenId: 'AG01',
      kampungId: 'K01',
      wargaId: 'W-AG01-0002',
      items: items,
      tarifVersi: m.tarif.versi,
      tarif: m.tarif.hitung(items, m.barangById, m.kampungById['K01']!).total,
      dibuat: DateTime.now(),
    );
    final req = SyncRequest(
        perangkatId: 'HP1',
        peran: Peran.agen,
        pemilikId: 'AG01',
        catatan: [CatatanSinkron(t.id, 'transaksi', t.toJson())],
        waktuPerangkat: DateTime.now());
    final r = await agenViaHub.sinkron(req);
    expect(r.tujuan, 'hub');
    expect(cloud.state.transaksi.containsKey(t.id), isFalse);
    expect(await hub.teruskan(), 1);
    expect(cloud.state.transaksi.containsKey(t.id), isTrue);

    final b = await kantorApi.buatBatch('Keuangan');
    expect(b.transaksiIds, contains(t.id));
    await kantorApi.setujuiBatch(b.id, 'Kepala Keuangan');
    final dibayar = await kantorApi.bayarBatch(b.id, 'Keuangan');
    expect(dibayar.status, StatusBatch.dibayar);
    final d = await kantorApi.dashboard();
    expect(d.mov, hasLength(5));
    expect(await kantorApi.audit(batas: 5), hasLength(5));
  });

  test('keamanan HTTP: tanpa sesi ditolak 401, spoofing peran/perangkat ditolak 403',
      () async {
    final tanpaKunci = HttpCloudApi('http://localhost:${cloudSrv.port}');
    final agenApi =
        HttpCloudApi('http://localhost:${cloudSrv.port}', kunci: 'rahasia');
    addTearDown(() {
      tanpaKunci.close();
      agenApi.close();
    });

    // Tanpa kunci API ditolak
    expect(tanpaKunci.master(), throwsA(isA<ApiException>()));

    // Tanpa login PIN ditolak 401 saat akses dashboard/sinkron
    expect(agenApi.dashboard(), throwsA(isA<ApiException>()));

    // Login sebagai agen AG01
    final sesiAgen = await agenApi.masuk(
      peran: Peran.agen,
      pemilikId: 'AG01',
      perangkatId: 'HP-AG01',
      pin: pinDemoDefault,
    );
    agenApi.aturSesi(token: sesiAgen.token, idPerangkat: sesiAgen.perangkatId);

    // Agen tidak boleh mengakses rute Kantor (dashboard / CRUD master) -> 403
    expect(agenApi.dashboard(), throwsA(isA<ApiException>()));
    expect(
      agenApi.simpanKampung(
          const Kampung('K99', 'Palsu', 'Palsu', 1), 'Peretas'),
      throwsA(isA<ApiException>()),
    );

    // Spoofing pemilikId (AG01 mencoba kirim atas nama AG02) ditolak 403
    expect(
      agenApi.sinkron(SyncRequest(
        perangkatId: 'HP-AG01',
        peran: Peran.agen,
        pemilikId: 'AG02',
        catatan: const [],
        waktuPerangkat: DateTime.now(),
      )),
      throwsA(isA<ApiException>()),
    );

    // Token valid tapi header X-Perangkat-Id dipalsukan -> 401
    final spoofDev = await http.get(
      Uri.parse('http://localhost:${cloudSrv.port}/dashboard'),
      headers: {
        'x-api-key': 'rahasia',
        'authorization': 'Bearer ${sesiAgen.token}',
        'x-perangkat-id': 'HP-LAIN',
      },
    );
    expect(spoofDev.statusCode, 401);
  });

  test('CRUD Master Data & atur PIN perangkat lewat HTTP (khusus Kantor)',
      () async {
    final kantorApi =
        HttpCloudApi('http://localhost:${cloudSrv.port}', kunci: 'rahasia');
    addTearDown(kantorApi.close);

    final sesi = await kantorApi.masuk(
      peran: Peran.manajer,
      pemilikId: 'KANTOR',
      perangkatId: 'HP-KANTOR',
      pin: pinDemoDefault,
    );
    kantorApi.aturSesi(token: sesi.token, idPerangkat: sesi.perangkatId);

    // JSON tipe salah dijawab 400 bukan 500
    final badRes = await http.post(
      Uri.parse('http://localhost:${cloudSrv.port}/tarif'),
      headers: {
        'content-type': 'application/json',
        'x-api-key': 'rahasia',
        'authorization': 'Bearer ${sesi.token}',
        'x-perangkat-id': sesi.perangkatId,
      },
      body: '{"biayaTetap":"bukan-angka","perKg":{},"oleh":"Admin"}',
    );
    expect(badRes.statusCode, 400);

    // Tambah kampung, barang, agen, toko, lalu set PIN agen baru
    await kantorApi.simpanKampung(
      const Kampung('K10', 'Wamena', 'Wamena', 1),
      'Admin Kantor',
    );
    await kantorApi.simpanBarang(
      const Barang('madu', 'Madu Baliem', 'botol', 0.5, 110000, JenisBarang.setor),
      'Admin Kantor',
    );
    await kantorApi.simpanAgen(
      const Agen('AG09', 'Lukas Murib', ['K10']),
      'Admin Kantor',
    );
    await kantorApi.simpanToko(
      const Toko('TK09', 'Kios Honai', 'K10'),
      'Admin Kantor',
    );
    await kantorApi.aturPinPerangkat(
      peran: Peran.agen,
      pemilikId: 'AG09',
      pinBaru: '778899',
      oleh: 'Admin Kantor',
    );

    final m = await kantorApi.master();
    expect(m.kampungById['K10']?.nama, 'Wamena');
    expect(m.barangById['madu']?.harga, 110000);
    expect(m.agenById['AG09']?.nama, 'Lukas Murib');
    expect(m.tokoById['TK09']?.nama, 'Kios Honai');

    // Agen baru langsung bisa masuk dengan PIN yang baru diatur Kantor
    final sesiBaru = await kantorApi.masuk(
      peran: Peran.agen,
      pemilikId: 'AG09',
      perangkatId: 'HP-AG09',
      pin: '778899',
    );
    expect(sesiBaru.pemilikId, 'AG09');
  });

  test('persistensi Hub ke disk dan pemulihan setelah restart', () async {
    final dir = Directory.systemTemp.createTempSync('plg_hub_test_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/hub.json');
    final base =
        HttpCloudApi('http://localhost:${cloudSrv.port}', kunci: 'rahasia');
    addTearDown(base.close);

    final h1 = muatHubState(
      file,
      id: 'HUB-DISK',
      upstream: base,
      buatUpstream: (s) => base.denganSesi(s?.token, s?.perangkatId),
    );
    await h1.masuk(
      peran: Peran.agen,
      pemilikId: 'AG01',
      perangkatId: 'HP-AG01',
      pin: pinDemoDefault,
    );
    final m = await base.master();
    final items = [ItemTransaksi('kopi', 2, 55000)];
    final t = Transaksi(
      id: 'AG01-88888-DISK',
      jenis: JenisTransaksi.setor,
      agenId: 'AG01',
      kampungId: 'K01',
      wargaId: 'W-AG01-0002',
      items: items,
      tarifVersi: m.tarif.versi,
      tarif: m.tarif.hitung(items, m.barangById, m.kampungById['K01']!).total,
      dibuat: DateTime.now(),
    );
    await h1.sinkron(SyncRequest(
      perangkatId: 'HP-AG01',
      peran: Peran.agen,
      pemilikId: 'AG01',
      catatan: [CatatanSinkron(t.id, 'transaksi', t.toJson())],
      waktuPerangkat: DateTime.now(),
    ));
    simpanHubState(file, h1);

    final h2 = muatHubState(
      file,
      id: 'HUB-DISK',
      upstream: base,
      buatUpstream: (s) => base.denganSesi(s?.token, s?.perangkatId),
    );
    expect(h2.jumlahAntrean, 1);
    expect(await h2.teruskan(), 1);
    expect(cloud.state.transaksi.containsKey(t.id), isTrue);
  });

  test('Fase 3 HTTP: ekspor CSV, backup/restore, pra-restore disk, & soft-delete',
      () async {
    final kantorApi =
        HttpCloudApi('http://localhost:${cloudSrv.port}', kunci: 'rahasia');
    final agenApi =
        HttpCloudApi('http://localhost:${cloudSrv.port}', kunci: 'rahasia');
    addTearDown(() {
      kantorApi.close();
      agenApi.close();
    });

    final sesiKantor = await kantorApi.masuk(
      peran: Peran.manajer,
      pemilikId: 'KANTOR',
      perangkatId: 'HP-KANTOR',
      pin: pinDemoDefault,
    );
    kantorApi.aturSesi(
        token: sesiKantor.token, idPerangkat: sesiKantor.perangkatId);

    final sesiAgen = await agenApi.masuk(
      peran: Peran.agen,
      pemilikId: 'AG01',
      perangkatId: 'HP-AG01',
      pin: pinDemoDefault,
    );
    agenApi.aturSesi(token: sesiAgen.token, idPerangkat: sesiAgen.perangkatId);

    // 1. Ekspor CSV hanya boleh untuk Kantor (Agen ditolak 403)
    await expectLater(
      agenApi.eksporCsv(JenisLaporan.transaksi),
      throwsA(isA<ApiException>()),
    );
    final csv = await kantorApi.eksporCsv(JenisLaporan.transaksi);
    expect(csv, contains('ID Transaksi'));
    final csvMov = await kantorApi.eksporCsv(JenisLaporan.mov);
    expect(csvMov, contains('M1'));

    // 2. Backup & Restore lewat HTTP (Agen ditolak 403, Kantor berhasil & sesi tetap aktif)
    await expectLater(
      agenApi.buatBackup('Peretas'),
      throwsA(isA<ApiException>()),
    );
    final snap = await kantorApi.buatBackup('Admin Kantor');
    expect(snap.checksumValid, isTrue);
    expect(snap.data['sesi'], isEmpty);

    await kantorApi.simpanKampung(
      const Kampung('K98', 'Sementara', 'Sementara', 1),
      'Admin Kantor',
    );
    expect((await kantorApi.master()).kampungById.containsKey('K98'), isTrue);

    final hasilRestore =
        await kantorApi.pulihkanBackup(snap, 'Admin Kantor');
    expect(hasilRestore.transaksi, snap.ringkasan.transaksi);
    expect((await kantorApi.master()).kampungById.containsKey('K98'), isFalse);

    // 3. Soft-delete Agen langsung mencabut sesi aktif AG01 lewat HTTP
    final sesiAgen2 = await agenApi.masuk(
      peran: Peran.agen,
      pemilikId: 'AG01',
      perangkatId: 'HP-AG01',
      pin: pinDemoDefault,
    );
    agenApi.aturSesi(token: sesiAgen2.token, idPerangkat: sesiAgen2.perangkatId);
    final ag01 = (await kantorApi.master()).agenById['AG01']!;
    await kantorApi.simpanAgen(ag01.copyWith(aktif: false), 'Admin Kantor');

    await expectLater(
      agenApi.sinkron(SyncRequest(
        perangkatId: 'HP-AG01',
        peran: Peran.agen,
        pemilikId: 'AG01',
        catatan: const [],
        waktuPerangkat: DateTime.now(),
      )),
      throwsA(isA<ApiException>()),
    );

    // 4. Salinan pengaman pra-restore di disk membuat file .bak.<timestamp>
    final dir = Directory.systemTemp.createTempSync('plg_bak_test_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final berkas = File('${dir.path}/cloud.json');
    simpanState(berkas, cloud.state);
    final bak = cadangkanFileSebelumRestore(berkas);
    expect(bak, isNotNull);
    expect(bak!.existsSync(), isTrue);

    // 5. Hub teruskan(): satu perangkat dicabut (401) tidak memblokir perangkat lain
    final ag02ViaHub =
        HttpCloudApi('http://localhost:${hubSrv.port}', kunci: 'rahasia');
    addTearDown(ag02ViaHub.close);
    final sAg02 = await ag02ViaHub.masuk(
      peran: Peran.agen,
      pemilikId: 'AG02',
      perangkatId: 'HP-AG02',
      pin: pinDemoDefault,
    );
    ag02ViaHub.aturSesi(token: sAg02.token, idPerangkat: sAg02.perangkatId);
    final m2 = await kantorApi.master();
    final items2 = [ItemTransaksi('kopi', 2, 55000)];
    final wAg02 = cloud.state.warga.values
        .firstWhere((w) => w.agenId == 'AG02' && w.kampungId == 'K03');
    final t2 = Transaksi(
      id: 'AG02-77777-HUBISO',
      jenis: JenisTransaksi.setor,
      agenId: 'AG02',
      kampungId: wAg02.kampungId,
      wargaId: wAg02.id,
      items: items2,
      tarifVersi: m2.tarif.versi,
      tarif: m2.tarif
          .hitung(items2, m2.barangById, m2.kampungById[wAg02.kampungId]!)
          .total,
      dibuat: DateTime.now(),
    );
    await ag02ViaHub.sinkron(SyncRequest(
      perangkatId: 'HP-AG02',
      peran: Peran.agen,
      pemilikId: 'AG02',
      catatan: [CatatanSinkron(t2.id, 'transaksi', t2.toJson())],
      waktuPerangkat: DateTime.now(),
    ));
    expect(await hub.teruskan(), greaterThanOrEqualTo(1));
    expect(cloud.state.transaksi.containsKey(t2.id), isTrue);
  });

  test('Fase 4: Rate limiter 429 pada /auth/masuk, versi protokol 426, & /status',
      () async {
    var waktu = DateTime(2026, 6, 1, 10, 0);
    final limiter = AuthRateLimiter(
      maksGagal: 5,
      durasiBlokir: const Duration(minutes: 15),
      clock: () => waktu,
    );
    final logDir = Directory.systemTemp.createTempSync('plg_log_test_');
    addTearDown(() => logDir.deleteSync(recursive: true));
    final logger = StructuredFileLogger(logDir, clock: () => waktu);

    final c4 = CloudService(buatDataContoh(waktu, denganRiwayat: false),
        clock: () => waktu);
    final srv4 = await io.serve(
      ruteCloud(
        c4,
        kunci: 'rahasia',
        rateLimiter: limiter,
        logger: logger,
        trustProxy: true,
      ),
      'localhost',
      0,
    );
    addTearDown(() => srv4.close(force: true));

    // 1. /status mengembalikan serverVersion & minAppVersion
    final stRes = await http.get(Uri.parse('http://localhost:${srv4.port}/status'));
    expect(stRes.statusCode, 200);
    final stJson = jsonDecode(stRes.body) as Map<String, Object?>;
    expect(stJson['serverVersion'], versiServerDefault);
    expect(stJson['minAppVersion'], minVersiAplikasiDefault);

    // 2. X-App-Version terlalu lama ditolak 426 Upgrade Required
    final oldVer = await http.get(
      Uri.parse('http://localhost:${srv4.port}/master'),
      headers: {
        'x-api-key': 'rahasia',
        'x-app-version': '0.1.0',
      },
    );
    expect(oldVer.statusCode, 426);

    // 3. 5 kali PIN salah -> percobaan ke-6 diblokir HTTP 429
    Future<http.Response> cobaMasuk(String pemilik, String pin) => http.post(
          Uri.parse('http://localhost:${srv4.port}/auth/masuk'),
          headers: {
            'content-type': 'application/json',
            'x-api-key': 'rahasia',
            'x-app-version': versiAplikasiDefault,
            'x-forwarded-for': '192.168.43.55',
          },
          body: jsonEncode({
            'peran': 'agen',
            'pemilikId': pemilik,
            'perangkatId': 'HP-$pemilik',
            'pin': pin,
          }),
        );

    for (var i = 0; i < 5; i++) {
      final r = await cobaMasuk('AG01', '9999');
      expect(r.statusCode, 401);
    }
    final blocked = await cobaMasuk('AG01', pinDemoDefault);
    expect(blocked.statusCode, 429);
    expect(blocked.headers['retry-after'], isNotNull);
    final blockedBody = jsonDecode(blocked.body) as Map<String, Object?>;
    expect('${blockedBody['galat']}', contains('menit'));

    // Pemilik lain (AG02) di IP sama tidak ikut terblokir
    final ag02Ok = await cobaMasuk('AG02', pinDemoDefault);
    expect(ag02Ok.statusCode, 200);

    // Setelah 15 menit, blokir AG01 otomatis berakhir
    waktu = waktu.add(const Duration(minutes: 15, seconds: 1));
    final ag01Ok = await cobaMasuk('AG01', pinDemoDefault);
    expect(ag01Ok.statusCode, 200);

    // 4. Structured file logger mencatat request & tidak membocorkan PIN/token
    final logFile = logger.berkasHariIni(waktu);
    expect(logFile.existsSync(), isTrue);
    final logIsi = logFile.readAsStringSync();
    expect(logIsi, contains('/auth/masuk'));
    expect(logIsi, isNot(contains('9999')));
    expect(logIsi, isNot(contains(pinDemoDefault)));

    // Uji redaksi data sensitif secara langsung
    final redacted = redaksiDataSensitif({
      'pin': '123456',
      'pinBaru': '654321',
      'token': 'abcdef',
      'authorization': 'Bearer secret',
      'aman': 'ok',
    });
    expect(redacted['pin'], '[REDACTED]');
    expect(redacted['pinBaru'], '[REDACTED]');
    expect(redacted['token'], '[REDACTED]');
    expect(redacted['authorization'], '[REDACTED]');
    expect(redacted['aman'], 'ok');
  });

  test('Fase 4: Auto-Backup harian ber-checksum SHA-256 & pembersihan retensi 14 hari',
      () async {
    final dir = Directory.systemTemp.createTempSync('plg_autobak_test_');
    addTearDown(() => dir.deleteSync(recursive: true));

    final sekarang = DateTime.now();
    // Buat file backup lama (20 hari lalu) yang harus otomatis dihapus
    final lama = File('${dir.path}${Platform.pathSeparator}backup-20200101-000000.json')
      ..writeAsStringSync('{}');
    lama.setLastModifiedSync(sekarang.subtract(const Duration(days: 20)));

    final mgr = AutoBackupManager(cloud, dir, retensiHari: 14, clock: () => sekarang);
    final baru = await mgr.jalankanBackupSekarang();

    expect(baru.existsSync(), isTrue);
    expect(lama.existsSync(), isFalse);

    final snap = BackupSnapshot.fromJson(
      (jsonDecode(baru.readAsStringSync()) as Map).cast<String, Object?>(),
    );
    expect(snap.checksumValid, isTrue);
    expect(snap.dibuatOleh, 'AutoBackup');
  });

  test('Fase 5: Migrasi otomatis cloud.json -> SQLite WAL mode & backup', () {
    final dir = Directory.systemTemp.createTempSync('plg_sqlite_test_');
    addTearDown(() => dir.deleteSync(recursive: true));

    final jsonLama = File('${dir.path}${Platform.pathSeparator}cloud.json');
    final dbFile = File('${dir.path}${Platform.pathSeparator}papualogistik.db');
    final stateAwal = buatDataContoh(DateTime(2026, 6, 1), denganRiwayat: true);
    simpanState(jsonLama, stateAwal);
    expect(jsonLama.existsSync(), isTrue);

    // 1. Auto-migrasi dari cloud.json -> SQLite WAL + arsip cloud.json.migrated
    final store = SqliteCloudStore(dbFile);
    addTearDown(store.tutup);
    expect(store.journalMode, 'wal');

    final dimuat = store.muat(contoh: false, berkasJsonLama: jsonLama);
    expect(dimuat.transaksi.length, stateAwal.transaksi.length);
    expect(dimuat.warga.length, stateAwal.warga.length);
    expect(jsonLama.existsSync(), isFalse);
    expect(File('${jsonLama.path}.migrated').existsSync(), isTrue);

    // 2. Buka ulang dari SQLite (persisten) & cek salinan pra-restore
    final store2 = SqliteCloudStore(dbFile);
    addTearDown(store2.tutup);
    final ulang = store2.muat(contoh: false);
    expect(ulang.transaksi.length, stateAwal.transaksi.length);
    final bak = store2.cadangkanSebelumRestore();
    expect(bak, isNotNull);
    expect(bak!.existsSync(), isTrue);
  });

  test('Fase 5: QR Pairing (/pairing & parser), MediaFileStore, & POST /estafet',
      () async {
    // 1. Parser QR Pairing & ASCII QR
    final payload = buatPayloadPairing('http://192.168.43.12:8080');
    expect(parsePayloadPairing(payload), 'http://192.168.43.12:8080');
    expect(parsePayloadPairing('http://192.168.43.12:8080/'),
        'http://192.168.43.12:8080');
    expect(parsePayloadPairing('bukan-url'), isNull);
    expect(renderAsciiQr(payload), isNotEmpty);

    // 2. Endpoint GET /pairing mengembalikan HTML dengan SVG QR
    final pairRes =
        await http.get(Uri.parse('http://localhost:${cloudSrv.port}/pairing'));
    expect(pairRes.statusCode, 200);
    expect(pairRes.body, contains('<svg'));
    expect(pairRes.body, contains('PapuaLogistik Digital'));

    // 3. MediaFileStore menyimpan JPEG valid ke folder media/
    final mediaDir = Directory.systemTemp.createTempSync('plg_media_test_');
    addTearDown(() => mediaDir.deleteSync(recursive: true));
    final media = MediaFileStore(mediaDir);
    final jpegB64 = base64Encode([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10]);
    final nama = media.simpanBase64('AG01-TX-01', jpegB64);
    expect(nama, 'AG01-TX-01.jpg');
    expect(File('${mediaDir.path}${Platform.pathSeparator}$nama').existsSync(),
        isTrue);
    expect(media.simpanBase64('BAD', base64Encode([1, 2, 3, 4])), isNull);
    expect(media.bacaMedia('AG01-TX-01.jpg'), isNotNull);
    expect(media.bacaMedia('../papualogistik.db'), isNull);

    // 4. POST /estafet meneruskan paket .plg bertanda tangan HMAC milik AG01 lewat sesi Kantor
    final kantorApi =
        HttpCloudApi('http://localhost:${cloudSrv.port}', kunci: 'rahasia');
    final ag01Api =
        HttpCloudApi('http://localhost:${cloudSrv.port}', kunci: 'rahasia');
    addTearDown(() {
      kantorApi.close();
      ag01Api.close();
    });
    final sesiKantor = await kantorApi.masuk(
      peran: Peran.manajer,
      pemilikId: 'KANTOR',
      perangkatId: 'HP-KANTOR',
      pin: pinDemoDefault,
    );
    kantorApi.aturSesi(
        token: sesiKantor.token, idPerangkat: sesiKantor.perangkatId);
    final sesiAg01 = await ag01Api.masuk(
      peran: Peran.agen,
      pemilikId: 'AG01',
      perangkatId: 'HP-AG01',
      pin: pinDemoDefault,
    );

    final m = await kantorApi.master();
    final wAg01 =
        cloud.state.warga.values.firstWhere((w) => w.agenId == 'AG01');
    final items = [ItemTransaksi('kopi', 2, 55000)];
    final t = Transaksi(
      id: 'AG01-88888-ESTAFET-HTTP',
      jenis: JenisTransaksi.setor,
      agenId: 'AG01',
      kampungId: wAg01.kampungId,
      wargaId: wAg01.id,
      items: items,
      tarifVersi: m.tarif.versi,
      tarif: m.tarif
          .hitung(items, m.barangById, m.kampungById[wAg01.kampungId]!)
          .total,
      dibuat: DateTime.now(),
      gps: const KoordinatGps(lat: -4.09, lng: 138.94, akurasi: 10),
    );
    // Paket tanpa HMAC ditolak 403
    final paketTanpaHmac = PaketEstafet.buat(
      idPaket: 'PLG-AG01-UNSIGNED',
      perangkatId: 'HP-AG01',
      peran: Peran.agen,
      pemilikId: 'AG01',
      dibuatPada: DateTime.now(),
      catatan: [CatatanSinkron(t.id, 'transaksi', t.toJson())],
    );
    await expectLater(
      kantorApi.teruskanEstafet(paketTanpaHmac, 'Admin Kantor'),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 403)),
    );

    // Paket bertanda tangan HMAC valid diterima & tidak membocorkan PII warga
    final paket = PaketEstafet.buat(
      idPaket: 'PLG-AG01-HTTP',
      perangkatId: 'HP-AG01',
      peran: Peran.agen,
      pemilikId: 'AG01',
      dibuatPada: DateTime.now(),
      catatan: [CatatanSinkron(t.id, 'transaksi', t.toJson())],
      kunciHmac: sesiAg01.kunciEstafet,
    );
    final r1 = await kantorApi.teruskanEstafet(paket, 'Admin Kantor');
    expect(r1.diterima, [t.id]);
    expect(r1.warga, isEmpty);
    expect(r1.transaksi, isEmpty);
    final r2 = await kantorApi.teruskanEstafet(paket, 'Admin Kantor');
    expect(r2.duplikat, [t.id]);
  });

  test('Audit Keamanan Server: anti X-Forwarded-For spoofing, eviction, & kodeKlaim',
      () async {
    // 1. AuthRateLimiter membatasi memori (eviction) & blokir global per akun
    final lim = AuthRateLimiter(maksGagal: 5, maksGagalGlobal: 6, maksEntri: 3);
    for (var i = 0; i < 6; i++) {
      lim.catatGagal('10.0.0.$i', 'AG01');
    }
    expect(lim.sisaBlokir('10.0.0.99', 'AG01'), isNotNull);
    expect(lim.jumlahEntri, lessThanOrEqualTo(3));

    // 2. Tanpa trustProxy, spoofing X-Forwarded-For TIDAK mem-bypass HTTP 429
    final cSec = CloudService(buatStateProduksi(DateTime.now()));
    final srvSec = await io.serve(
      ruteCloud(cSec, kodeKlaim: 'RAHASIA-BOOT', trustProxy: false),
      'localhost',
      0,
    );
    addTearDown(() => srvSec.close(force: true));

    // /auth/klaim-kantor tanpa kodeKlaim valid ditolak 403
    final klaimGagal = await http.post(
      Uri.parse('http://localhost:${srvSec.port}/auth/klaim-kantor'),
      headers: {'content-type': 'application/json'},
      body: jsonEncode({'perangkatId': 'HP-KANTOR', 'pin': '123456'}),
    );
    expect(klaimGagal.statusCode, 403);

    // 4 gagal lagi dengan X-Forwarded-For berbeda-beda -> ke-6 tetap diblokir 429!
    for (var i = 0; i < 4; i++) {
      final r = await http.post(
        Uri.parse('http://localhost:${srvSec.port}/auth/klaim-kantor'),
        headers: {
          'content-type': 'application/json',
          'x-forwarded-for': '203.0.113.$i',
        },
        body: jsonEncode({'perangkatId': 'HP-KANTOR', 'pin': '123456'}),
      );
      expect(r.statusCode, 403);
    }
    final blocked = await http.post(
      Uri.parse('http://localhost:${srvSec.port}/auth/klaim-kantor'),
      headers: {
        'content-type': 'application/json',
        'x-forwarded-for': '203.0.113.99',
      },
      body: jsonEncode({
        'perangkatId': 'HP-KANTOR',
        'pin': '123456',
        'kodeKlaim': 'RAHASIA-BOOT',
      }),
    );
    expect(blocked.statusCode, 429);

    // 3. Security headers hadir pada /status dan /pairing
    final stH = await http.get(Uri.parse('http://localhost:${srvSec.port}/status'));
    expect(stH.headers['x-content-type-options'], 'nosniff');
    expect(stH.headers['x-frame-options'], 'DENY');
    final pairH =
        await http.get(Uri.parse('http://localhost:${srvSec.port}/pairing'));
    expect(pairH.headers['content-security-policy'], contains("default-src 'none'"));

    // 4. Hub POST /teruskan tanpa sesi WAJIB ditolak 401
    final hubUnauth = await http.post(
      Uri.parse('http://localhost:${hubSrv.port}/teruskan'),
      headers: {'x-api-key': 'rahasia'},
    );
    expect(hubUnauth.statusCode, 401);
  });

  test('Audit 6-Lens: rate limiter lindungi lockout dari flooding & auto-backup startup',
      () async {
    // 1. Flooding dummy ID tidak boleh menggusur lockout aktif dari AuthRateLimiter
    final lim = AuthRateLimiter(maksGagal: 2, maksGagalGlobal: 100, maksEntri: 4);
    lim.catatGagal('10.0.0.1', 'AG01');
    lim.catatGagal('10.0.0.1', 'AG01');
    expect(lim.sisaBlokir('10.0.0.1', 'AG01'), isNotNull);

    for (var i = 0; i < 20; i++) {
      lim.catatGagal('10.0.1.$i', 'DUMMY$i');
    }
    expect(lim.sisaBlokir('10.0.0.1', 'AG01'), isNotNull);

    // 2. AutoBackupManager.jalankanJikaBelumBackupHariIni() membuat backup 1x per hari
    final dir = Directory.systemTemp.createTempSync('plg_autobackup_startup_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final svc = CloudService(buatStateProduksi(DateTime.now()));
    final mgr = AutoBackupManager(svc, dir);
    final pertama = await mgr.jalankanJikaBelumBackupHariIni();
    expect(pertama, isNotNull);
    expect(pertama!.existsSync(), isTrue);

    final kedua = await mgr.jalankanJikaBelumBackupHariIni();
    expect(kedua, isNull);
    final jumlahFile = dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.json'))
        .length;
    expect(jumlahFile, 1);
  });

  test('RBAC 4 Peran Kantor: login otomatis dari ID & Separation of Duties (HTTP 403)',
      () async {
    final cRbac = CloudService(buatDataContoh(DateTime.now()));
    final srvRbac = await io.serve(ruteCloud(cRbac), 'localhost', 0);
    addTearDown(() => srvRbac.close(force: true));

    final keuApi = HttpCloudApi('http://localhost:${srvRbac.port}');
    final logApi = HttpCloudApi('http://localhost:${srvRbac.port}');
    final mutuApi = HttpCloudApi('http://localhost:${srvRbac.port}');
    final mgrApi = HttpCloudApi('http://localhost:${srvRbac.port}');
    addTearDown(() {
      keuApi.close();
      logApi.close();
      mutuApi.close();
      mgrApi.close();
    });

    // Login tanpa menyertakan peran (server otomatis kenali dari ID Pengguna)
    final sKeu = await keuApi.masuk(
        pemilikId: 'KEU01', perangkatId: 'HP-KEU01', pin: pinDemoDefault);
    expect(sKeu.peran, Peran.keuangan);
    keuApi.aturSesi(token: sKeu.token, idPerangkat: sKeu.perangkatId);

    final sLog = await logApi.masuk(
        pemilikId: 'LOG01', perangkatId: 'HP-LOG01', pin: pinDemoDefault);
    expect(sLog.peran, Peran.logistik);
    logApi.aturSesi(token: sLog.token, idPerangkat: sLog.perangkatId);

    final sMutu = await mutuApi.masuk(
        pemilikId: 'MUTU01', perangkatId: 'HP-MUTU01', pin: pinDemoDefault);
    expect(sMutu.peran, Peran.mutu);
    mutuApi.aturSesi(token: sMutu.token, idPerangkat: sMutu.perangkatId);

    final sMgr = await mgrApi.masuk(
        pemilikId: 'MGR01', perangkatId: 'HP-MGR01', pin: pinDemoDefault);
    expect(sMgr.peran, Peran.manajer);
    mgrApi.aturSesi(token: sMgr.token, idPerangkat: sMgr.perangkatId);

    // KEU01 boleh akses batch & ekspor CSV pembayaran, tapi DITOLAK 403 saat ubah tarif/master
    expect(await keuApi.daftarBatch(), isNotEmpty);
    expect(await keuApi.eksporCsv(JenisLaporan.pembayaran), contains('dibayar'));
    await expectLater(
      keuApi.tetapkanTarif(
          biayaTetap: 3000, perKg: const {1: 2000, 2: 3500, 3: 5500}, oleh: 'KEU01'),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 403)),
    );
    await expectLater(
      keuApi.eksporCsv(JenisLaporan.audit),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 403)),
    );

    // LOG01 boleh akses kiriman, tapi DITOLAK 403 saat akses batch bayar
    expect(await logApi.daftarKiriman(), isNotEmpty);
    await expectLater(
      logApi.daftarBatch(),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 403)),
    );

    // MUTU01 boleh akses audit, tapi DITOLAK 403 saat ubah tarif
    expect(await mutuApi.audit(), isNotEmpty);
    await expectLater(
      mutuApi.tetapkanTarif(
          biayaTetap: 3000, perKg: const {1: 2000, 2: 3500, 3: 5500}, oleh: 'MUTU01'),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 403)),
    );

    // MGR01 boleh menetapkan tarif baru
    final vBaru = await mgrApi.tetapkanTarif(
        biayaTetap: 2500, perKg: const {1: 1500, 2: 3000, 3: 5000}, oleh: 'MGR01');
    expect(vBaru.biayaTetap, 2500);

    // LOG01 boleh catat stok masuk, tapi KEU01 ditolak 403 saat catat mutasi stok
    final sBeras = await logApi.catatMutasiStok(
      barangId: 'beras',
      jenis: JenisMutasiStok.masuk,
      qty: 5,
      keterangan: 'Restok gudang',
      oleh: 'LOG01',
    );
    expect(sBeras.saldo, greaterThan(0));
    await expectLater(
      keuApi.catatMutasiStok(
        barangId: 'beras',
        jenis: JenisMutasiStok.masuk,
        qty: 5,
        keterangan: 'Tidak sah',
        oleh: 'KEU01',
      ),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 403)),
    );

    // KEU01 dapat melihat daftar serah tunai, LOG01 ditolak 403
    expect(await keuApi.daftarSerahTunai(), isA<List<PenyerahanTunai>>());
    await expectLater(
      logApi.daftarSerahTunai(),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 403)),
    );

    // KEU01 dapat melihat kandidat batch, sedangkan LOG01 ditolak 403
    expect(await keuApi.kandidatBatch(), isA<List<Transaksi>>());
    await expectLater(
      logApi.kandidatBatch(),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 403)),
    );
  });
}
