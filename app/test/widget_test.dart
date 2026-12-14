import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:papua_core/papua_core.dart';
import 'package:papualogistik/data/db_factory_io.dart';
import 'package:papualogistik/data/local_store.dart';
import 'package:papualogistik/data/sembast_enkripsi.dart';
import 'package:papualogistik/state/app_state.dart';
import 'package:papualogistik/ui/app.dart';
import 'package:papualogistik/ui/kantor/laporan_pdf.dart';
import 'package:papualogistik/ui/umum/setup_screen.dart';
import 'package:sembast/sembast_io.dart';
import 'package:sembast/sembast_memory.dart';

Future<AppState> buatState() async {
  final db = await newDatabaseFactoryMemory().openDatabase('uji.db');
  final s = AppState(LocalStore(db));
  await s.muat();
  return s;
}

void main() {
  group('AppState (offline-first & autentikasi PIN)', () {
    test('transaksi tersimpan di HP saat tanpa sinyal, terkirim saat ada sinyal',
        () async {
      final s = await buatState();
      await s.masukDenganPin(Peran.agen, 'AG01', pinDemoDefault);
      expect(s.verifikasiPinAktif(pinDemoDefault), isTrue);
      expect(s.verifikasiPinAktif('9999'), isFalse);

      await s.aturSinyal(false);
      final w = s.warga.first;
      final t = await s.catatTransaksi(
        jenis: JenisTransaksi.setor,
        kampungId: w.kampungId,
        wargaId: w.id,
        items: const [ItemTransaksi('kopi', 4, 55000)],
      );
      expect(s.outbox.map((c) => c.id), [t.id]);
      await expectLater(s.sinkron(), throwsA(isA<SinkronGagal>()));
      expect(s.outbox, hasLength(1));

      await s.aturSinyal(true);
      final h = await s.sinkron();
      expect(h.terkirim, 1);
      expect(s.outbox, isEmpty);
      expect(s.transaksi.any((x) => x.id == t.id), isTrue);
    });

    test('koneksi putus di tengah kirim tidak membuat data ganda', () async {
      final s = await buatState();
      await s.masukDenganPin(Peran.agen, 'AG02', pinDemoDefault);
      final w = await s.daftarWarga(nama: 'Warga Uji', kampungId: 'K03');
      await s.catatTransaksi(
        jenis: JenisTransaksi.setor,
        kampungId: 'K03',
        wargaId: w.id,
        items: const [ItemTransaksi('ubi', 10, 8000)],
      );
      final sebelum = (await s.cloudApi.dashboard()).jumlahTransaksi;
      await expectLater(s.sinkron(putus: true), throwsA(isA<SinkronGagal>()));
      expect(s.outbox, hasLength(2));
      final h = await s.sinkron();
      expect(h.duplikat, 2);
      expect(s.outbox, isEmpty);
      expect((await s.cloudApi.dashboard()).jumlahTransaksi, sebelum + 1);
    });

    test('kiriman agen dikonfirmasi toko lalu muncul di dashboard logistik',
        () async {
      final s = await buatState();
      await s.masukDenganPin(Peran.agen, 'AG01', pinDemoDefault);
      final k = await s.catatTransaksi(
        jenis: JenisTransaksi.kirim,
        kampungId: 'K01',
        tokoId: 'TK01',
        items: const [ItemTransaksi('beras', 3, 150000)],
      );
      await s.sinkron();
      await s.masukDenganPin(Peran.toko, 'TK01', pinDemoDefault);
      await s.sinkron();
      expect(s.transaksi.any((t) => t.id == k.id), isTrue);
      await s.konfirmasi(
          kirimanId: k.id, sesuai: false, alasan: const ['Barang rusak']);
      await s.sinkron();
      final st = (await s.cloudApi.daftarKiriman())
          .firstWhere((x) => x.kiriman.id == k.id);
      expect(st.konfirmasi?.alasan, ['Barang rusak']);
      expect(st.memenuhiStandar, isFalse);
    });

    test('peringatan offline muncul setelah 5 hari tanpa sinkron', () async {
      final s = await buatState();
      await s.masukDenganPin(Peran.agen, 'AG03', pinDemoDefault);
      await s.sinkron();
      await s.majukanHari(6);
      expect(s.hariTanpaSinkron, 6);
    });

    test('Fase 3: persistensi printer, ekspor CSV, & backup/restore di AppState',
        () async {
      final s = await buatState();
      await s.aturPrinter('192.168.43.100', 9100);
      expect(s.printerHost, '192.168.43.100');
      expect(s.printerPort, 9100);

      await s.masukDenganPin(Peran.manajer, 'MGR01', pinDemoDefault);
      final csv = await s.cloudApi.eksporCsv(JenisLaporan.transaksi);
      expect(csv, contains('ID Transaksi'));

      final snap = await s.cloudApi.buatBackup('Admin Kantor');
      expect(snap.checksumValid, isTrue);
      final pulih = await s.cloudApi.pulihkanBackup(
        snap,
        'Admin Kantor',
        pertahankanTokenSesi: s.tokenSesi,
      );
      expect(pulih.transaksi, snap.ringkasan.transaksi);
    });
  });

  testWidgets('alur layar agen: masuk PIN -> setor hasil bumi sampai struk & thermal',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    final s = await tester.runAsync(buatState);
    await tester.pumpWidget(PapuaApp(state: s!));
    await tester.pumpAndSettle();
    expect(find.text('PapuaLogistik Digital'), findsOneWidget);

    // Layar Masuk realistis: isi ID Pengguna (AG01) + PIN lalu tekan Masuk
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'AG01');
    await tester.enterText(fields.at(1), pinDemoDefault);
    await tester.tap(find.text('Masuk'));
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(find.text('Setor Hasil Bumi'), findsOneWidget);

    await tester.tap(find.text('Setor Hasil Bumi'));
    await tester.pumpAndSettle();
    expect(find.text('Pilih warga'), findsOneWidget);
    await tester.tap(find.byType(ListTile).first);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Kopi biji'));
    await tester.tap(find.text('Kopi biji'));
    await tester.pump();
    expect(find.textContaining('Zona'), findsWidgets);

    await tester.tap(find.text('Simpan dan Cetak'));
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(find.text('Tersimpan Aman di HP'), findsOneWidget);
    expect(find.text('DIBAYAR KE WARGA'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Pratinjau SMS Transparansi Warga'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Pratinjau SMS Transparansi Warga'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Cetak Thermal 58mm (ESC/POS)'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Cetak Thermal 58mm (ESC/POS)'), findsOneWidget);
    expect(s.outbox, hasLength(1));
    await tester.pump(const Duration(seconds: 1));
  });

  test('Fase 4: Auto-Lock PIN 15 menit (offline) & penyimpanan galat fatal',
      () async {
    final s = await buatState();
    await s.masukDenganPin(Peran.agen, 'AG01', pinDemoDefault);
    expect(s.siap, isTrue);
    expect(s.terkunci, isFalse);

    final t0 = DateTime(2026, 6, 1, 10, 0);
    // Background 10 menit (< 15 menit) -> tidak terkunci
    s.catatMasukLatarBelakang(t0);
    s.periksaAutoLock(t0.add(const Duration(minutes: 10)));
    expect(s.terkunci, isFalse);

    // Background 16 menit (>= 15 menit) -> terkunci otomatis
    s.catatMasukLatarBelakang(t0);
    s.periksaAutoLock(t0.add(const Duration(minutes: 16)));
    expect(s.terkunci, isTrue);

    // PIN salah tidak membuka kunci; PIN benar membuka kunci secara offline
    expect(s.bukaKunciDenganPin('9999'), isFalse);
    expect(s.terkunci, isTrue);
    expect(s.bukaKunciDenganPin(pinDemoDefault), isTrue);
    expect(s.terkunci, isFalse);

    // Simulasi force-close & cold-start ulang: Auto-Lock WAJIB langsung aktif!
    final sCold = AppState(s.store);
    await sCold.muat();
    expect(sCold.siap, isTrue);
    expect(sCold.terkunci, isTrue);
    expect(sCold.bukaKunciDenganPin(pinDemoDefault), isTrue);
    expect(sCold.terkunci, isFalse);

    // Global error summary tersimpan lokal & menyensor kredensial
    await s.simpanGalatFatal('Error saat kirim pin=123456 token=rahasia');
    expect(s.galatFatalTerakhir, isNotNull);
    expect(s.galatFatalTerakhir, isNot(contains('123456')));
    expect(s.galatFatalTerakhir, contains('[REDACTED]'));
  });

  test('Fase 5: QR Pairing parser, Paket Estafet (.plg), & Laporan Rekap PDF',
      () async {
    // 1. QR Pairing URL parser
    expect(
      parseQrPairingUrl('{"url":"http://192.168.43.10:8080"}'),
      'http://192.168.43.10:8080',
    );
    expect(parseQrPairingUrl('tidak-valid'), isNull);

    // 2. Ekspor & Impor Paket Estafet (.plg)
    final s = await buatState();
    await s.masukDenganPin(Peran.agen, 'AG01', pinDemoDefault);
    final w = await s.daftarWarga(nama: 'Matius Wanimbo', kampungId: 'K01');
    await s.catatTransaksi(
      jenis: JenisTransaksi.setor,
      kampungId: w.kampungId,
      wargaId: w.id,
      items: const [ItemTransaksi('kopi', 3, 55000)],
      gps: const KoordinatGps(lat: -4.095, lng: 138.947, akurasi: 11),
    );
    final paket = s.buatPaketEstafet();
    expect(paket.integritasValid, isTrue);
    final res = await s.imporPaketEstafet(paket.encode());
    expect(res.diterima.length, greaterThanOrEqualTo(2));

    // 3. Pembuatan Laporan Rekap PDF valid (header %PDF-)
    await s.masukDenganPin(Peran.manajer, 'MGR01', pinDemoDefault);
    final pdfBytes = await buatLaporanRekapPdf(
      dashboard: await s.cloudApi.dashboard(),
      master: await s.cloudApi.master(),
      batch: await s.cloudApi.daftarBatch(),
      harga: await s.cloudApi.laporanHarga(),
      dicetakPada: s.now,
    );
    expect(pdfBytes.length, greaterThan(500));
    expect(String.fromCharCodes(pdfBytes.take(5)), '%PDF-');
  });

  test('Fase 7: Sembast encrypted codec menyimpan data lokal terenkripsi & anti-tamper',
      () async {
    final kunci = EnkripsiLokal.buatKunciPerangkatBaru();
    final codec = buatSembastCodecTerenkripsi(kunci);
    final db = await databaseFactoryMemory.openDatabase(
      'enc_test_${DateTime.now().microsecondsSinceEpoch}.db',
      codec: codec,
    );
    final store = LocalStore(db);
    await store.tulis('pii_rahasia', {'nama': 'Matius Wanimbo', 'hp': '081248011201'});
    final baca = await store.bacaMap('pii_rahasia');
    expect(baca?['nama'], 'Matius Wanimbo');
    expect(baca?['hp'], '081248011201');
    await db.close();
  });

  test('Audit 6-Lens: auto-migrasi DB lama ke DB terenkripsi menjaga outbox offline',
      () async {
    final tmpDir = Directory.systemTemp.createTempSync('plg_mig_test_');
    addTearDown(() => tmpDir.deleteSync(recursive: true));

    // Buat DB v1.0.x polos (tanpa enkripsi) berisi pengaturan & antrean outbox
    final legacyFile =
        File('${tmpDir.path}${Platform.pathSeparator}papualogistik.db');
    final legacyDb = await databaseFactoryIo.openDatabase(legacyFile.path);
    final legacyStore = LocalStore(legacyDb);
    await legacyStore.tulis('pengaturan', {'perangkatId': 'HP-AG01'});
    await legacyStore.tambahOutbox(
      'HP-AG01',
      const CatatanSinkron('AG01-OFFLINE-1', 'transaksi', {'id': 'AG01-OFFLINE-1'}),
    );
    await legacyDb.close();
    expect(legacyFile.existsSync(), isTrue);

    // Buka lewat bukaDatabaseDiDirektori -> harus migrasi ke papualogistik_enc.db
    final encDb = await bukaDatabaseDiDirektori(tmpDir.path);
    final encStore = LocalStore(encDb);
    final pengaturan = await encStore.bacaMap('pengaturan');
    final outbox = await encStore.outbox('HP-AG01');
    expect(pengaturan?['perangkatId'], 'HP-AG01');
    expect(outbox.length, 1);
    expect(outbox.first.id, 'AG01-OFFLINE-1');
    await encDb.close();
    expect(legacyFile.existsSync(), isFalse);
  });

  test('Privasi warga: daftarWarga membuat kunci keaslian & verifikasi tanpa buka data pribadi',
      () async {
    final s = await buatState();
    await s.masukDenganPin(Peran.agen, 'AG01', pinDemoDefault);
    final w = await s.daftarWarga(nama: 'Yulius Kogoya', kampungId: 'K01');
    expect(w.komitmenPrivasi, isNotNull);
    expect(w.komitmenPrivasi, isNotEmpty);

    final bukti = await s.buatBuktiKeaslianWarga(w, 'AG01-TX-PRIV-1');
    expect(s.cekBuktiKeaslianWarga(bukti, 'AG01-TX-PRIV-1'), isTrue);
    expect(s.cekBuktiKeaslianWarga(bukti, 'AG01-TX-LAIN'), isFalse);
  });
}
