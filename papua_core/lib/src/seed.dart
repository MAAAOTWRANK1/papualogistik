import 'api.dart';
import 'auth.dart';
import 'cloud_service.dart';
import 'models.dart';
import 'tarif.dart';

/// Data contoh untuk demo dan pengujian.
const kampungContoh = [
  Kampung('K01', 'Kurima', 'Kurima', 1),
  Kampung('K02', 'Tangma', 'Kurima', 3),
  Kampung('K03', 'Bokondini', 'Bokondini', 1),
  Kampung('K04', 'Kayo', 'Bokondini', 2),
  Kampung('K05', 'Kelila', 'Kelila', 1),
  Kampung('K06', 'Wodo', 'Kelila', 2),
  Kampung('K07', 'Pugima', 'Kurima', 2),
  Kampung('K08', 'Mulia', 'Kelila', 3),
];

const barangContoh = [
  Barang('kopi', 'Kopi biji', 'kg', 1, 55000, JenisBarang.setor, stokMinimum: 25),
  Barang('kakao', 'Kakao kering', 'kg', 1, 30000, JenisBarang.setor, stokMinimum: 20),
  Barang('ubi', 'Ubi jalar', 'kg', 1, 8000, JenisBarang.setor, stokMinimum: 30),
  Barang('sayur', 'Sayur', 'ikat', 0.5, 10000, JenisBarang.setor, stokMinimum: 15),
  Barang('buahmerah', 'Buah merah', 'buah', 2, 40000, JenisBarang.setor, stokMinimum: 10),
  Barang('madu', 'Madu hutan', 'botol', 0.7, 85000, JenisBarang.setor, stokMinimum: 8),
  Barang('beras', 'Beras', 'karung 10 kg', 10, 150000, JenisBarang.pokok, stokMinimum: 12),
  Barang('gula', 'Gula pasir', 'kg', 1, 20000, JenisBarang.pokok, stokMinimum: 20),
  Barang('minyak', 'Minyak goreng', 'liter', 0.9, 22000, JenisBarang.pokok, stokMinimum: 15),
  Barang('garam', 'Garam', 'bungkus', 0.5, 6000, JenisBarang.pokok, stokMinimum: 25),
  Barang('sabun', 'Sabun', 'batang', 0.1, 5000, JenisBarang.pokok, stokMinimum: 30),
  Barang('tepung', 'Tepung terigu', 'kg', 1, 16000, JenisBarang.pokok, stokMinimum: 15),
  Barang('teh', 'Teh celup', 'kotak', 0.2, 12000, JenisBarang.pokok, stokMinimum: 12),
];

const agenContoh = [
  Agen('AG01', 'Yosep Wenda', ['K01', 'K02', 'K07']),
  Agen('AG02', 'Maria Kogoya', ['K03', 'K04']),
  Agen('AG03', 'Natan Tabuni', ['K05', 'K06', 'K08']),
];

const tokoContoh = [
  Toko('TK01', 'Toko Kurima Jaya', 'K01'),
  Toko('TK02', 'Kios Kayo', 'K04'),
  Toko('TK03', 'Toko Wodo Sejahtera', 'K06'),
  Toko('TK04', 'Kios Mulia Indah', 'K08'),
];

/// State awal bersih untuk operasional produksi (tanpa warga fiktif,
/// tanpa riwayat transaksi palsu, tanpa batch palsu).
/// Katalog awal kampung/barang/agen/toko dapat disesuaikan langsung di
/// berkas `data/cloud.json` sebelum operasional dimulai.
CloudState buatStateProduksi(DateTime now) {
  final tarif1 = TarifVersi(
    versi: 1,
    berlakuMulai: DateTime(now.year, now.month, now.day),
    biayaTetap: 2000,
    perKg: const {1: 1500, 2: 3000, 3: 5000},
    dibuatOleh: 'Pengurus',
  );
  return CloudState(
    kampung: List.of(kampungContoh),
    barang: List.of(barangContoh),
    agen: List.of(agenContoh),
    toko: List.of(tokoContoh),
    tarif: [tarif1],
    input: const InputMutu(
      gudangKeluar: {},
      transaksiDiLuarSistem: 0,
      biayaOperasional: 0,
      biayaPerTransaksiAwal: 12000,
    ),
    audit: [
      LogAudit(now, 'Sistem', 'INISIALISASI',
          'Database produksi dibuat (0 warga, 0 transaksi)'),
    ],
  );
}

const _namaDepan = [
  'Agus', 'Yohana', 'Markus', 'Rut', 'Petrus', 'Selina', 'Daniel', 'Ester',
  'Lukas', 'Debora', 'Simon', 'Naomi', 'Paulus', 'Lea', 'Yakob', 'Sara',
  'Elias', 'Mina', 'Otto', 'Hana', 'Filipus', 'Rahel', 'Matius', 'Dina',
  'Yulius', 'Martha', 'Beni', 'Ribka', 'Kaleb', 'Elisabet',
];
const _namaMarga = [
  'Wenda', 'Kogoya', 'Tabuni', 'Wanimbo', 'Yikwa', 'Murib',
  'Gombo', 'Magayang', 'Kossay', 'Hisage', 'Elopere', 'Wetipo',
];

/// Generator acak deterministik (LCG) supaya data contoh selalu sama.
class _Acak {
  int _s;
  _Acak(this._s);
  double next() {
    _s = (_s * 1103515245 + 12345) & 0x7fffffff;
    return _s / 0x7fffffff;
  }

  int antara(int a, int b) => a + (next() * (b - a + 1)).floor().clamp(0, b - a);
  T pilih<T>(List<T> l) => l[antara(0, l.length - 1)];
}

CloudState buatDataContoh(DateTime now,
    {bool denganRiwayat = true, int benih = 28}) {
  final awal = now.subtract(const Duration(days: 60));
  final tarif1 = TarifVersi(
    versi: 1,
    berlakuMulai: DateTime(awal.year, awal.month, awal.day),
    biayaTetap: 2000,
    perKg: const {1: 1500, 2: 3000, 3: 5000},
  );
  final demoHash = hashPin(pinDemoDefault);
  final state = CloudState(
    kampung: List.of(kampungContoh),
    barang: List.of(barangContoh),
    agen: List.of(agenContoh),
    toko: List.of(tokoContoh),
    tarif: [tarif1],
    input: const InputMutu(
      gudangKeluar: {},
      transaksiDiLuarSistem: 0,
      biayaOperasional: 0,
      biayaPerTransaksiAwal: 12000,
    ),
    pinHash: {
      for (final (p, id, _) in daftarAkunKantorDefault)
        kunciPinPeran(p, id): demoHash,
      for (final a in agenContoh) kunciPinPeran(Peran.agen, a.id): demoHash,
      for (final t in tokoContoh) kunciPinPeran(Peran.toko, t.id): demoHash,
    },
  );
  final r = _Acak(benih);

  // Warga: 15 per agen (total 45 warga realistis dengan variasi kampung & nomor HP).
  var no = 0;
  for (final a in agenContoh) {
    for (var i = 1; i <= 15; i++) {
      no++;
      final id = 'W-${a.id}-${i.toString().padLeft(4, '0')}';
      state.warga[id] = Warga(
        id: id,
        nama: '${_namaDepan[(no * 7) % _namaDepan.length]} '
            '${_namaMarga[(no * 5) % _namaMarga.length]}',
        kampungId: a.kampungIds[i % a.kampungIds.length],
        hp: i % 4 != 0 ? '08124${(1000000 + no * 7919) % 10000000}' : null,
        agenId: a.id,
        dibuat: awal,
        komitmenPrivasi: 'PRIV-$id',
      );
      state.diproses.add(id);
    }
  }
  state.audit.add(LogAudit(awal, 'Sistem', 'MIGRASI',
      '${state.warga.length} warga hasil pembersihan data dimuat'));
  if (!denganRiwayat) return state;

  final barang = {for (final b in barangContoh) b.id: b};
  final kampung = {for (final k in kampungContoh) k.id: k};
  final setorIds =
      barangContoh.where((b) => b.jenis == JenisBarang.setor).toList();
  final pokokIds =
      barangContoh.where((b) => b.jenis == JenisBarang.pokok).toList();
  final seq = <String, int>{};
  final hari0 = DateTime(now.year, now.month, now.day);
  final belumBayar = <int, List<String>>{};

  String idTx(String agen, DateTime t) {
    final n = seq[agen] = (seq[agen] ?? 0) + 1;
    return '$agen-${n.toString().padLeft(5, '0')}-'
        '${t.year}${t.month.toString().padLeft(2, '0')}${t.day.toString().padLeft(2, '0')}'
        '${t.hour.toString().padLeft(2, '0')}${t.minute.toString().padLeft(2, '0')}';
  }

  DateTime terima(DateTime t) => t.add(Duration(
      hours: r.next() < 0.05 ? r.antara(26, 60) : r.antara(1, 20)));

  for (var d = -30; d <= -1; d++) {
    final tgl = hari0.add(Duration(days: d));
    final nSetor = r.antara(3, 5);
    for (var i = 0; i < nSetor; i++) {
      final a = r.pilih(agenContoh);
      final w =
          r.pilih(state.warga.values.where((w) => w.agenId == a.id).toList());
      final t =
          tgl.add(Duration(hours: 7 + r.antara(0, 9), minutes: r.antara(0, 59)));
      final items = [
        for (final b in {
          r.pilih(setorIds),
          if (r.next() < 0.3) r.pilih(setorIds)
        })
          ItemTransaksi(b.id, r.antara(2, 15).toDouble(), b.harga)
      ];
      final tarif = tarif1.hitung(items, barang, kampung[w.kampungId]!).total;
      final id = idTx(a.id, t);
      state.transaksi[id] = Transaksi(
        id: id,
        jenis: JenisTransaksi.setor,
        agenId: a.id,
        kampungId: w.kampungId,
        wargaId: w.id,
        items: items,
        tarifVersi: 1,
        tarif: tarif,
        dibuat: t,
        diterimaCloud: terima(t),
      );
      state.diproses.add(id);
      final lag = (7 - (d + 30) / 10).round() + r.antara(-1, 1);
      (belumBayar[d + lag] ??= []).add(id);
    }
    final nKirim = r.antara(1, 3);
    for (var i = 0; i < nKirim; i++) {
      final toko = r.pilih(tokoContoh);
      final a =
          agenContoh.firstWhere((a) => a.kampungIds.contains(toko.kampungId));
      final t =
          tgl.add(Duration(hours: 6 + r.antara(0, 4), minutes: r.antara(0, 59)));
      final items = [
        for (final b in {r.pilih(pokokIds), r.pilih(pokokIds)})
          ItemTransaksi(b.id, r.antara(2, 10).toDouble(), b.harga)
      ];
      final id = idTx(a.id, t);
      state.transaksi[id] = Transaksi(
        id: id,
        jenis: JenisTransaksi.kirim,
        agenId: a.id,
        kampungId: toko.kampungId,
        tokoId: toko.id,
        items: items,
        tarifVersi: 1,
        tarif: tarif1.hitung(items, barang, kampung[toko.kampungId]!).total,
        dibuat: t,
        diterimaCloud: terima(t),
      );
      state.diproses.add(id);
      if (d <= -2 && r.next() < 0.95) {
        final lama = r.next() < 0.03 ? r.antara(80, 110) : r.antara(10, 60);
        final sesuai = r.next() > 0.05;
        final kid = 'KF-${toko.id}-$id';
        state.konfirmasi[id] = Konfirmasi(
          id: kid,
          kirimanId: id,
          tokoId: toko.id,
          sesuaiStandar: sesuai,
          alasan: sesuai ? const [] : [r.pilih(alasanTidakStandar)],
          dipindai: t.add(Duration(hours: lama)),
        );
        state.diproses.add(kid);
      }
    }
  }

  final hariBayar = belumBayar.keys.where((k) => k <= -2).toList()..sort();
  for (final d in hariBayar) {
    final tgl = hari0.add(Duration(days: d, hours: 15));
    final ids = belumBayar[d]!;
    final bid =
        'B-${tgl.year}${tgl.month.toString().padLeft(2, '0')}${tgl.day.toString().padLeft(2, '0')}';
    var total = 0;
    for (final id in ids) {
      final t = state.transaksi[id]!;
      total += t.total;
      state.transaksi[id] = t.copyWith(batchId: bid, dibayar: tgl);
    }
    state.batch.add(BatchPembayaran(
      id: bid,
      tanggal: tgl.subtract(const Duration(hours: 5)),
      transaksiIds: ids,
      total: total,
      status: StatusBatch.dibayar,
      penyetuju: 'KEU01 · Kepala Keuangan',
      dibayar: tgl,
      statusTx: {for (final id in ids) id: StatusTxBatch.disetujui},
    ));
  }

  // Jadikan transaksi kemarin (d == -1) sebagai 1 batch berstatus `menunggu`
  // agar Keuangan dapat langsung menguji Setujui / Tolak / Ganti per transaksi,
  // sementara transaksi hari ini (d == 0) tetap bebas sebagai kandidat pengganti.
  final idsKemarin = belumBayar[-1];
  if (idsKemarin != null && idsKemarin.isNotEmpty) {
    final tglKemarin = hari0.add(const Duration(days: -1, hours: 10));
    final bidKemarin =
        'B-${tglKemarin.year}${tglKemarin.month.toString().padLeft(2, '0')}${tglKemarin.day.toString().padLeft(2, '0')}';
    var totalKemarin = 0;
    for (final id in idsKemarin) {
      final t = state.transaksi[id]!;
      totalKemarin += t.total;
      state.transaksi[id] = t.copyWith(batchId: bidKemarin);
    }
    state.batch.add(BatchPembayaran(
      id: bidKemarin,
      tanggal: tglKemarin,
      transaksiIds: idsKemarin,
      total: totalKemarin,
      status: StatusBatch.menunggu,
    ));
  }

  // Tambahkan 2 kiriman aktif menuju TK01 (belum dipindai toko) agar siap langsung dites pindai QR.
  for (var i = 1; i <= 2; i++) {
    final tKirim = now.subtract(Duration(hours: 4 * i));
    final itemsKirim = [
      ItemTransaksi('beras', i.toDouble(), barang['beras']!.harga),
      ItemTransaksi('gula', 2, barang['gula']!.harga),
    ];
    final kId = 'AG01-DEMO-KIRIM-0$i';
    state.transaksi[kId] = Transaksi(
      id: kId,
      jenis: JenisTransaksi.kirim,
      agenId: 'AG01',
      kampungId: 'K01',
      tokoId: 'TK01',
      items: itemsKirim,
      tarifVersi: tarif1.versi,
      tarif: tarif1.hitung(itemsKirim, barang, kampung['K01']!).total,
      dibuat: tKirim,
      diterimaCloud: tKirim.add(const Duration(minutes: 15)),
      gps: const KoordinatGps(lat: -4.0912, lng: 138.9418, akurasi: 12),
    );
    state.diproses.add(kId);
  }

  final sistem = <String, double>{};
  for (final t in state.transaksi.values) {
    if (t.jenis != JenisTransaksi.kirim) continue;
    for (final i in t.items) {
      sistem[i.barangId] = (sistem[i.barangId] ?? 0) + i.qty;
    }
  }
  final n = state.transaksi.length;
  state.input = InputMutu(
    gudangKeluar: {
      for (final e in sistem.entries)
        e.key: (e.value * (1.02 + r.next() * 0.05)).roundToDouble()
    },
    transaksiDiLuarSistem: (n * 0.52).round(),
    biayaOperasional: (n * 12000 * 1.08).round(),
    biayaPerTransaksiAwal: 12000,
  );
  state.audit.add(LogAudit(hari0.subtract(const Duration(days: 1)), 'Sistem',
      'RIWAYAT', '$n transaksi 30 hari terakhir (data contoh)'));

  // Saldo stok awal realistis di gudang koperasi (beberapa item menipis/habis untuk demo alert).
  const stokAwalDemo = <String, double>{
    'kopi': 84,
    'kakao': 42,
    'ubi': 65,
    'sayur': 12, // menipis (min 15)
    'buahmerah': 18,
    'madu': 14,
    'beras': 26,
    'gula': 48,
    'minyak': 9, // menipis (min 15)
    'garam': 60,
    'sabun': 75,
    'tepung': 22,
    'teh': 0, // habis (min 12)
  };
  for (final e in stokAwalDemo.entries) {
    state.stok[e.key] = e.value;
    state.mutasiStok.add(MutasiStok(
      id: 'STK-INIT-${e.key}',
      barangId: e.key,
      jenis: JenisMutasiStok.masuk,
      qty: e.value,
      saldoSetelah: e.value,
      keterangan: 'Stok awal gudang koperasi (data contoh)',
      oleh: 'LOG01',
      waktu: awal,
    ));
  }
  return state;
}
