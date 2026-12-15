import 'dart:convert';

import 'package:papua_core/papua_core.dart';
import 'package:test/test.dart';

void main() {
  final now = DateTime(2027, 9, 20, 10);
  late CloudService cloud;
  final barang = {for (final b in barangContoh) b.id: b};
  final kampung = {for (final k in kampungContoh) k.id: k};

  setUp(() {
    cloud = CloudService(buatDataContoh(now, denganRiwayat: false),
        clock: () => now);
  });

  Transaksi setor(String id,
      {int? tarif, int? hargaKopi, String warga = 'W-AG01-0001'}) {
    final items = [ItemTransaksi('kopi', 3.5, hargaKopi ?? 55000)];
    final w = cloud.state.warga[warga];
    final k = kampung[w?.kampungId ?? 'K01']!;
    return Transaksi(
      id: id,
      jenis: JenisTransaksi.setor,
      agenId: 'AG01',
      kampungId: k.id,
      wargaId: warga,
      items: items,
      tarifVersi: 1,
      tarif: tarif ?? cloud.state.tarifAktif.hitung(items, barang, k).total,
      dibuat: now.subtract(const Duration(hours: 3)),
    );
  }

  SyncRequest req(List<CatatanSinkron> c,
          {Peran peran = Peran.agen, String pemilik = 'AG01'}) =>
      SyncRequest(
          perangkatId: 'HP-$pemilik',
          peran: peran,
          pemilikId: pemilik,
          catatan: c,
          waktuPerangkat: now);

  CatatanSinkron cat(Transaksi t) => CatatanSinkron(t.id, 'transaksi', t.toJson());

  test('formula tarif: biaya tetap + kg dibulatkan ke atas x tarif zona', () {
    final r = cloud.state.tarifAktif
        .hitung([ItemTransaksi('kopi', 3.5, 55000)], barang, kampung['K02']!);
    expect(r.beratDitagih, 4);
    expect(r.total, 2000 + 4 * 5000);
    expect(r.penjelasan, contains('zona 3'));
  });

  test('kiriman ulang dengan ID sama tidak menjadi data ganda', () async {
    final t = setor('AG01-00001-202709200700');
    final r1 = await cloud.sinkron(req([cat(t)]));
    final r2 = await cloud.sinkron(req([cat(t)]));
    expect(r1.diterima, [t.id]);
    expect(r2.duplikat, [t.id]);
    expect(cloud.state.transaksi.length, 1);
  });

  test('tarif atau harga yang dimanipulasi di perangkat ditolak cloud', () async {
    final rTarif = await cloud.sinkron(req([cat(setor('X1', tarif: 100))]));
    expect(rTarif.ditolak.keys, ['X1']);
    final rHarga =
        await cloud.sinkron(req([cat(setor('X1B', hargaKopi: 999999))]));
    expect(rHarga.ditolak.keys, ['X1B']);
    expect(cloud.state.transaksi, isEmpty);
  });

  test('field server (dibayar/batchId/status) dari klien diabaikan cloud',
      () async {
    final palsu = setor('X-SAN').copyWith(
      status: StatusTransaksi.dibatalkan,
      batchId: 'B-PALSU',
      dibayar: now,
    );
    final r = await cloud.sinkron(req([cat(palsu)]));
    expect(r.diterima, ['X-SAN']);
    final tersimpan = cloud.state.transaksi['X-SAN']!;
    expect(tersimpan.status, StatusTransaksi.valid);
    expect(tersimpan.batchId, isNull);
    expect(tersimpan.dibayar, isNull);
  });

  test('ID amplop tidak cocok ID payload ditolak (anti timpa warga)', () async {
    final w = Warga(
        id: 'W-AG01-0001',
        nama: 'Nama Palsu',
        kampungId: 'K01',
        agenId: 'AG01',
        dibuat: now);
    final r = await cloud
        .sinkron(req([CatatanSinkron('AMPLOP-BEDA', 'warga', w.toJson())]));
    expect(r.ditolak.keys, ['AMPLOP-BEDA']);
    expect(cloud.state.warga['W-AG01-0001']!.nama, isNot('Nama Palsu'));
  });

  test('konfirmasi toko sebelum agen sinkron masuk tunda (bukan ditolak permanen)',
      () async {
    final kf = Konfirmasi(
        id: 'KF-TK01-KR99',
        kirimanId: 'KR99',
        tokoId: 'TK01',
        sesuaiStandar: true,
        dipindai: now);
    final r1 = await cloud.sinkron(
        req([CatatanSinkron(kf.id, 'konfirmasi', kf.toJson())],
            peran: Peran.toko, pemilik: 'TK01'));
    expect(r1.tunda.keys, ['KF-TK01-KR99']);
    expect(r1.ditolak, isEmpty);
  });

  test('HubService tidak kehilangan data saat sinkron & teruskan tumpang tindih',
      () async {
    final hub = HubService('HUB-KURIMA', cloud, clock: () => now);
    final t1 = setor('X-HUB-1');
    final t2 = setor('X-HUB-2');
    await hub.sinkron(req([cat(t1)]));
    final jsonDisk = hub.toJson();
    final hubPulih = HubService.fromJson(jsonDisk, cloud, clock: () => now);
    expect(hubPulih.jumlahAntrean, 1);
    await hubPulih.sinkron(req([cat(t2)]));
    expect(await hubPulih.teruskan(), 2);
    expect(cloud.state.transaksi.keys, containsAll(['X-HUB-1', 'X-HUB-2']));
  });

  test('dashboard aman saat biayaPerTransaksiAwal = 0 dan audit batas negatif',
      () async {
    final s = buatStateProduksi(now);
    final c = CloudService(s, clock: () => now);
    expect(c.state.warga, isEmpty);
    expect(c.state.transaksi, isEmpty);
    final d = await c.dashboard();
    expect(d.toJson(), isA<Map<String, Object?>>());
    expect((await c.audit(batas: -5)), isNotEmpty);
    await expectLater(
      c.simpanInput(
          const InputMutu(
              gudangKeluar: {},
              transaksiDiLuarSistem: 0,
              biayaOperasional: 1000,
              biayaPerTransaksiAwal: 0),
          'Mutu'),
      throwsA(isA<ApiException>()),
    );
  });

  test('batch bayar harian: buat, setujui, bayar; satu batch per hari',
      () async {
    await cloud.sinkron(req([cat(setor('X5'))]));
    final b = await cloud.buatBatch('Keuangan');
    expect(b.transaksiIds, ['X5']);
    expect(() => cloud.bayarBatch(b.id, 'Keuangan'),
        throwsA(isA<ApiException>()));
    await cloud.setujuiBatch(b.id, 'Kepala Keuangan');
    await cloud.bayarBatch(b.id, 'Keuangan');
    expect(cloud.state.transaksi['X5']!.dibayar, now);
    expect(() => cloud.buatBatch('Keuangan'), throwsA(isA<ApiException>()));
  });

  test('data contoh menghasilkan indikator MOV yang masuk akal', () async {
    final c = CloudService(buatDataContoh(now), clock: () => now);
    final d = await c.dashboard();
    final m = {for (final i in d.mov) i.kode: i.nilai!};
    expect(m['M1'], inInclusiveRange(2, 9));
    expect(m['M2'], inInclusiveRange(4, 8));
    expect(m['M3'], inInclusiveRange(3, 20));
    expect(m['M4'], inInclusiveRange(60, 72));
    expect(m['M5'], inInclusiveRange(100, 115));
    expect(d.menungguBayar, greaterThan(0));
    final harga = await c.laporanHarga();
    expect(harga.every((h) => h.jumlahWarga >= 3), isTrue);
  });

  test('autentikasi PIN PBKDF2, klaim Kantor perdana, dan validasi sesi perangkat',
      () async {
    final c = CloudService(buatStateProduksi(now), clock: () => now);
    expect((await c.statusAuth()).kantorTerdaftar, isFalse);

    // Klaim Kantor pertama kali
    final sesiKantor =
        await c.klaimKantor(perangkatId: 'HP-KANTOR-1', pin: '246810');
    expect(sesiKantor.peran, Peran.manajer);
    expect((await c.statusAuth()).kantorTerdaftar, isTrue);

    // Klaim kedua ditolak (409)
    await expectLater(
      c.klaimKantor(perangkatId: 'HP-LAIN', pin: '999999'),
      throwsA(isA<ApiException>()),
    );

    // Kantor mengatur PIN untuk agen AG01
    await c.aturPinPerangkat(
      peran: Peran.agen,
      pemilikId: 'AG01',
      pinBaru: '135790',
      oleh: 'Admin Kantor',
    );

    // PIN salah ditolak
    await expectLater(
      c.masuk(
        peran: Peran.agen,
        pemilikId: 'AG01',
        perangkatId: 'HP-AG01',
        pin: '000000',
      ),
      throwsA(isA<ApiException>()),
    );

    // PIN benar menghasilkan sesi yang terikat ke perangkatId
    final sesiAgen = await c.masuk(
      peran: Peran.agen,
      pemilikId: 'AG01',
      perangkatId: 'HP-AG01',
      pin: '135790',
    );
    expect(c.validasiSesi(sesiAgen.token, 'HP-AG01'), isNotNull);
    expect(c.validasiSesi(sesiAgen.token, 'HP-PALSU'), isNull);

    // Ganti PIN mencabut sesi lama agen
    await c.aturPinPerangkat(
      peran: Peran.agen,
      pemilikId: 'AG01',
      pinBaru: '654321',
      oleh: 'Admin Kantor',
    );
    expect(c.validasiSesi(sesiAgen.token, 'HP-AG01'), isNull);
  });

  test('CRUD master data kampung, barang, agen, dan toko tervalidasi', () async {
    final k = await cloud.simpanKampung(
      const Kampung('K07', 'Wamena Kota', 'Wamena', 1),
      'Admin Kantor',
    );
    expect(cloud.state.kampung.any((x) => x.id == k.id), isTrue);

    final b = await cloud.simpanBarang(
      const Barang('madu', 'Madu Hutan', 'botol', 0.5, 120000, JenisBarang.setor),
      'Admin Kantor',
    );
    expect(cloud.state.barang.any((x) => x.id == b.id && x.harga == 120000),
        isTrue);

    final a = await cloud.simpanAgen(
      const Agen('AG04', 'Daud Wetipo', ['K07']),
      'Admin Kantor',
    );
    expect(cloud.state.agen.any((x) => x.id == a.id), isTrue);

    final t = await cloud.simpanToko(
      const Toko('TK04', 'Kios Baliem', 'K07'),
      'Admin Kantor',
    );
    expect(cloud.state.toko.any((x) => x.id == t.id), isTrue);

    // Agen dengan kampung tak dikenal ditolak
    await expectLater(
      cloud.simpanAgen(const Agen('AG99', 'Salah', ['K99']), 'Admin Kantor'),
      throwsA(isA<ApiException>()),
    );
  });

  test('soft-delete master: nonaktifkan agen cabut sesi & blokir transaksi baru',
      () async {
    final sesiAgen = await cloud.masuk(
      peran: Peran.agen,
      pemilikId: 'AG01',
      perangkatId: 'HP-AG01',
      pin: pinDemoDefault,
    );
    expect(cloud.validasiSesi(sesiAgen.token, 'HP-AG01'), isNotNull);

    // Nonaktifkan agen AG01
    final agenLama = cloud.state.agen.firstWhere((a) => a.id == 'AG01');
    await cloud.simpanAgen(agenLama.copyWith(aktif: false), 'Admin Kantor');

    // Sesi aktif langsung dicabut dan login ulang ditolak
    expect(cloud.validasiSesi(sesiAgen.token, 'HP-AG01'), isNull);
    await expectLater(
      cloud.masuk(
        peran: Peran.agen,
        pemilikId: 'AG01',
        perangkatId: 'HP-AG01',
        pin: pinDemoDefault,
      ),
      throwsA(isA<ApiException>()),
    );

    // Aktifkan kembali agen, nonaktifkan barang kopi -> transaksi baru ditolak
    await cloud.simpanAgen(agenLama.copyWith(aktif: true), 'Admin Kantor');
    final kopi = cloud.state.barang.firstWhere((b) => b.id == 'kopi');
    await cloud.simpanBarang(kopi.copyWith(aktif: false), 'Admin Kantor');
    final res = await cloud.sinkron(req([cat(setor('X-NONAKTIF'))]));
    expect(res.ditolak.keys, ['X-NONAKTIF']);
    expect((await cloud.master()).barangAktif.any((b) => b.id == 'kopi'),
        isFalse);
    expect((await cloud.master()).barangById['kopi']?.nama, 'Kopi biji');
  });

  test('ekspor CSV aman dari formula injection dan mencakup semua jenis laporan',
      () async {
    expect(sanitasiSelCsv('=CMD()'), "'=CMD()");
    expect(sanitasiSelCsv('+1+1'), "'+1+1");
    expect(sanitasiSelCsv('@SUM(A1)'), "'@SUM(A1)");
    expect(sanitasiSelCsv('-FORMULA'), "'-FORMULA");
    expect(sanitasiSelCsv('-15000'), '-15000');
    expect(sanitasiSelCsv('Kopi, "Baliem"'), '"Kopi, ""Baliem"""');

    await cloud.sinkron(req([cat(setor('X-CSV-1'))]));
    await cloud.buatBatch('Keuangan');

    final csvTx = await cloud.eksporCsv(JenisLaporan.transaksi);
    final csvBayar = await cloud.eksporCsv(JenisLaporan.pembayaran);
    final csvMov = await cloud.eksporCsv(JenisLaporan.mov);
    final csvAudit = await cloud.eksporCsv(JenisLaporan.audit);

    expect(csvTx, contains('ID Transaksi'));
    expect(csvTx, contains('X-CSV-1'));
    expect(csvBayar, contains('ID Batch'));
    expect(csvMov, contains('M1'));
    expect(csvAudit, contains('BATCH DIBUAT'));
  });

  test('backup & restore ber-checksum SHA-256 menolak data rusak & tanpa token sesi',
      () async {
    final sesiKantor = await cloud.masuk(
      peran: Peran.manajer,
      pemilikId: 'KANTOR',
      perangkatId: 'HP-KANTOR',
      pin: pinDemoDefault,
    );
    await cloud.sinkron(req([cat(setor('X-BAK-1'))]));

    final snap = await cloud.buatBackup('Admin Kantor');
    expect(snap.checksumValid, isTrue);
    expect(snap.ringkasan.transaksi, 1);
    // Token sesi aktif tidak boleh ikut tertulis di berkas backup
    expect(snap.data['sesi'], isEmpty);

    // Tambah transaksi baru setelah backup, lalu pulihkan ke kondisi backup
    await cloud.sinkron(req([cat(setor('X-BAK-2'))]));
    expect(cloud.state.transaksi.length, 2);

    final ringkasan = await cloud.pulihkanBackup(
      snap,
      'Admin Kantor',
      pertahankanTokenSesi: sesiKantor.token,
    );
    expect(ringkasan.transaksi, 1);
    expect(cloud.state.transaksi.containsKey('X-BAK-1'), isTrue);
    expect(cloud.state.transaksi.containsKey('X-BAK-2'), isFalse);
    // Sesi Admin Kantor tetap hidup pasca restore
    expect(cloud.validasiSesi(sesiKantor.token, 'HP-KANTOR'), isNotNull);

    // Backup yang dimodifikasi tanpa checksum cocok harus ditolak
    final palsu = BackupSnapshot(
      versiSkema: snap.versiSkema,
      dibuatPada: snap.dibuatPada,
      dibuatOleh: snap.dibuatOleh,
      checksumSha256: '0' * 64,
      ringkasan: snap.ringkasan,
      data: snap.data,
    );
    await expectLater(
      cloud.pulihkanBackup(palsu, 'Admin Kantor'),
      throwsA(isA<ApiException>()),
    );
  });

  test('StrukThermal 58mm menghasilkan teks rapi dan payload biner ESC/POS + QR',
      () async {
    final t = setor('AG01-00077-ESC');
    final m = await cloud.master();
    final teks =
        StrukThermal.formatTeks58mm(t, m, namaPenerima: 'Mama Yuliana');
    expect(teks, contains('KOPERASI PAPUALOGISTIK'));
    expect(teks, contains('AG01-00077-ESC'));
    expect(teks, contains('Mama Yuliana'));
    expect(teks, contains('3,5 kg'));
    expect(teks, contains(t.kodeQr));

    final bytes =
        StrukThermal.buatBytesEscPos(t, m, namaPenerima: 'Mama Yuliana');
    // Diawali ESC @ (0x1B 0x40) dan diakhiri GS V B 0 (cut)
    expect(bytes.sublist(0, 2), [0x1B, 0x40]);
    expect(bytes.sublist(bytes.length - 4), [0x1D, 0x56, 0x42, 0x00]);
    expect(bytes.length, greaterThan(120));
  });

  test('Fase 4: TTL sesi (30 hari lapangan, 7 hari kantor), migrasi, & perpanjangan',
      () async {
    var waktu = DateTime(2026, 6, 1, 8, 0);
    final st = buatDataContoh(waktu, denganRiwayat: false);
    final c = CloudService(st, clock: () => waktu);

    final sAgen = await c.masuk(
      peran: Peran.agen,
      pemilikId: 'AG01',
      perangkatId: 'HP-AG01',
      pin: pinDemoDefault,
    );
    final sKantor = await c.masuk(
      peran: Peran.manajer,
      pemilikId: 'KANTOR',
      perangkatId: 'HP-KANTOR',
      pin: pinDemoDefault,
    );
    expect(sAgen.kedaluwarsa.difference(sAgen.dibuat), ttlSesiLapangan);
    expect(sKantor.kedaluwarsa.difference(sKantor.dibuat), ttlSesiKantor);

    // Migrasi otomatis JSON Fase 1-3 tanpa field `kedaluwarsa`.
    final jsonLama = Map<String, Object?>.of(sAgen.toJson())
      ..remove('kedaluwarsa');
    final migrasi = SesiPerangkat.fromJson(jsonLama);
    expect(migrasi.kedaluwarsa, sAgen.dibuat.add(ttlSesiLapangan));

    // Hari ke-8: sesi Kantor kedaluwarsa, sesi Agen masih aktif.
    waktu = waktu.add(const Duration(days: 8));
    expect(c.validasiSesi(sKantor.token, 'HP-KANTOR'), isNull);
    expect(c.validasiSesi(sAgen.token, 'HP-AG01'), isNotNull);

    // Perpanjang sesi Agen di hari ke-20 -> berlaku hingga hari ke-50.
    waktu = waktu.add(const Duration(days: 12));
    final baru = await c.perpanjangSesi(sAgen.token);
    expect(baru, isNotNull);
    expect(baru!.kedaluwarsa, waktu.add(ttlSesiLapangan));

    // Hari ke-35 (lewat 30 hari awal, masih < 50 hari) -> tetap valid karena diperpanjang.
    waktu = waktu.add(const Duration(days: 15));
    expect(c.validasiSesi(sAgen.token, 'HP-AG01'), isNotNull);

    // Hari ke-51 -> kedaluwarsa & otomatis dibersihkan.
    waktu = waktu.add(const Duration(days: 16));
    expect(c.validasiSesi(sAgen.token, 'HP-AG01'), isNull);
    expect(c.state.sesi.containsKey(sAgen.token), isFalse);
  });

  test('Fase 4: AsyncMutex mengeksekusi penulisan serentak secara serial (FIFO)',
      () async {
    final mutex = AsyncMutex();
    final urutan = <int>[];
    var aktif = 0;
    var maksAktif = 0;

    await Future.wait([
      for (var i = 0; i < 6; i++)
        mutex.jalankan(() async {
          aktif++;
          if (aktif > maksAktif) maksAktif = aktif;
          await Future<void>.delayed(Duration(milliseconds: (6 - i) * 5));
          urutan.add(i);
          aktif--;
        }),
    ]);

    expect(maksAktif, 1);
    expect(urutan, [0, 1, 2, 3, 4, 5]);
    expect(mutex.terkunci, isFalse);
  });

  test('Fase 4: kompatibilitas versi SemVer protokol', () {
    expect(versiKompatibel('0.4.0', '0.2.0'), isTrue);
    expect(versiKompatibel('0.2.0+2', '0.2.0'), isTrue);
    expect(versiKompatibel('0.1.9', '0.2.0'), isFalse);
    expect(versiKompatibel('1.0.0-beta.1', '0.4.0'), isTrue);
  });

  test('Fase 5: sanitasi GPS offline & foto bukti JPEG ke media terpisah',
      () async {
    // GPS valid & tidak valid
    expect(const KoordinatGps(lat: -4.095, lng: 138.947, akurasi: 12).sanitasi(),
        isNotNull);
    expect(const KoordinatGps(lat: 99.0, lng: 138.0).sanitasi(), isNull);
    expect(const KoordinatGps(lat: double.nan, lng: 138.0).sanitasi(), isNull);

    // JPEG header minimal (FF D8 FF E0) valid; data teks biasa ditolak
    final jpegValid = base64Encode([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10]);
    expect(sanitasiFotoBase64(jpegValid), jpegValid);
    expect(sanitasiFotoBase64(base64Encode(utf8.encode('bukan gambar'))), isNull);
    expect(sanitasiFotoBase64(''), isNull);

    // CloudService mengekstrak foto ke callback media & mengosongkan fotoBase64 di state
    final mediaTersimpan = <String, String>{};
    final st = buatDataContoh(now, denganRiwayat: false);
    final c = CloudService(
      st,
      clock: () => now,
      onSimpanMedia: (id, b64) {
        mediaTersimpan[id] = b64;
        return '$id.jpg';
      },
    );
    final tDenganBukti = setor('AG01-00099-MEDIA').copyWith(
      gps: const KoordinatGps(lat: -4.095, lng: 138.947, akurasi: 8.5),
      fotoBase64: jpegValid,
    );
    final res = await c.sinkron(req([cat(tDenganBukti)]));
    expect(res.diterima, ['AG01-00099-MEDIA']);
    final tersimpan = c.state.transaksi['AG01-00099-MEDIA']!;
    expect(tersimpan.fotoId, 'AG01-00099-MEDIA.jpg');
    expect(tersimpan.fotoBase64, isNull);
    expect(tersimpan.gps?.lat, closeTo(-4.095, 0.0001));
    expect(mediaTersimpan.containsKey('AG01-00099-MEDIA'), isTrue);
  });

  test('Fase 5: Paket Estafet (.plg) validasi HMAC-SHA256, anti-duplikat, & strip PII',
      () async {
    final sAg01 = await cloud.masuk(
      peran: Peran.agen,
      pemilikId: 'AG01',
      perangkatId: 'HP-AG01',
      pin: pinDemoDefault,
    );
    expect(sAg01.kunciEstafet, isNotNull);

    final t = setor('AG01-00100-ESTAFET');

    // Paket palsu (tanpa HMAC valid, meski SHA-256 cocok) WAJIB ditolak 403!
    final paketPalsu = PaketEstafet.buat(
      idPaket: 'PLG-AG01-PALSU',
      perangkatId: 'HP-AG01',
      peran: Peran.agen,
      pemilikId: 'AG01',
      dibuatPada: now,
      catatan: [cat(t)],
    );
    expect(paketPalsu.integritasValid, isTrue);
    await expectLater(
      cloud.teruskanEstafet(paketPalsu, 'Toko Jahat'),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 403)),
    );

    // Paket resmi bertanda tangan HMAC-SHA256 dari perangkat AG01
    final paket = PaketEstafet.buat(
      idPaket: 'PLG-AG01-001',
      perangkatId: 'HP-AG01',
      peran: Peran.agen,
      pemilikId: 'AG01',
      dibuatPada: now,
      catatan: [cat(t)],
      kunciHmac: sAg01.kunciEstafet,
    );
    expect(paket.integritasValid, isTrue);
    expect(paket.verifikasiHmac(sAg01.kunciEstafet!), isTrue);

    final encoded = paket.encode();
    final decoded = PaketEstafet.decode(encoded);
    expect(decoded.idPaket, 'PLG-AG01-001');
    expect(decoded.catatan, hasLength(1));

    // Manipulasi isi berkas .plg harus gagal checksum
    final rusak = encoded.replaceFirst('AG01-00100-ESTAFET', 'AG01-99999-PALSU');
    expect(() => PaketEstafet.decode(rusak), throwsA(isA<ApiException>()));

    // Teruskan lewat CloudService -> diterima pertama kali, duplikat kedua kali,
    // dan TIDAK membocorkan data warga/transaksi AG01 ke kurir!
    final r1 = await cloud.teruskanEstafet(decoded, 'Admin Kantor');
    expect(r1.diterima, ['AG01-00100-ESTAFET']);
    expect(r1.warga, isEmpty);
    expect(r1.transaksi, isEmpty);
    final r2 = await cloud.teruskanEstafet(decoded, 'Admin Kantor');
    expect(r2.duplikat, ['AG01-00100-ESTAFET']);
    expect(r2.diterima, isEmpty);
  });

  test('Audit Keamanan: tolak tariff downgrade > 7 hari & backdating > 30 hari',
      () async {
    var waktu = DateTime(2026, 7, 1, 9, 0);
    final st = buatDataContoh(waktu, denganRiwayat: false);
    final c = CloudService(st, clock: () => waktu);
    final wId = st.warga.values.firstWhere((w) => w.agenId == 'AG01').id;
    final m1 = await c.master();
    final items = [ItemTransaksi('kopi', 2, 55000)];

    // 1. Backdating > 30 hari ditolak
    final txLama = Transaksi(
      id: 'AG01-BACKDATE',
      jenis: JenisTransaksi.setor,
      agenId: 'AG01',
      kampungId: 'K01',
      wargaId: wId,
      items: items,
      tarifVersi: m1.tarif.versi,
      tarif: m1.tarif.hitung(items, m1.barangById, m1.kampungById['K01']!).total,
      dibuat: waktu.subtract(const Duration(days: 35)),
    );
    final rBack = await c.sinkron(SyncRequest(
      perangkatId: 'HP-AG01',
      peran: Peran.agen,
      pemilikId: 'AG01',
      catatan: [CatatanSinkron(txLama.id, 'transaksi', txLama.toJson())],
      waktuPerangkat: waktu,
    ));
    expect(rBack.ditolak.containsKey('AG01-BACKDATE'), isTrue);

    // 2. Kantor naikkan tarif ke versi 2; 10 hari kemudian transaksi pakai versi 1 ditolak
    await c.tetapkanTarif(
      biayaTetap: 3000,
      perKg: const {1: 2000, 2: 4000, 3: 6000},
      oleh: 'Kantor',
    );
    waktu = waktu.add(const Duration(days: 10));
    final txDowngrade = Transaksi(
      id: 'AG01-DOWNGRADE',
      jenis: JenisTransaksi.setor,
      agenId: 'AG01',
      kampungId: 'K01',
      wargaId: wId,
      items: items,
      tarifVersi: 1,
      tarif: m1.tarif.hitung(items, m1.barangById, m1.kampungById['K01']!).total,
      dibuat: waktu,
    );
    final rDown = await c.sinkron(SyncRequest(
      perangkatId: 'HP-AG01',
      peran: Peran.agen,
      pemilikId: 'AG01',
      catatan: [
        CatatanSinkron(txDowngrade.id, 'transaksi', txDowngrade.toJson())
      ],
      waktuPerangkat: waktu,
    ));
    expect(rDown.ditolak.containsKey('AG01-DOWNGRADE'), isTrue);
  });

  test('Audit Putaran 2: sanitasi CSV spasi awal & cegah batal pasca konfirmasi toko',
      () async {
    // 1. Leading whitespace formula di CSV tetap dinetralkan
    expect(sanitasiSelCsv('  =SUM(A1:A2)'), startsWith("'"));
    expect(sanitasiSelCsv(' +1+1'), startsWith("'"));
    expect(sanitasiSelCsv('-12500'), '-12500');

    // 2. Agen tidak boleh membatalkan kiriman yang sudah dikonfirmasi Toko
    final m = await cloud.master();
    final items = [ItemTransaksi('beras', 1, 150000)];
    final kirim = Transaksi(
      id: 'AG01-KIRIM-LOCK',
      jenis: JenisTransaksi.kirim,
      agenId: 'AG01',
      kampungId: 'K01',
      tokoId: 'TK01',
      items: items,
      tarifVersi: m.tarif.versi,
      tarif: m.tarif.hitung(items, m.barangById, m.kampungById['K01']!).total,
      dibuat: now,
    );
    final rKirim = await cloud.sinkron(req([cat(kirim)]));
    expect(rKirim.diterima, ['AG01-KIRIM-LOCK']);

    final konf = Konfirmasi(
      id: 'KF-TK01-AG01-KIRIM-LOCK',
      kirimanId: kirim.id,
      tokoId: 'TK01',
      sesuaiStandar: true,
      dipindai: now,
    );
    final rKonf = await cloud.sinkron(SyncRequest(
      perangkatId: 'HP-TK01',
      peran: Peran.toko,
      pemilikId: 'TK01',
      catatan: [CatatanSinkron(konf.id, 'konfirmasi', konf.toJson())],
      waktuPerangkat: now,
    ));
    expect(rKonf.diterima, [konf.id]);

    final batal = Pembatalan(
      id: 'BTL-AG01-KIRIM-LOCK',
      transaksiId: kirim.id,
      alasan: 'Coba batalkan setelah diterima',
      olehAgen: 'AG01',
      dibuat: now,
    );
    final rBatal = await cloud.sinkron(req([
      CatatanSinkron(batal.id, 'pembatalan', batal.toJson()),
    ]));
    expect(rBatal.ditolak.containsKey(batal.id), isTrue);
  });

  test('Fase 7 Privasi: Schnorr NIZKP (Zero-Knowledge Proof) & Encrypt-then-MAC Lokal',
      () {
    // 1. ZKP Schnorr (RFC 3526 1536-bit): buktikan identitas tanpa membuka PII
    final rahasia = ZkpSchnorr.turunkanRahasiaIdentitas(
      wargaId: 'W-AG01-0001',
      nama: 'Matius Wanimbo',
      hp: '081248011201',
      saltRahasia: 'salt-perangkat-rahasia',
    );
    final komitmen = ZkpSchnorr.buatKomitmenPublik(rahasia);
    final bukti = ZkpSchnorr.buatBukti(
      rahasiaX: rahasia,
      konteks: 'AUDIT-TX-2026-001',
    );
    expect(bukti.komitmenY, komitmen);
    // Pastikan bukti publik tidak mengandung teks nama/HP warga
    final jsonBukti = jsonEncode(bukti.toJson());
    expect(jsonBukti, isNot(contains('Matius')));
    expect(jsonBukti, isNot(contains('081248011201')));
    // Verifikasi valid untuk konteks asli, gagal jika konteks/respon diubah
    expect(
      ZkpSchnorr.verifikasi(bukti, konteksDiharapkan: 'AUDIT-TX-2026-001'),
      isTrue,
    );
    expect(
      ZkpSchnorr.verifikasi(bukti, konteksDiharapkan: 'KONTEKS-LAIN'),
      isFalse,
    );
    final palsu = BuktiZkp(
      komitmenY: bukti.komitmenY,
      komitmenR: bukti.komitmenR,
      responS: '1234567890abcdef',
      konteks: bukti.konteks,
    );
    expect(ZkpSchnorr.verifikasi(palsu), isFalse);

    // 2. Enkripsi Lokal (Encrypt-then-MAC): IND-CPA (nonce acak) & deteksi tamper
    final kunci1 = EnkripsiLokal.buatKunciPerangkatBaru();
    final kunci2 = EnkripsiLokal.buatKunciPerangkatBaru();
    final enk1 = EnkripsiLokal.dariKunci(kunci1);
    final enk2 = EnkripsiLokal.dariKunci(kunci2);

    const pii = '{"nama":"Matius Wanimbo","hp":"081248011201","token":"secret"}';
    final ctA = enk1.enkripsiTeks(pii);
    final ctB = enk1.enkripsiTeks(pii);
    expect(ctA, isNot(ctB)); // Nonce 128-bit acak tiap enkripsi
    expect(ctA, isNot(contains('Matius')));
    expect(enk1.dekripsiTeks(ctA), pii);
    // Kunci salah atau ciphertext dimodifikasi WAJIB gagal dekripsi
    expect(() => enk2.dekripsiTeks(ctA), throwsFormatException);
    final rusak = ctA.substring(0, ctA.length - 4) +
        (ctA.endsWith('AAAA') ? 'BBBB' : 'AAAA');
    expect(() => enk1.dekripsiTeks(rusak), throwsFormatException);
  });

  test('Tolak Batch Pembayaran melepas transaksi & mengizinkan batch pengganti',
      () async {
    final now = DateTime(2026, 12, 15, 10);
    final svc = CloudService(buatDataContoh(now), clock: () => now);
    final b1 = await svc.buatBatch('Staf keuangan');
    expect(b1.status, StatusBatch.menunggu);
    expect(b1.transaksiIds, isNotEmpty);

    final ditolak =
        await svc.tolakBatch(b1.id, 'Foto bukti buram', 'Kepala keuangan');
    expect(ditolak.status, StatusBatch.ditolak);
    expect(ditolak.alasanTolak, 'Foto bukti buram');
    for (final tid in b1.transaksiIds) {
      expect(svc.state.transaksi[tid]?.batchId, isNull);
    }

    // Setelah ditolak, staf boleh membuat batch pengganti di hari yang sama
    final b2 = await svc.buatBatch('Staf keuangan');
    expect(b2.id, '${b1.id}-R2');
    expect(b2.status, StatusBatch.menunggu);
  });

  test('Manajemen Stok Gudang: mutasi otomatis transaksi, batal, & stok menipis',
      () async {
    final now = DateTime(2026, 12, 15, 11);
    final svc = CloudService(buatDataContoh(now), clock: () => now);
    final awalStok = await svc.daftarStok();
    final berasAwal =
        awalStok.firstWhere((e) => e.barang.id == 'beras').saldo;
    final minyak = awalStok.firstWhere((e) => e.barang.id == 'minyak');
    expect(minyak.menipis, isTrue);

    // 1. Mutasi stok masuk manual menambah saldo & tercatat di kartu stok
    final masuk = await svc.catatMutasiStok(
      barangId: 'beras',
      jenis: JenisMutasiStok.masuk,
      qty: 10,
      keterangan: 'Kulakan supplier',
      oleh: 'LOG01',
    );
    expect(masuk.saldo, berasAwal + 10);

    // 2. Sinkron kiriman mengurangi saldo beras, lalu pembatalan mengembalikannya
    final m = await svc.master();
    const itemsKirim = [ItemTransaksi('beras', 4, 150000)];
    final tKirim = Transaksi(
      id: 'AG01-99001-STOK',
      jenis: JenisTransaksi.kirim,
      agenId: 'AG01',
      kampungId: 'K01',
      tokoId: 'TK01',
      items: itemsKirim,
      tarifVersi: m.tarif.versi,
      tarif: m.tarif
          .hitung(itemsKirim, m.barangById, m.kampungById['K01']!)
          .total,
      dibuat: now,
    );
    await svc.sinkron(SyncRequest(
      perangkatId: 'HP-AG01',
      peran: Peran.agen,
      pemilikId: 'AG01',
      catatan: [CatatanSinkron(tKirim.id, 'transaksi', tKirim.toJson())],
      waktuPerangkat: now,
    ));
    var berasSekarang =
        (await svc.daftarStok()).firstWhere((e) => e.barang.id == 'beras').saldo;
    expect(berasSekarang, berasAwal + 6);

    await svc.sinkron(SyncRequest(
      perangkatId: 'HP-AG01',
      peran: Peran.agen,
      pemilikId: 'AG01',
      catatan: [
        CatatanSinkron(
          'BATAL-STOK-1',
          'pembatalan',
          Pembatalan(
            id: 'BATAL-STOK-1',
            transaksiId: tKirim.id,
            alasan: 'Salah toko',
            olehAgen: 'AG01',
            dibuat: now,
          ).toJson(),
        )
      ],
      waktuPerangkat: now,
    ));
    berasSekarang =
        (await svc.daftarStok()).firstWhere((e) => e.barang.id == 'beras').saldo;
    expect(berasSekarang, berasAwal + 10);

    final riwayat = await svc.riwayatStok(barangId: 'beras');
    expect(riwayat.length, greaterThanOrEqualTo(3));
  });

  test('Skema bayar Tunai via Agen & Rekening + Anti-Fraud kode klaim 6-digit warga',
      () async {
    final now = DateTime(2026, 12, 15, 14);
    final svc = CloudService(buatDataContoh(now), clock: () => now);
    final batch = await svc.buatBatch('KEU01');
    await svc.setujuiBatch(batch.id, 'KEU01');

    // 1. Bayar via Tunai Agen menghasilkan kode klaim 6-digit & tugas serah tunai
    final dibayar = await svc.bayarBatch(
      batch.id,
      'KEU01',
      metode: MetodeBayar.tunai,
      referensi: 'Kas keluar AG01',
    );
    expect(dibayar.metodeBayar, MetodeBayar.tunai);
    expect(dibayar.kodeKlaimWarga, isNotEmpty);

    final daftar = await svc.daftarSerahTunai(batchId: batch.id);
    expect(daftar, isNotEmpty);
    final target = daftar.firstWhere((e) => e.agenId == 'AG01');
    final kodeBenar = dibayar.kodeKlaimWarga[target.wargaId]!;
    expect(kodeBenar.length, 6);

    // 2. Agen sinkron menerima tugas serah tunai (tanpa kode plaintext)
    final resAgen = await svc.sinkron(SyncRequest(
      perangkatId: 'HP-AG01',
      peran: Peran.agen,
      pemilikId: 'AG01',
      catatan: const [],
      waktuPerangkat: now,
    ));
    expect(resAgen.serahTunai.any((e) => e.id == target.id), isTrue);

    // 3. Agen mencoba memalsukan serah tunai dengan kode salah -> DITOLAK
    final resSalah = await svc.sinkron(SyncRequest(
      perangkatId: 'HP-AG01',
      peran: Peran.agen,
      pemilikId: 'AG01',
      catatan: [
        CatatanSinkron(
          target.id,
          'serah_tunai',
          KonfirmasiSerahTunai(
            id: target.id,
            agenId: 'AG01',
            diserahkanPada: now,
            kodeKonfirmasi: '000000',
          ).toJson(),
        ),
      ],
      waktuPerangkat: now,
    ));
    expect(resSalah.ditolak.containsKey(target.id), isTrue);

    // 4. Agen memasukkan kode 6-digit dari warga -> DITERIMA & terverifikasi
    final resBenar = await svc.sinkron(SyncRequest(
      perangkatId: 'HP-AG01',
      peran: Peran.agen,
      pemilikId: 'AG01',
      catatan: [
        CatatanSinkron(
          target.id,
          'serah_tunai',
          KonfirmasiSerahTunai(
            id: target.id,
            agenId: 'AG01',
            diserahkanPada: now,
            kodeKonfirmasi: kodeBenar,
            gps: const KoordinatGps(lat: -4.09, lng: 138.94, akurasi: 8),
          ).toJson(),
        ),
      ],
      waktuPerangkat: now,
    ));
    expect(resBenar.diterima, [target.id]);
    final sesudah = (await svc.daftarSerahTunai(batchId: batch.id))
        .firstWhere((e) => e.id == target.id);
    expect(sesudah.status, StatusSerahTunai.diserahkan);
    expect(sesudah.terverifikasiKode, isTrue);

    // 5. Lapor sengketa mengubah status menjadi sengketa
    final sengketa = await svc.laporSengketaTunai(
        target.id, 'Warga lapor selisih Rp 5.000', 'KEU01');
    expect(sengketa.status, StatusSerahTunai.sengketa);
  });

  test(
      'Batch harian: setujui/tolak/ganti per transaksi & ringkasan penerima per warga',
      () async {
    var now = DateTime.utc(2026, 8, 12, 8);
    final svc = CloudService(buatDataContoh(now), clock: () => now);
    svc.state.transaksi.clear();
    svc.state.batch.clear();
    final wargaList = svc.state.warga.values.take(3).toList();
    final w1 = wargaList[0].id;
    final w2 = wargaList[1].id;
    final w3 = wargaList[2].id;
    final m = await svc.master();
    final kw1 = m.kampungById[wargaList[0].kampungId]!;
    final kw2 = m.kampungById[wargaList[1].kampungId]!;
    final kw3 = m.kampungById[wargaList[2].kampungId]!;
    final hargaKopi = m.barangById['kopi']!.harga;
    final items1 = [ItemTransaksi('kopi', 5, hargaKopi)];
    final items2 = [ItemTransaksi('kopi', 4, hargaKopi)];
    final items3 = [ItemTransaksi('kopi', 6, hargaKopi)];
    final tarif1 = m.tarif.hitung(items1, m.barangById, kw1).total;
    final tarif2 = m.tarif.hitung(items2, m.barangById, kw2).total;
    final tarif3 = m.tarif.hitung(items3, m.barangById, kw3).total;

    // Buat 2 transaksi masuk batch, lalu 1 transaksi tambahan sebagai kandidat pengganti
    final res1 = await svc.sinkron(SyncRequest(
      perangkatId: 'HP-AG01',
      peran: Peran.agen,
      pemilikId: 'AG01',
      catatan: [
        CatatanSinkron(
          'TX-B1',
          'transaksi',
          Transaksi(
            id: 'TX-B1',
            jenis: JenisTransaksi.setor,
            agenId: 'AG01',
            kampungId: kw1.id,
            wargaId: w1,
            items: items1,
            tarifVersi: m.tarif.versi,
            tarif: tarif1,
            dibuat: now,
          ).toJson(),
        ),
        CatatanSinkron(
          'TX-B2',
          'transaksi',
          Transaksi(
            id: 'TX-B2',
            jenis: JenisTransaksi.setor,
            agenId: 'AG01',
            kampungId: kw2.id,
            wargaId: w2,
            items: items2,
            tarifVersi: m.tarif.versi,
            tarif: tarif2,
            dibuat: now.add(const Duration(minutes: 1)),
          ).toJson(),
        ),
      ],
      waktuPerangkat: now,
    ));
    expect(res1.ditolak, isEmpty);
    expect(res1.diterima, ['TX-B1', 'TX-B2']);

    final batch = await svc.buatBatch('KEU01');
    expect(batch.transaksiIds, ['TX-B1', 'TX-B2']);

    // Sinkron transaksi baru TX-B3 setelah batch dibuat (menjadi kandidat pengganti)
    now = now.add(const Duration(minutes: 10));
    final res2 = await svc.sinkron(SyncRequest(
      perangkatId: 'HP-AG01',
      peran: Peran.agen,
      pemilikId: 'AG01',
      catatan: [
        CatatanSinkron(
          'TX-B3',
          'transaksi',
          Transaksi(
            id: 'TX-B3',
            jenis: JenisTransaksi.setor,
            agenId: 'AG01',
            kampungId: kw3.id,
            wargaId: w3,
            items: items3,
            tarifVersi: m.tarif.versi,
            tarif: tarif3,
            dibuat: now,
          ).toJson(),
        ),
      ],
      waktuPerangkat: now,
    ));
    expect(res2.ditolak, isEmpty);

    final kandidat = await svc.kandidatBatch();
    expect(kandidat.map((e) => e.id), contains('TX-B3'));

    // Setujui TX-B1 & Tolak TX-B2
    await svc.putuskanTransaksiBatch(
        batch.id, 'TX-B1', setujui: true, oleh: 'KEU01');
    final bTolakTx = await svc.putuskanTransaksiBatch(
      batch.id,
      'TX-B2',
      setujui: false,
      alasan: 'Foto timbangan buram',
      oleh: 'KEU01',
    );
    expect(bTolakTx.statusUntukTx('TX-B1'), StatusTxBatch.disetujui);
    expect(bTolakTx.statusUntukTx('TX-B2'), StatusTxBatch.ditolak);

    // Ringkasan penerima per warga otomatis mengecualikan TX-B2 yang ditolak
    final penerima1 = await svc.penerimaBatch(batch.id);
    expect(penerima1.length, 1);
    expect(penerima1.first.wargaId, w1);
    expect(penerima1.first.totalDiterima, 5 * hargaKopi - tarif1);

    // Setujui seluruh batch harus ditolak selama masih ada TX berstatus ditolak
    await expectLater(
      svc.setujuiBatch(batch.id, 'KEU01'),
      throwsA(isA<ApiException>()),
    );

    // Ganti TX-B2 -> TX-B3; total batch & batchId otomatis diperbarui
    final bDiganti = await svc.gantiTransaksiBatch(
      batch.id,
      'TX-B2',
      transaksiBaruId: 'TX-B3',
      oleh: 'KEU01',
    );
    expect(bDiganti.transaksiIds, ['TX-B1', 'TX-B3']);
    expect(bDiganti.total, (5 * hargaKopi - tarif1) + (6 * hargaKopi - tarif3));
    expect(svc.state.transaksi['TX-B2']!.batchId, isNull);
    expect(svc.state.transaksi['TX-B3']!.batchId, batch.id);

    // Sekarang penerimaBatch berisi w1 & w3 dengan nominal bersih masing-masing
    final penerima2 = await svc.penerimaBatch(batch.id);
    expect(penerima2.map((e) => e.wargaId).toSet(), {w1, w3});

    // Keluarkan TX-B3 -> hanya TX-B1 tersisa, lalu setujuiBatch berhasil
    final bKeluar =
        await svc.gantiTransaksiBatch(batch.id, 'TX-B3', oleh: 'KEU01');
    expect(bKeluar.transaksiIds, ['TX-B1']);
    final bDisetujui = await svc.setujuiBatch(batch.id, 'KEU01');
    expect(bDisetujui.status, StatusBatch.disetujui);
    expect(bDisetujui.statusUntukTx('TX-B1'), StatusTxBatch.disetujui);
  });
}
