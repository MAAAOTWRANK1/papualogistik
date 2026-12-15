// Model data PapuaLogistik Digital dengan parsing defensif (FormatException
// pada JSON rusak/tipe tidak cocok).

import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Batas maksimum ukuran file foto bukti lapangan (220 KB raw JPEG/PNG).
const batasUkuranFotoByte = 220 * 1024;

/// Koordinat GPS offline lapangan (opsional, graceful bila tidak ada sinyal).
class KoordinatGps {
  final double lat;
  final double lng;
  final double? akurasi;

  const KoordinatGps({
    required this.lat,
    required this.lng,
    this.akurasi,
  });

  /// Mengembalikan versi tersanitasi bila koordinat valid, atau `null` bila di luar rentang.
  KoordinatGps? sanitasi() {
    if (!lat.isFinite || !lng.isFinite) return null;
    if (lat < -90 || lat > 90 || lng < -180 || lng > 180) return null;
    final ak = (akurasi != null && akurasi!.isFinite && akurasi! >= 0)
        ? akurasi
        : null;
    return KoordinatGps(lat: lat, lng: lng, akurasi: ak);
  }

  Map<String, Object?> toJson() => {
        'lat': lat,
        'lng': lng,
        if (akurasi != null) 'akurasi': akurasi,
      };

  factory KoordinatGps.fromJson(Map<String, Object?> j) {
    final lat = _reqDouble(j, 'lat');
    final lng = _reqDouble(j, 'lng');
    final akRaw = j['akurasi'];
    final ak = akRaw is num ? akRaw.toDouble() : null;
    final k = KoordinatGps(lat: lat, lng: lng, akurasi: ak).sanitasi();
    if (k == null) {
      throw const FormatException('Koordinat GPS di luar rentang valid');
    }
    return k;
  }
}

/// Memvalidasi payload foto base64 (JPEG/PNG) agar ukurannya aman & bukan data rusak.
String? sanitasiFotoBase64(String? raw) {
  if (raw == null) return null;
  final bersih = raw.trim();
  if (bersih.isEmpty) return null;
  if (bersih.length > ((batasUkuranFotoByte * 4) ~/ 3) + 16) return null;
  try {
    final bytes = base64Decode(bersih);
    if (bytes.length < 4 || bytes.length > batasUkuranFotoByte) return null;
    final isJpeg = bytes[0] == 0xFF && bytes[1] == 0xD8;
    final isPng = bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47;
    if (!isJpeg && !isPng) return null;
    return bersih;
  } catch (_) {
    return null;
  }
}

/// Jenis barang: hasil bumi yang disetor warga, atau kebutuhan pokok
/// yang dikirim ke toko kampung.
enum JenisBarang { setor, pokok }

/// Jenis transaksi yang dicatat agen.
enum JenisTransaksi { setor, kirim }

/// Status transaksi di cloud.
enum StatusTransaksi { valid, dibatalkan }

String _reqStr(Map<String, Object?> j, String k) {
  final v = j[k];
  if (v is String) return v;
  throw FormatException('Field "$k" harus berupa string');
}

String? _optStr(Map<String, Object?> j, String k) {
  final v = j[k];
  if (v == null) return null;
  if (v is String) return v;
  throw FormatException('Field "$k" harus berupa string atau null');
}

int _reqInt(Map<String, Object?> j, String k) {
  final v = j[k];
  if (v is int) return v;
  if (v is num && v.isFinite && v == v.truncateToDouble()) return v.toInt();
  throw FormatException('Field "$k" harus berupa bilangan bulat');
}

double _reqDouble(Map<String, Object?> j, String k) {
  final v = j[k];
  if (v is num && v.isFinite) return v.toDouble();
  throw FormatException('Field "$k" harus berupa angka valid');
}

bool _reqBool(Map<String, Object?> j, String k) {
  final v = j[k];
  if (v is bool) return v;
  throw FormatException('Field "$k" harus berupa boolean');
}

List<Object?> _reqList(Map<String, Object?> j, String k) {
  final v = j[k];
  if (v is List) return v;
  throw FormatException('Field "$k" harus berupa daftar');
}

Map<String, Object?> _asMap(Object? v, String k) {
  if (v is Map) return v.cast<String, Object?>();
  throw FormatException('Field "$k" harus berupa objek');
}

T _enum<T extends Enum>(List<T> values, Object? raw, String field) {
  if (raw is! String) {
    throw FormatException('Field "$field" harus berupa string enum');
  }
  for (final e in values) {
    if (e.name == raw) return e;
  }
  throw FormatException('Nilai "$raw" tidak dikenal untuk field "$field"');
}

DateTime _dt(Map<String, Object?> j, String k) {
  final s = _reqStr(j, k);
  final d = DateTime.tryParse(s);
  if (d == null) throw FormatException('Format tanggal "$k" tidak valid');
  return d;
}

DateTime? _dtn(Map<String, Object?> j, String k) {
  final s = _optStr(j, k);
  if (s == null) return null;
  final d = DateTime.tryParse(s);
  if (d == null) throw FormatException('Format tanggal "$k" tidak valid');
  return d;
}

bool _optBool(Map<String, Object?> j, String k, {bool defaultValue = true}) {
  final v = j[k];
  if (v == null) return defaultValue;
  if (v is bool) return v;
  throw FormatException('Field "$k" harus berupa boolean');
}

class Kampung {
  final String id;
  final String nama;
  final String distrik;

  /// Zona tarif 1 (dekat hub) sampai 3 (paling sulit dijangkau).
  final int zona;

  /// Status aktif untuk transaksi baru (non-aktif tetap terbaca untuk riwayat).
  final bool aktif;

  const Kampung(this.id, this.nama, this.distrik, this.zona,
      {this.aktif = true});

  Kampung copyWith({String? nama, String? distrik, int? zona, bool? aktif}) =>
      Kampung(
        id,
        nama ?? this.nama,
        distrik ?? this.distrik,
        zona ?? this.zona,
        aktif: aktif ?? this.aktif,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'nama': nama,
        'distrik': distrik,
        'zona': zona,
        'aktif': aktif,
      };
  factory Kampung.fromJson(Map<String, Object?> j) => Kampung(
        _reqStr(j, 'id'),
        _reqStr(j, 'nama'),
        _reqStr(j, 'distrik'),
        _reqInt(j, 'zona'),
        aktif: _optBool(j, 'aktif'),
      );
}

class Barang {
  final String id;
  final String nama;
  final String satuan;
  final double kgPerSatuan;

  /// Harga per satuan (rupiah). Untuk setor: harga beli dari warga.
  /// Untuk pokok: harga jual ke toko kampung.
  final int harga;
  final JenisBarang jenis;

  /// Status aktif untuk transaksi baru (non-aktif tetap terbaca untuk riwayat).
  final bool aktif;

  /// Batas minimum saldo stok gudang (peringatan menipis bila saldo <= stokMinimum).
  final double stokMinimum;

  const Barang(this.id, this.nama, this.satuan, this.kgPerSatuan, this.harga,
      this.jenis,
      {this.aktif = true, this.stokMinimum = 0});

  Barang copyWith({
    String? nama,
    String? satuan,
    double? kgPerSatuan,
    int? harga,
    JenisBarang? jenis,
    bool? aktif,
    double? stokMinimum,
  }) =>
      Barang(
        id,
        nama ?? this.nama,
        satuan ?? this.satuan,
        kgPerSatuan ?? this.kgPerSatuan,
        harga ?? this.harga,
        jenis ?? this.jenis,
        aktif: aktif ?? this.aktif,
        stokMinimum: stokMinimum ?? this.stokMinimum,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'nama': nama,
        'satuan': satuan,
        'kgPerSatuan': kgPerSatuan,
        'harga': harga,
        'jenis': jenis.name,
        'aktif': aktif,
        if (stokMinimum > 0) 'stokMinimum': stokMinimum,
      };
  factory Barang.fromJson(Map<String, Object?> j) {
    final minRaw = j['stokMinimum'];
    return Barang(
      _reqStr(j, 'id'),
      _reqStr(j, 'nama'),
      _reqStr(j, 'satuan'),
      _reqDouble(j, 'kgPerSatuan'),
      _reqInt(j, 'harga'),
      _enum(JenisBarang.values, j['jenis'], 'jenis'),
      aktif: _optBool(j, 'aktif'),
      stokMinimum: (minRaw is num && minRaw.isFinite && minRaw >= 0)
          ? minRaw.toDouble()
          : 0,
    );
  }
}

class Agen {
  final String id;
  final String nama;
  final List<String> kampungIds;

  /// Jika false, agen tidak dapat login/sinkron dan sesi lamanya dicabut.
  final bool aktif;

  const Agen(this.id, this.nama, this.kampungIds, {this.aktif = true});

  Agen copyWith({String? nama, List<String>? kampungIds, bool? aktif}) => Agen(
        id,
        nama ?? this.nama,
        kampungIds ?? this.kampungIds,
        aktif: aktif ?? this.aktif,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'nama': nama,
        'kampungIds': kampungIds,
        'aktif': aktif,
      };
  factory Agen.fromJson(Map<String, Object?> j) => Agen(
        _reqStr(j, 'id'),
        _reqStr(j, 'nama'),
        _reqList(j, 'kampungIds').map((e) {
          if (e is String) return e;
          throw const FormatException('Item kampungIds harus string');
        }).toList(),
        aktif: _optBool(j, 'aktif'),
      );
}

class Toko {
  final String id;
  final String nama;
  final String kampungId;

  /// Jika false, toko tidak dapat login/sinkron dan sesi lamanya dicabut.
  final bool aktif;

  const Toko(this.id, this.nama, this.kampungId, {this.aktif = true});

  Toko copyWith({String? nama, String? kampungId, bool? aktif}) => Toko(
        id,
        nama ?? this.nama,
        kampungId ?? this.kampungId,
        aktif: aktif ?? this.aktif,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'nama': nama,
        'kampungId': kampungId,
        'aktif': aktif,
      };
  factory Toko.fromJson(Map<String, Object?> j) => Toko(
        _reqStr(j, 'id'),
        _reqStr(j, 'nama'),
        _reqStr(j, 'kampungId'),
        aktif: _optBool(j, 'aktif'),
      );
}

class Warga {
  final String id;
  final String nama;
  final String kampungId;

  /// Nomor HP opsional.
  final String? hp;
  final String agenId;
  final DateTime dibuat;

  /// Kode komitmen privasi publik (tanpa data KTP/nama/HP) untuk verifikasi
  /// keaslian identitas tanpa membuka data pribadi warga.
  final String? komitmenPrivasi;

  const Warga({
    required this.id,
    required this.nama,
    required this.kampungId,
    required this.agenId,
    required this.dibuat,
    this.hp,
    this.komitmenPrivasi,
  });

  Map<String, Object?> toJson() => {
        'id': id,
        'nama': nama,
        'kampungId': kampungId,
        'hp': hp,
        'agenId': agenId,
        'dibuat': dibuat.toIso8601String(),
        if (komitmenPrivasi != null) 'komitmenPrivasi': komitmenPrivasi,
      };
  factory Warga.fromJson(Map<String, Object?> j) => Warga(
        id: _reqStr(j, 'id'),
        nama: _reqStr(j, 'nama'),
        kampungId: _reqStr(j, 'kampungId'),
        hp: _optStr(j, 'hp'),
        agenId: _reqStr(j, 'agenId'),
        dibuat: _dt(j, 'dibuat'),
        komitmenPrivasi: _optStr(j, 'komitmenPrivasi'),
      );
}

class ItemTransaksi {
  final String barangId;
  final double qty;

  /// Harga per satuan saat transaksi dicatat (diverifikasi ulang oleh cloud).
  final int harga;
  const ItemTransaksi(this.barangId, this.qty, this.harga);

  int get nilai => (qty * harga).round();

  Map<String, Object?> toJson() =>
      {'barangId': barangId, 'qty': qty, 'harga': harga};
  factory ItemTransaksi.fromJson(Map<String, Object?> j) => ItemTransaksi(
      _reqStr(j, 'barangId'), _reqDouble(j, 'qty'), _reqInt(j, 'harga'));
}

class Transaksi {
  /// ID unik dari perangkat: kode agen + nomor urut + waktu + acak.
  final String id;
  final JenisTransaksi jenis;
  final String agenId;
  final String kampungId;
  final String? wargaId;
  final String? tokoId;
  final List<ItemTransaksi> items;
  final int tarifVersi;
  final int tarif;
  final DateTime dibuat;

  /// Diisi cloud saat transaksi diterima (menjadi resmi).
  final DateTime? diterimaCloud;
  final StatusTransaksi status;
  final String? batchId;
  final DateTime? dibayar;

  /// Bukti fisik lapangan opsional: koordinat GPS offline & referensi/payload foto kompresi.
  final KoordinatGps? gps;
  final String? fotoId;
  final String? fotoBase64;

  const Transaksi({
    required this.id,
    required this.jenis,
    required this.agenId,
    required this.kampungId,
    required this.items,
    required this.tarifVersi,
    required this.tarif,
    required this.dibuat,
    this.wargaId,
    this.tokoId,
    this.diterimaCloud,
    this.status = StatusTransaksi.valid,
    this.batchId,
    this.dibayar,
    this.gps,
    this.fotoId,
    this.fotoBase64,
  });

  int get nilaiBarang => items.fold(0, (s, i) => s + i.nilai);

  /// Setor: nilai yang dibayarkan ke warga (nilai barang dikurangi tarif angkut).
  /// Kirim: tagihan ke toko (nilai barang ditambah tarif angkut).
  int get total => jenis == JenisTransaksi.setor
      ? nilaiBarang - tarif
      : nilaiBarang + tarif;

  /// Isi QR pada label kiriman.
  String get kodeQr => 'PLG|${jenis.name}|$id|${tokoId ?? wargaId}';

  Transaksi copyWith({
    DateTime? diterimaCloud,
    StatusTransaksi? status,
    String? batchId,
    DateTime? dibayar,
    KoordinatGps? gps,
    String? fotoId,
    String? fotoBase64,
    bool hapusBatchId = false,
  }) =>
      Transaksi(
        id: id,
        jenis: jenis,
        agenId: agenId,
        kampungId: kampungId,
        wargaId: wargaId,
        tokoId: tokoId,
        items: items,
        tarifVersi: tarifVersi,
        tarif: tarif,
        dibuat: dibuat,
        diterimaCloud: diterimaCloud ?? this.diterimaCloud,
        status: status ?? this.status,
        batchId: hapusBatchId ? null : (batchId ?? this.batchId),
        dibayar: dibayar ?? this.dibayar,
        gps: gps ?? this.gps,
        fotoId: fotoId ?? this.fotoId,
        fotoBase64: fotoBase64 ?? this.fotoBase64,
      );

  /// Versi bersih untuk disimpan cloud (mengabaikan field milik server dari klien
  /// dan membuang blob base64 setelah disimpan di folder `data/media/`).
  Transaksi sanitasiMasukCloud(DateTime diterimaPada, {String? fotoTersimpan}) =>
      Transaksi(
        id: id,
        jenis: jenis,
        agenId: agenId,
        kampungId: kampungId,
        wargaId: jenis == JenisTransaksi.setor ? wargaId : null,
        tokoId: jenis == JenisTransaksi.kirim ? tokoId : null,
        items: items,
        tarifVersi: tarifVersi,
        tarif: tarif,
        dibuat: dibuat,
        diterimaCloud: diterimaPada,
        status: StatusTransaksi.valid,
        batchId: null,
        dibayar: null,
        gps: gps?.sanitasi(),
        fotoId: fotoTersimpan ?? fotoId,
        fotoBase64: null,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'jenis': jenis.name,
        'agenId': agenId,
        'kampungId': kampungId,
        'wargaId': wargaId,
        'tokoId': tokoId,
        'items': items.map((e) => e.toJson()).toList(),
        'tarifVersi': tarifVersi,
        'tarif': tarif,
        'dibuat': dibuat.toIso8601String(),
        'diterimaCloud': diterimaCloud?.toIso8601String(),
        'status': status.name,
        'batchId': batchId,
        'dibayar': dibayar?.toIso8601String(),
        if (gps != null) 'gps': gps!.toJson(),
        if (fotoId != null) 'fotoId': fotoId,
        if (fotoBase64 != null) 'fotoBase64': fotoBase64,
      };
  factory Transaksi.fromJson(Map<String, Object?> j) {
    KoordinatGps? gps;
    if (j['gps'] is Map) {
      try {
        gps = KoordinatGps.fromJson((j['gps'] as Map).cast<String, Object?>());
      } catch (_) {
        gps = null;
      }
    }
    return Transaksi(
      id: _reqStr(j, 'id'),
      jenis: _enum(JenisTransaksi.values, j['jenis'], 'jenis'),
      agenId: _reqStr(j, 'agenId'),
      kampungId: _reqStr(j, 'kampungId'),
      wargaId: _optStr(j, 'wargaId'),
      tokoId: _optStr(j, 'tokoId'),
      items: _reqList(j, 'items')
          .map((e) => ItemTransaksi.fromJson(_asMap(e, 'items[]')))
          .toList(),
      tarifVersi: _reqInt(j, 'tarifVersi'),
      tarif: _reqInt(j, 'tarif'),
      dibuat: _dt(j, 'dibuat'),
      diterimaCloud: _dtn(j, 'diterimaCloud'),
      status: j['status'] == null
          ? StatusTransaksi.valid
          : _enum(StatusTransaksi.values, j['status'], 'status'),
      batchId: _optStr(j, 'batchId'),
      dibayar: _dtn(j, 'dibayar'),
      gps: gps,
      fotoId: _optStr(j, 'fotoId'),
      fotoBase64: _optStr(j, 'fotoBase64'),
    );
  }
}

/// Alasan barang tidak memenuhi standar.
const alasanTidakStandar = [
  'Jumlah kurang',
  'Barang rusak',
  'Kemasan basah',
  'Salah barang',
];

class Konfirmasi {
  final String id;
  final String kirimanId;
  final String tokoId;
  final bool sesuaiStandar;
  final List<String> alasan;
  final DateTime dipindai;
  final KoordinatGps? gps;
  final String? fotoId;
  final String? fotoBase64;

  const Konfirmasi({
    required this.id,
    required this.kirimanId,
    required this.tokoId,
    required this.sesuaiStandar,
    required this.dipindai,
    this.alasan = const [],
    this.gps,
    this.fotoId,
    this.fotoBase64,
  });

  Konfirmasi sanitasiMasukCloud({String? fotoTersimpan}) => Konfirmasi(
        id: id,
        kirimanId: kirimanId,
        tokoId: tokoId,
        sesuaiStandar: sesuaiStandar,
        alasan: alasan,
        dipindai: dipindai,
        gps: gps?.sanitasi(),
        fotoId: fotoTersimpan ?? fotoId,
        fotoBase64: null,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'kirimanId': kirimanId,
        'tokoId': tokoId,
        'sesuaiStandar': sesuaiStandar,
        'alasan': alasan,
        'dipindai': dipindai.toIso8601String(),
        if (gps != null) 'gps': gps!.toJson(),
        if (fotoId != null) 'fotoId': fotoId,
        if (fotoBase64 != null) 'fotoBase64': fotoBase64,
      };
  factory Konfirmasi.fromJson(Map<String, Object?> j) {
    KoordinatGps? gps;
    if (j['gps'] is Map) {
      try {
        gps = KoordinatGps.fromJson((j['gps'] as Map).cast<String, Object?>());
      } catch (_) {
        gps = null;
      }
    }
    return Konfirmasi(
      id: _reqStr(j, 'id'),
      kirimanId: _reqStr(j, 'kirimanId'),
      tokoId: _reqStr(j, 'tokoId'),
      sesuaiStandar: _reqBool(j, 'sesuaiStandar'),
      alasan: (j['alasan'] as List? ?? const []).map((e) {
        if (e is String) return e;
        throw const FormatException('Item alasan harus string');
      }).toList(),
      dipindai: _dt(j, 'dipindai'),
      gps: gps,
      fotoId: _optStr(j, 'fotoId'),
      fotoBase64: _optStr(j, 'fotoBase64'),
    );
  }
}

/// Koreksi atas transaksi yang sudah tersinkron.
class Pembatalan {
  final String id;
  final String transaksiId;
  final String alasan;
  final String olehAgen;
  final DateTime dibuat;

  const Pembatalan({
    required this.id,
    required this.transaksiId,
    required this.alasan,
    required this.olehAgen,
    required this.dibuat,
  });

  Map<String, Object?> toJson() => {
        'id': id,
        'transaksiId': transaksiId,
        'alasan': alasan,
        'olehAgen': olehAgen,
        'dibuat': dibuat.toIso8601String(),
      };
  factory Pembatalan.fromJson(Map<String, Object?> j) => Pembatalan(
        id: _reqStr(j, 'id'),
        transaksiId: _reqStr(j, 'transaksiId'),
        alasan: _reqStr(j, 'alasan'),
        olehAgen: _reqStr(j, 'olehAgen'),
        dibuat: _dt(j, 'dibuat'),
      );
}

enum StatusBatch { menunggu, disetujui, dibayar, ditolak }

/// Status verifikasi tiap transaksi di dalam satu [BatchPembayaran].
enum StatusTxBatch { menunggu, disetujui, ditolak }

/// Jalur pencairan pembayaran dari koperasi ke warga.
enum MetodeBayar { tunai, rekening }

/// Status penyerahan uang tunai dari Agen ke Warga (untuk pembayaran metode `tunai`).
enum StatusSerahTunai { menungguAgen, diserahkan, sengketa }

/// Ringkasan nominal uang yang diterima setiap warga pada suatu batch pembayaran.
class PenerimaanWargaBatch {
  final String wargaId;
  final String namaWarga;
  final String kampung;
  final String? hp;
  final int jumlahTransaksi;
  final int nilaiBruto;
  final int potonganTarif;
  final int totalDiterima;
  final List<String> transaksiIds;

  const PenerimaanWargaBatch({
    required this.wargaId,
    required this.namaWarga,
    required this.kampung,
    this.hp,
    required this.jumlahTransaksi,
    required this.nilaiBruto,
    required this.potonganTarif,
    required this.totalDiterima,
    required this.transaksiIds,
  });

  Map<String, Object?> toJson() => {
        'wargaId': wargaId,
        'namaWarga': namaWarga,
        'kampung': kampung,
        if (hp != null) 'hp': hp,
        'jumlahTransaksi': jumlahTransaksi,
        'nilaiBruto': nilaiBruto,
        'potonganTarif': potonganTarif,
        'totalDiterima': totalDiterima,
        'transaksiIds': transaksiIds,
      };

  factory PenerimaanWargaBatch.fromJson(Map<String, Object?> j) =>
      PenerimaanWargaBatch(
        wargaId: _reqStr(j, 'wargaId'),
        namaWarga: _reqStr(j, 'namaWarga'),
        kampung: _optStr(j, 'kampung') ?? '-',
        hp: _optStr(j, 'hp'),
        jumlahTransaksi: _reqInt(j, 'jumlahTransaksi'),
        nilaiBruto: _reqInt(j, 'nilaiBruto'),
        potonganTarif: _reqInt(j, 'potonganTarif'),
        totalDiterima: _reqInt(j, 'totalDiterima'),
        transaksiIds: _reqList(j, 'transaksiIds').map((e) => '$e').toList(),
      );
}

class BatchPembayaran {
  final String id;
  final DateTime tanggal;
  final List<String> transaksiIds;
  final int total;
  final StatusBatch status;
  final String? penyetuju;
  final DateTime? dibayar;
  final String? alasanTolak;
  final MetodeBayar metodeBayar;
  final String? referensiBayar;

  /// Peta `wargaId -> kodeKlaim 6 digit` (hanya untuk tampilan Keuangan/Manajer saat pencairan tunai).
  final Map<String, String> kodeKlaimWarga;

  /// Keputusan per transaksi di dalam batch (`txId -> StatusTxBatch`).
  final Map<String, StatusTxBatch> statusTx;

  /// Alasan penolakan per transaksi (`txId -> alasan`).
  final Map<String, String> alasanTolakTx;

  const BatchPembayaran({
    required this.id,
    required this.tanggal,
    required this.transaksiIds,
    required this.total,
    this.status = StatusBatch.menunggu,
    this.penyetuju,
    this.dibayar,
    this.alasanTolak,
    this.metodeBayar = MetodeBayar.tunai,
    this.referensiBayar,
    this.kodeKlaimWarga = const {},
    this.statusTx = const {},
    this.alasanTolakTx = const {},
  });

  StatusTxBatch statusUntukTx(String txId) =>
      statusTx[txId] ?? StatusTxBatch.menunggu;

  BatchPembayaran copyWith({
    List<String>? transaksiIds,
    int? total,
    StatusBatch? status,
    String? penyetuju,
    DateTime? dibayar,
    String? alasanTolak,
    MetodeBayar? metodeBayar,
    String? referensiBayar,
    Map<String, String>? kodeKlaimWarga,
    Map<String, StatusTxBatch>? statusTx,
    Map<String, String>? alasanTolakTx,
  }) =>
      BatchPembayaran(
        id: id,
        tanggal: tanggal,
        transaksiIds: transaksiIds ?? this.transaksiIds,
        total: total ?? this.total,
        status: status ?? this.status,
        penyetuju: penyetuju ?? this.penyetuju,
        dibayar: dibayar ?? this.dibayar,
        alasanTolak: alasanTolak ?? this.alasanTolak,
        metodeBayar: metodeBayar ?? this.metodeBayar,
        referensiBayar: referensiBayar ?? this.referensiBayar,
        kodeKlaimWarga: kodeKlaimWarga ?? this.kodeKlaimWarga,
        statusTx: statusTx ?? this.statusTx,
        alasanTolakTx: alasanTolakTx ?? this.alasanTolakTx,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'tanggal': tanggal.toIso8601String(),
        'transaksiIds': transaksiIds,
        'total': total,
        'status': status.name,
        'penyetuju': penyetuju,
        'dibayar': dibayar?.toIso8601String(),
        if (alasanTolak != null) 'alasanTolak': alasanTolak,
        'metodeBayar': metodeBayar.name,
        if (referensiBayar != null) 'referensiBayar': referensiBayar,
        if (kodeKlaimWarga.isNotEmpty) 'kodeKlaimWarga': kodeKlaimWarga,
        if (statusTx.isNotEmpty)
          'statusTx': statusTx.map((k, v) => MapEntry(k, v.name)),
        if (alasanTolakTx.isNotEmpty) 'alasanTolakTx': alasanTolakTx,
      };
  factory BatchPembayaran.fromJson(Map<String, Object?> j) {
    final rawKode = j['kodeKlaimWarga'];
    final kodeMap = <String, String>{};
    if (rawKode is Map) {
      for (final e in rawKode.entries) {
        if (e.value is String) kodeMap['${e.key}'] = e.value as String;
      }
    }
    final rawStatusTx = j['statusTx'];
    final statusTxMap = <String, StatusTxBatch>{};
    if (rawStatusTx is Map) {
      for (final e in rawStatusTx.entries) {
        statusTxMap['${e.key}'] = _enum(
          StatusTxBatch.values,
          e.value,
          'statusTx',
        );
      }
    }
    final rawAlasanTx = j['alasanTolakTx'];
    final alasanTxMap = <String, String>{};
    if (rawAlasanTx is Map) {
      for (final e in rawAlasanTx.entries) {
        if (e.value is String) alasanTxMap['${e.key}'] = e.value as String;
      }
    }
    return BatchPembayaran(
      id: _reqStr(j, 'id'),
      tanggal: _dt(j, 'tanggal'),
      transaksiIds: _reqList(j, 'transaksiIds').map((e) {
        if (e is String) return e;
        throw const FormatException('Item transaksiIds harus string');
      }).toList(),
      total: _reqInt(j, 'total'),
      status: _enum(StatusBatch.values, j['status'], 'status'),
      penyetuju: _optStr(j, 'penyetuju'),
      dibayar: _dtn(j, 'dibayar'),
      alasanTolak: _optStr(j, 'alasanTolak'),
      metodeBayar: j['metodeBayar'] == null
          ? MetodeBayar.tunai
          : _enum(MetodeBayar.values, j['metodeBayar'], 'metodeBayar'),
      referensiBayar: _optStr(j, 'referensiBayar'),
      kodeKlaimWarga: kodeMap,
      statusTx: statusTxMap,
      alasanTolakTx: alasanTxMap,
    );
  }
}

/// Tugas serah terima uang tunai dari Agen kepada Warga (untuk batch metode `tunai`).
/// Dilengkapi verifikasi hash kode klaim 6-digit warga (offline-safe) + foto + GPS.
class PenyerahanTunai {
  final String id;
  final String batchId;
  final String agenId;
  final String wargaId;
  final String namaWarga;
  final String? hpWarga;
  final List<String> transaksiIds;
  final int nominal;
  final StatusSerahTunai status;

  /// SHA-256 dari `plg-tunai:<id>:<kode6Digit>`: Agen tidak bisa melihat kode asli,
  /// tetapi dapat memverifikasi kode yang dibacakan warga secara 100% offline.
  final String kodeHash;
  final DateTime dibuat;
  final DateTime? diserahkanPada;
  final KoordinatGps? gps;
  final String? fotoId;
  final String? fotoBase64;
  final bool terverifikasiKode;
  final String? catatan;

  const PenyerahanTunai({
    required this.id,
    required this.batchId,
    required this.agenId,
    required this.wargaId,
    required this.namaWarga,
    this.hpWarga,
    required this.transaksiIds,
    required this.nominal,
    this.status = StatusSerahTunai.menungguAgen,
    required this.kodeHash,
    required this.dibuat,
    this.diserahkanPada,
    this.gps,
    this.fotoId,
    this.fotoBase64,
    this.terverifikasiKode = false,
    this.catatan,
  });

  static String hashKode(String id, String kode) =>
      sha256.convert(utf8.encode('plg-tunai:$id:${kode.trim()}')).toString();

  bool cekKode(String kode) =>
      kode.trim().isNotEmpty && hashKode(id, kode) == kodeHash;

  PenyerahanTunai copyWith({
    StatusSerahTunai? status,
    DateTime? diserahkanPada,
    KoordinatGps? gps,
    String? fotoId,
    String? fotoBase64,
    bool? terverifikasiKode,
    String? catatan,
  }) =>
      PenyerahanTunai(
        id: id,
        batchId: batchId,
        agenId: agenId,
        wargaId: wargaId,
        namaWarga: namaWarga,
        hpWarga: hpWarga,
        transaksiIds: transaksiIds,
        nominal: nominal,
        status: status ?? this.status,
        kodeHash: kodeHash,
        dibuat: dibuat,
        diserahkanPada: diserahkanPada ?? this.diserahkanPada,
        gps: gps ?? this.gps,
        fotoId: fotoId ?? this.fotoId,
        fotoBase64: fotoBase64 ?? this.fotoBase64,
        terverifikasiKode: terverifikasiKode ?? this.terverifikasiKode,
        catatan: catatan ?? this.catatan,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'batchId': batchId,
        'agenId': agenId,
        'wargaId': wargaId,
        'namaWarga': namaWarga,
        if (hpWarga != null) 'hpWarga': hpWarga,
        'transaksiIds': transaksiIds,
        'nominal': nominal,
        'status': status.name,
        'kodeHash': kodeHash,
        'dibuat': dibuat.toIso8601String(),
        if (diserahkanPada != null)
          'diserahkanPada': diserahkanPada!.toIso8601String(),
        if (gps != null) 'gps': gps!.toJson(),
        if (fotoId != null) 'fotoId': fotoId,
        if (fotoBase64 != null) 'fotoBase64': fotoBase64,
        'terverifikasiKode': terverifikasiKode,
        if (catatan != null) 'catatan': catatan,
      };

  factory PenyerahanTunai.fromJson(Map<String, Object?> j) {
    KoordinatGps? gps;
    if (j['gps'] is Map) {
      try {
        gps = KoordinatGps.fromJson((j['gps'] as Map).cast<String, Object?>());
      } catch (_) {}
    }
    return PenyerahanTunai(
      id: _reqStr(j, 'id'),
      batchId: _reqStr(j, 'batchId'),
      agenId: _reqStr(j, 'agenId'),
      wargaId: _reqStr(j, 'wargaId'),
      namaWarga: _reqStr(j, 'namaWarga'),
      hpWarga: _optStr(j, 'hpWarga'),
      transaksiIds: _reqList(j, 'transaksiIds').map((e) => '$e').toList(),
      nominal: _reqInt(j, 'nominal'),
      status: _enum(StatusSerahTunai.values, j['status'], 'status'),
      kodeHash: _reqStr(j, 'kodeHash'),
      dibuat: _dt(j, 'dibuat'),
      diserahkanPada: _dtn(j, 'diserahkanPada'),
      gps: gps,
      fotoId: _optStr(j, 'fotoId'),
      fotoBase64: _optStr(j, 'fotoBase64'),
      terverifikasiKode: j['terverifikasiKode'] == true,
      catatan: _optStr(j, 'catatan'),
    );
  }
}

/// Payload sinkronisasi agen saat menyerahkan uang tunai kepada warga.
class KonfirmasiSerahTunai {
  final String id;
  final String agenId;
  final DateTime diserahkanPada;
  final String kodeKonfirmasi;
  final KoordinatGps? gps;
  final String? fotoBase64;
  final String? catatan;

  const KonfirmasiSerahTunai({
    required this.id,
    required this.agenId,
    required this.diserahkanPada,
    required this.kodeKonfirmasi,
    this.gps,
    this.fotoBase64,
    this.catatan,
  });

  Map<String, Object?> toJson() => {
        'id': id,
        'agenId': agenId,
        'diserahkanPada': diserahkanPada.toIso8601String(),
        'kodeKonfirmasi': kodeKonfirmasi,
        if (gps != null) 'gps': gps!.toJson(),
        if (fotoBase64 != null) 'fotoBase64': fotoBase64,
        if (catatan != null) 'catatan': catatan,
      };

  factory KonfirmasiSerahTunai.fromJson(Map<String, Object?> j) {
    KoordinatGps? gps;
    if (j['gps'] is Map) {
      try {
        gps = KoordinatGps.fromJson((j['gps'] as Map).cast<String, Object?>());
      } catch (_) {}
    }
    return KonfirmasiSerahTunai(
      id: _reqStr(j, 'id'),
      agenId: _reqStr(j, 'agenId'),
      diserahkanPada: _dt(j, 'diserahkanPada'),
      kodeKonfirmasi: _optStr(j, 'kodeKonfirmasi') ?? '',
      gps: gps,
      fotoBase64: _optStr(j, 'fotoBase64'),
      catatan: _optStr(j, 'catatan'),
    );
  }
}

/// Log audit: hanya bisa ditambah.
class LogAudit {
  final DateTime waktu;
  final String siapa;
  final String aksi;
  final String detail;
  final String? perangkat;

  const LogAudit(this.waktu, this.siapa, this.aksi, this.detail,
      [this.perangkat]);

  Map<String, Object?> toJson() => {
        'waktu': waktu.toIso8601String(),
        'siapa': siapa,
        'aksi': aksi,
        'detail': detail,
        'perangkat': perangkat,
      };
  factory LogAudit.fromJson(Map<String, Object?> j) => LogAudit(
      _dt(j, 'waktu'),
      _reqStr(j, 'siapa'),
      _reqStr(j, 'aksi'),
      _reqStr(j, 'detail'),
      _optStr(j, 'perangkat'));
}

/// Satu catatan dalam antrean kirim (outbox) perangkat.
class CatatanSinkron {
  final String id;
  final String tipe;
  final Map<String, Object?> data;
  const CatatanSinkron(this.id, this.tipe, this.data);

  Map<String, Object?> toJson() => {'id': id, 'tipe': tipe, 'data': data};
  factory CatatanSinkron.fromJson(Map<String, Object?> j) => CatatanSinkron(
      _reqStr(j, 'id'), _reqStr(j, 'tipe'), _asMap(j['data'], 'data'));
}

/// Jenis mutasi kartu stok gudang koperasi.
enum JenisMutasiStok { masuk, keluar, penyesuaian }

/// Satu entri kartu stok (pergerakan barang di gudang koperasi).
class MutasiStok {
  final String id;
  final String barangId;
  final JenisMutasiStok jenis;
  final double qty;
  final double saldoSetelah;
  final String keterangan;
  final String oleh;
  final DateTime waktu;
  final String? referensiId;

  const MutasiStok({
    required this.id,
    required this.barangId,
    required this.jenis,
    required this.qty,
    required this.saldoSetelah,
    required this.keterangan,
    required this.oleh,
    required this.waktu,
    this.referensiId,
  });

  Map<String, Object?> toJson() => {
        'id': id,
        'barangId': barangId,
        'jenis': jenis.name,
        'qty': qty,
        'saldoSetelah': saldoSetelah,
        'keterangan': keterangan,
        'oleh': oleh,
        'waktu': waktu.toIso8601String(),
        if (referensiId != null) 'referensiId': referensiId,
      };

  factory MutasiStok.fromJson(Map<String, Object?> j) => MutasiStok(
        id: _reqStr(j, 'id'),
        barangId: _reqStr(j, 'barangId'),
        jenis: _enum(JenisMutasiStok.values, j['jenis'], 'jenis'),
        qty: _reqDouble(j, 'qty'),
        saldoSetelah: _reqDouble(j, 'saldoSetelah'),
        keterangan: _reqStr(j, 'keterangan'),
        oleh: _reqStr(j, 'oleh'),
        waktu: _dt(j, 'waktu'),
        referensiId: _optStr(j, 'referensiId'),
      );
}

/// Ringkasan saldo stok gudang terkini per barang.
class RingkasanStok {
  final Barang barang;
  final double saldo;

  const RingkasanStok({required this.barang, required this.saldo});

  bool get habis => saldo <= 0;
  bool get menipis => barang.stokMinimum > 0 && saldo <= barang.stokMinimum;

  Map<String, Object?> toJson() => {
        'barang': barang.toJson(),
        'saldo': saldo,
      };

  factory RingkasanStok.fromJson(Map<String, Object?> j) => RingkasanStok(
        barang: Barang.fromJson(_asMap(j['barang'], 'barang')),
        saldo: _reqDouble(j, 'saldo'),
      );
}
