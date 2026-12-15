import 'auth.dart';
import 'ekspor.dart';
import 'estafet.dart';
import 'models.dart';
import 'tarif.dart';

/// Peran pengguna (akses berbasis peran / Separation of Duties).
enum Peran { agen, toko, keuangan, logistik, mutu, manajer }

extension PeranX on Peran {
  /// Benar untuk 4 peran operasional kantor (keuangan, logistik, mutu, manajer).
  bool get adalahKantor =>
      this == Peran.keuangan ||
      this == Peran.logistik ||
      this == Peran.mutu ||
      this == Peran.manajer;

  /// Label tampilan ramah pengguna dalam bahasa Indonesia.
  String get label => switch (this) {
        Peran.agen => 'Agen Distribusi',
        Peran.toko => 'Toko Kampung',
        Peran.keuangan => 'Keuangan',
        Peran.logistik => 'Logistik',
        Peran.mutu => 'Petugas Mutu',
        Peran.manajer => 'Manajer Koperasi',
      };
}

/// Parser peran yang juga mendukung migrasi otomatis string lama `'kantor'` -> `Peran.manajer`.
Peran parsePeran(Object? raw) {
  if (raw is! String) throw const FormatException('Field "peran" harus string');
  final bersih = raw.trim().toLowerCase();
  if (bersih == 'kantor') return Peran.manajer;
  for (final p in Peran.values) {
    if (p.name == bersih) return p;
  }
  throw FormatException('Peran "$raw" tidak dikenal');
}

/// Data master yang turun dari cloud ke hub lalu ke perangkat setiap sinkron.
class MasterData {
  final List<Kampung> kampung;
  final List<Barang> barang;
  final List<Agen> agen;
  final List<Toko> toko;
  final TarifVersi tarif;

  const MasterData({
    required this.kampung,
    required this.barang,
    required this.agen,
    required this.toko,
    required this.tarif,
  });

  Map<String, Kampung> get kampungById => {for (final k in kampung) k.id: k};
  Map<String, Barang> get barangById => {for (final b in barang) b.id: b};
  Map<String, Toko> get tokoById => {for (final t in toko) t.id: t};
  Map<String, Agen> get agenById => {for (final a in agen) a.id: a};

  List<Kampung> get kampungAktif => kampung.where((k) => k.aktif).toList();
  List<Barang> get barangAktif => barang.where((b) => b.aktif).toList();
  List<Agen> get agenAktif => agen.where((a) => a.aktif).toList();
  List<Toko> get tokoAktif => toko.where((t) => t.aktif).toList();

  Map<String, Object?> toJson() => {
        'kampung': kampung.map((e) => e.toJson()).toList(),
        'barang': barang.map((e) => e.toJson()).toList(),
        'agen': agen.map((e) => e.toJson()).toList(),
        'toko': toko.map((e) => e.toJson()).toList(),
        'tarif': tarif.toJson(),
      };
  factory MasterData.fromJson(Map<String, Object?> j) => MasterData(
        kampung: _list(j['kampung'], Kampung.fromJson),
        barang: _list(j['barang'], Barang.fromJson),
        agen: _list(j['agen'], Agen.fromJson),
        toko: _list(j['toko'], Toko.fromJson),
        tarif: TarifVersi.fromJson(_map(j['tarif'], 'tarif')),
      );
}

Map<String, Object?> _map(Object? v, String field) {
  if (v is Map) return v.cast<String, Object?>();
  throw FormatException('Field "$field" harus berupa objek');
}

List<T> _list<T>(Object? v, T Function(Map<String, Object?>) f) =>
    (v as List? ?? const []).map((e) => f(_map(e, 'list[]'))).toList();

List<String> _strList(Object? v, String field) {
  if (v == null) return const [];
  if (v is! List) throw FormatException('Field "$field" harus berupa daftar');
  return v.map((e) {
    if (e is String) return e;
    throw FormatException('Item "$field" harus berupa string');
  }).toList();
}

Map<String, String> _strMap(Object? v, String field) {
  if (v == null) return const {};
  if (v is! Map) throw FormatException('Field "$field" harus berupa objek');
  return v.map((k, val) => MapEntry('$k', '$val'));
}

Peran _parsePeran(Object? raw) => parsePeran(raw);

class SyncRequest {
  final String perangkatId;
  final Peran peran;

  /// ID agen atau toko pemilik perangkat.
  final String pemilikId;
  final List<CatatanSinkron> catatan;
  final DateTime waktuPerangkat;

  const SyncRequest({
    required this.perangkatId,
    required this.peran,
    required this.pemilikId,
    required this.catatan,
    required this.waktuPerangkat,
  });

  Map<String, Object?> toJson() => {
        'perangkatId': perangkatId,
        'peran': peran.name,
        'pemilikId': pemilikId,
        'catatan': catatan.map((e) => e.toJson()).toList(),
        'waktuPerangkat': waktuPerangkat.toIso8601String(),
      };
  factory SyncRequest.fromJson(Map<String, Object?> j) {
    final perangkatId = j['perangkatId'];
    final pemilikId = j['pemilikId'];
    final waktu = j['waktuPerangkat'];
    if (perangkatId is! String ||
        perangkatId.trim().isEmpty ||
        pemilikId is! String ||
        pemilikId.trim().isEmpty ||
        waktu is! String) {
      throw const FormatException('SyncRequest tidak lengkap');
    }
    return SyncRequest(
      perangkatId: perangkatId,
      peran: _parsePeran(j['peran']),
      pemilikId: pemilikId,
      catatan: _list(j['catatan'], CatatanSinkron.fromJson),
      waktuPerangkat: DateTime.parse(waktu),
    );
  }
}

class SyncResponse {
  /// Catatan yang diterima (boleh dihapus dari outbox perangkat).
  final List<String> diterima;

  /// Catatan yang sudah pernah diterima sebelumnya (kiriman ulang).
  final List<String> duplikat;

  /// Catatan yang ditolak permanen beserta alasannya.
  final Map<String, String> ditolak;

  /// Catatan yang ditunda sementara (mis. kiriman agen belum masuk cloud).
  /// Perangkat HARUS mempertahankan catatan ini di outbox agar otomatis dicoba ulang.
  final Map<String, String> tunda;

  /// `cloud` bila langsung resmi, `hub` bila baru tertampung di hub.
  final String tujuan;
  final MasterData master;

  /// Agen: warga dampingannya. Toko: kosong.
  final List<Warga> warga;

  /// Agen: transaksinya sendiri. Toko: kiriman ke tokonya.
  final List<Transaksi> transaksi;

  /// Toko: konfirmasi penerimaan yang sudah tercatat di cloud.
  final List<Konfirmasi> konfirmasi;

  /// Agen: daftar serah terima tunai warga yang ditugaskan ke agen ini.
  final List<PenyerahanTunai> serahTunai;
  final DateTime waktuServer;

  const SyncResponse({
    required this.diterima,
    required this.duplikat,
    required this.ditolak,
    required this.tujuan,
    required this.master,
    required this.warga,
    required this.transaksi,
    required this.waktuServer,
    this.tunda = const {},
    this.konfirmasi = const [],
    this.serahTunai = const [],
  });

  Map<String, Object?> toJson() => {
        'diterima': diterima,
        'duplikat': duplikat,
        'ditolak': ditolak,
        'tunda': tunda,
        'tujuan': tujuan,
        'master': master.toJson(),
        'warga': warga.map((e) => e.toJson()).toList(),
        'transaksi': transaksi.map((e) => e.toJson()).toList(),
        'konfirmasi': konfirmasi.map((e) => e.toJson()).toList(),
        if (serahTunai.isNotEmpty)
          'serahTunai': serahTunai.map((e) => e.toJson()).toList(),
        'waktuServer': waktuServer.toIso8601String(),
      };
  factory SyncResponse.fromJson(Map<String, Object?> j) => SyncResponse(
        diterima: _strList(j['diterima'], 'diterima'),
        duplikat: _strList(j['duplikat'], 'duplikat'),
        ditolak: _strMap(j['ditolak'], 'ditolak'),
        tunda: _strMap(j['tunda'], 'tunda'),
        tujuan: j['tujuan'] as String,
        master: MasterData.fromJson(_map(j['master'], 'master')),
        warga: _list(j['warga'], Warga.fromJson),
        transaksi: _list(j['transaksi'], Transaksi.fromJson),
        konfirmasi: _list(j['konfirmasi'], Konfirmasi.fromJson),
        serahTunai: _list(j['serahTunai'], PenyerahanTunai.fromJson),
        waktuServer: DateTime.parse(j['waktuServer'] as String),
      );
}

/// Satu indikator MOV.
class Indikator {
  final String kode;
  final String nama;
  final String satuan;
  final double baseline;
  final double targetPilot;
  final double targetMov;
  final double? nilai;
  final bool makinKecilMakinBaik;
  final String metode;

  const Indikator({
    required this.kode,
    required this.nama,
    required this.satuan,
    required this.baseline,
    required this.targetPilot,
    required this.targetMov,
    required this.nilai,
    required this.makinKecilMakinBaik,
    required this.metode,
  });

  bool get tercapai =>
      nilai != null &&
      (makinKecilMakinBaik ? nilai! <= targetMov : nilai! >= targetMov);

  Map<String, Object?> toJson() => {
        'kode': kode,
        'nama': nama,
        'satuan': satuan,
        'baseline': baseline,
        'targetPilot': targetPilot,
        'targetMov': targetMov,
        'nilai': nilai,
        'makinKecilMakinBaik': makinKecilMakinBaik,
        'metode': metode,
      };
  factory Indikator.fromJson(Map<String, Object?> j) => Indikator(
        kode: j['kode'] as String,
        nama: j['nama'] as String,
        satuan: j['satuan'] as String,
        baseline: (j['baseline'] as num).toDouble(),
        targetPilot: (j['targetPilot'] as num).toDouble(),
        targetMov: (j['targetMov'] as num).toDouble(),
        nilai: (j['nilai'] as num?)?.toDouble(),
        makinKecilMakinBaik: j['makinKecilMakinBaik'] as bool,
        metode: j['metode'] as String,
      );
}

/// Input manual dari petugas mutu, koordinator adopsi, dan keuangan.
class InputMutu {
  final Map<String, double> gudangKeluar;
  final int transaksiDiLuarSistem;
  final int biayaOperasional;
  final int biayaPerTransaksiAwal;

  const InputMutu({
    required this.gudangKeluar,
    required this.transaksiDiLuarSistem,
    required this.biayaOperasional,
    required this.biayaPerTransaksiAwal,
  });

  Map<String, Object?> toJson() => {
        'gudangKeluar': gudangKeluar,
        'transaksiDiLuarSistem': transaksiDiLuarSistem,
        'biayaOperasional': biayaOperasional,
        'biayaPerTransaksiAwal': biayaPerTransaksiAwal,
      };
  factory InputMutu.fromJson(Map<String, Object?> j) {
    final g = _map(j['gudangKeluar'], 'gudangKeluar');
    final luar = j['transaksiDiLuarSistem'];
    final biaya = j['biayaOperasional'];
    final awal = j['biayaPerTransaksiAwal'];
    if (luar is! num || biaya is! num || awal is! num) {
      throw const FormatException('Field angka InputMutu tidak valid');
    }
    return InputMutu(
      gudangKeluar: g.map((k, v) {
        if (v is! num || !v.isFinite) {
          throw FormatException('Jumlah gudang "$k" tidak valid');
        }
        return MapEntry(k, v.toDouble());
      }),
      transaksiDiLuarSistem: luar.round(),
      biayaOperasional: biaya.round(),
      biayaPerTransaksiAwal: awal.round(),
    );
  }
}

class RekapDistrik {
  final String distrik;
  final int transaksi;
  final double beratKg;
  final int nilai;

  const RekapDistrik({
    required this.distrik,
    required this.transaksi,
    required this.beratKg,
    required this.nilai,
  });

  Map<String, Object?> toJson() => {
        'distrik': distrik,
        'transaksi': transaksi,
        'beratKg': beratKg,
        'nilai': nilai,
      };

  factory RekapDistrik.fromJson(Map<String, Object?> j) => RekapDistrik(
        distrik: j['distrik'] as String,
        transaksi: j['transaksi'] as int,
        beratKg: (j['beratKg'] as num).toDouble(),
        nilai: j['nilai'] as int,
      );
}

class RekapAgen {
  final String agenId;
  final String nama;
  final int transaksi;
  final int nilai;

  const RekapAgen({
    required this.agenId,
    required this.nama,
    required this.transaksi,
    required this.nilai,
  });

  Map<String, Object?> toJson() => {
        'agenId': agenId,
        'nama': nama,
        'transaksi': transaksi,
        'nilai': nilai,
      };

  factory RekapAgen.fromJson(Map<String, Object?> j) => RekapAgen(
        agenId: j['agenId'] as String,
        nama: j['nama'] as String,
        transaksi: j['transaksi'] as int,
        nilai: j['nilai'] as int,
      );
}

class RekapKomoditas {
  final String barangId;
  final String nama;
  final String satuan;
  final double qty;
  final int nilai;

  const RekapKomoditas({
    required this.barangId,
    required this.nama,
    required this.satuan,
    required this.qty,
    required this.nilai,
  });

  Map<String, Object?> toJson() => {
        'barangId': barangId,
        'nama': nama,
        'satuan': satuan,
        'qty': qty,
        'nilai': nilai,
      };

  factory RekapKomoditas.fromJson(Map<String, Object?> j) => RekapKomoditas(
        barangId: j['barangId'] as String,
        nama: j['nama'] as String,
        satuan: j['satuan'] as String,
        qty: (j['qty'] as num).toDouble(),
        nilai: j['nilai'] as int,
      );
}

class Dashboard {
  final DateTime dari;
  final DateTime sampai;
  final List<Indikator> mov;
  final List<Indikator> pendukung;
  final int jumlahTransaksi;
  final int menungguBayar;
  final int nilaiMenungguBayar;
  final int kirimanBelumDikonfirmasi;
  final int antreanHub;
  final InputMutu input;
  final int totalNilaiSetor;
  final int totalNilaiKirim;
  final int totalOngkosAngkut;
  final int totalSudahDibayar;
  final double totalBeratKg;
  final int totalWarga;
  final List<RekapDistrik> rekapDistrik;
  final List<RekapAgen> rekapAgen;
  final List<RekapKomoditas> topKomoditas;

  const Dashboard({
    required this.dari,
    required this.sampai,
    required this.mov,
    required this.pendukung,
    required this.jumlahTransaksi,
    required this.menungguBayar,
    required this.nilaiMenungguBayar,
    required this.kirimanBelumDikonfirmasi,
    required this.antreanHub,
    required this.input,
    this.totalNilaiSetor = 0,
    this.totalNilaiKirim = 0,
    this.totalOngkosAngkut = 0,
    this.totalSudahDibayar = 0,
    this.totalBeratKg = 0,
    this.totalWarga = 0,
    this.rekapDistrik = const [],
    this.rekapAgen = const [],
    this.topKomoditas = const [],
  });

  Map<String, Object?> toJson() => {
        'dari': dari.toIso8601String(),
        'sampai': sampai.toIso8601String(),
        'mov': mov.map((e) => e.toJson()).toList(),
        'pendukung': pendukung.map((e) => e.toJson()).toList(),
        'jumlahTransaksi': jumlahTransaksi,
        'menungguBayar': menungguBayar,
        'nilaiMenungguBayar': nilaiMenungguBayar,
        'kirimanBelumDikonfirmasi': kirimanBelumDikonfirmasi,
        'antreanHub': antreanHub,
        'input': input.toJson(),
        'totalNilaiSetor': totalNilaiSetor,
        'totalNilaiKirim': totalNilaiKirim,
        'totalOngkosAngkut': totalOngkosAngkut,
        'totalSudahDibayar': totalSudahDibayar,
        'totalBeratKg': totalBeratKg,
        'totalWarga': totalWarga,
        'rekapDistrik': rekapDistrik.map((e) => e.toJson()).toList(),
        'rekapAgen': rekapAgen.map((e) => e.toJson()).toList(),
        'topKomoditas': topKomoditas.map((e) => e.toJson()).toList(),
      };
  factory Dashboard.fromJson(Map<String, Object?> j) => Dashboard(
        dari: DateTime.parse(j['dari'] as String),
        sampai: DateTime.parse(j['sampai'] as String),
        mov: _list(j['mov'], Indikator.fromJson),
        pendukung: _list(j['pendukung'], Indikator.fromJson),
        jumlahTransaksi: j['jumlahTransaksi'] as int,
        menungguBayar: j['menungguBayar'] as int,
        nilaiMenungguBayar: j['nilaiMenungguBayar'] as int,
        kirimanBelumDikonfirmasi: j['kirimanBelumDikonfirmasi'] as int,
        antreanHub: j['antreanHub'] as int,
        input: InputMutu.fromJson(_map(j['input'], 'input')),
        totalNilaiSetor: (j['totalNilaiSetor'] as int?) ?? 0,
        totalNilaiKirim: (j['totalNilaiKirim'] as int?) ?? 0,
        totalOngkosAngkut: (j['totalOngkosAngkut'] as int?) ?? 0,
        totalSudahDibayar: (j['totalSudahDibayar'] as int?) ?? 0,
        totalBeratKg: (j['totalBeratKg'] as num?)?.toDouble() ?? 0,
        totalWarga: (j['totalWarga'] as int?) ?? 0,
        rekapDistrik: _list(j['rekapDistrik'], RekapDistrik.fromJson),
        rekapAgen: _list(j['rekapAgen'], RekapAgen.fromJson),
        topKomoditas: _list(j['topKomoditas'], RekapKomoditas.fromJson),
      );
}

/// Status satu kiriman untuk petugas logistik.
class StatusKiriman {
  final Transaksi kiriman;
  final Konfirmasi? konfirmasi;
  final double? lamaHari;
  final bool memenuhiStandar;

  const StatusKiriman(
      this.kiriman, this.konfirmasi, this.lamaHari, this.memenuhiStandar);

  Map<String, Object?> toJson() => {
        'kiriman': kiriman.toJson(),
        'konfirmasi': konfirmasi?.toJson(),
        'lamaHari': lamaHari,
        'memenuhiStandar': memenuhiStandar,
      };
  factory StatusKiriman.fromJson(Map<String, Object?> j) => StatusKiriman(
        Transaksi.fromJson(_map(j['kiriman'], 'kiriman')),
        j['konfirmasi'] == null
            ? null
            : Konfirmasi.fromJson(_map(j['konfirmasi'], 'konfirmasi')),
        (j['lamaHari'] as num?)?.toDouble(),
        j['memenuhiStandar'] as bool,
      );
}

/// Laporan harga agregat per kampung (kelompok < 3 warga tidak ditampilkan).
class HargaAgregat {
  final String kampungId;
  final String barangId;
  final double volume;
  final int nilai;
  final int jumlahWarga;

  const HargaAgregat(
      this.kampungId, this.barangId, this.volume, this.nilai, this.jumlahWarga);

  double get hargaRata => volume == 0 ? 0 : nilai / volume;

  Map<String, Object?> toJson() => {
        'kampungId': kampungId,
        'barangId': barangId,
        'volume': volume,
        'nilai': nilai,
        'jumlahWarga': jumlahWarga,
      };
  factory HargaAgregat.fromJson(Map<String, Object?> j) => HargaAgregat(
        j['kampungId'] as String,
        j['barangId'] as String,
        (j['volume'] as num).toDouble(),
        j['nilai'] as int,
        j['jumlahWarga'] as int,
      );
}

class ApiException implements Exception {
  final String pesan;
  final int statusCode;
  const ApiException(this.pesan, {this.statusCode = 400});
  @override
  String toString() => pesan;
}

/// Kontrak API cloud. Dipakai langsung (mode demo) atau lewat HTTP ke `server/`.
abstract class CloudApi {
  Future<StatusAuth> statusAuth();
  Future<SesiPerangkat> klaimKantor({
    required String perangkatId,
    required String pin,
  });
  Future<SesiPerangkat> masuk({
    Peran? peran,
    required String pemilikId,
    required String perangkatId,
    required String pin,
  });
  Future<void> keluarSesi(String token);
  Future<void> aturPinPerangkat({
    required Peran peran,
    required String pemilikId,
    required String pinBaru,
    required String oleh,
    String? kecualiToken,
  });

  Future<SyncResponse> sinkron(SyncRequest req);
  Future<SyncResponse> teruskanEstafet(PaketEstafet paket, String kurirOleh);
  Future<MasterData> master();
  Future<Kampung> simpanKampung(Kampung kampung, String oleh);
  Future<Barang> simpanBarang(Barang barang, String oleh);
  Future<Agen> simpanAgen(Agen agen, String oleh);
  Future<Toko> simpanToko(Toko toko, String oleh);

  Future<Dashboard> dashboard();
  Future<void> simpanInput(InputMutu input, String oleh);
  Future<List<BatchPembayaran>> daftarBatch();
  Future<BatchPembayaran> buatBatch(String oleh);
  Future<BatchPembayaran> setujuiBatch(String id, String oleh);
  Future<BatchPembayaran> tolakBatch(String id, String alasan, String oleh);
  Future<BatchPembayaran> bayarBatch(
    String id,
    String oleh, {
    MetodeBayar metode = MetodeBayar.tunai,
    String? referensi,
  });
  Future<List<PenyerahanTunai>> daftarSerahTunai({String? batchId});
  Future<PenyerahanTunai> laporSengketaTunai(
      String id, String alasan, String oleh);
  Future<List<Transaksi>> transaksiBatch(String id);
  Future<BatchPembayaran> putuskanTransaksiBatch(
    String batchId,
    String transaksiId, {
    required bool setujui,
    String? alasan,
    required String oleh,
  });
  Future<BatchPembayaran> gantiTransaksiBatch(
    String batchId,
    String transaksiLamaId, {
    String? transaksiBaruId,
    required String oleh,
  });
  Future<List<PenerimaanWargaBatch>> penerimaBatch(String batchId);
  Future<List<Transaksi>> kandidatBatch();
  Future<List<StatusKiriman>> daftarKiriman();
  Future<List<Transaksi>> daftarTransaksiMutu({int batas = 100});
  Future<void> laporTemuanMutu(String transaksiId, String alasan, String oleh);
  Future<List<LogAudit>> audit({int batas = 200});
  Future<TarifVersi> tetapkanTarif(
      {required int biayaTetap,
      required Map<int, int> perKg,
      required String oleh});
  Future<List<HargaAgregat>> laporanHarga();

  // --- Fase 3: Ekspor CSV & Backup / Restore ---
  Future<String> eksporCsv(JenisLaporan jenis);
  Future<BackupSnapshot> buatBackup(String oleh);
  Future<BackupRingkasan> pulihkanBackup(
    BackupSnapshot snapshot,
    String oleh, {
    String? pertahankanTokenSesi,
  });

  /// Mengambil byte foto bukti transaksi/konfirmasi dari server (`GET /media/<fotoId>`).
  Future<List<int>?> ambilMedia(String fotoId) async => null;

  // --- Manajemen Stok Gudang (Kartu Stok) ---
  Future<List<RingkasanStok>> daftarStok();
  Future<List<MutasiStok>> riwayatStok({String? barangId, int batas = 200});
  Future<RingkasanStok> catatMutasiStok({
    required String barangId,
    required JenisMutasiStok jenis,
    required double qty,
    required String keterangan,
    required String oleh,
  });
  Future<RingkasanStok> aturStokMinimum({
    required String barangId,
    required double stokMinimum,
    required String oleh,
  });
}
