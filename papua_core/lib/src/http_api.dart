import 'dart:convert';

import 'package:http/http.dart' as http;

import 'api.dart';
import 'auth.dart';
import 'ekspor.dart';
import 'estafet.dart';
import 'models.dart';
import 'tarif.dart';

/// Klien HTTP untuk server cloud atau hub (`server/`).
/// Mengirim token sesi perangkat (`Authorization: Bearer <token>`) dan
/// `X-Perangkat-Id` pada setiap request terproteksi.
class HttpCloudApi implements CloudApi {
  final Uri dasar;
  final String? kunci;
  String? tokenSesi;
  String? perangkatId;
  final http.Client _c;
  final bool _milikSendiri;
  final Duration batasWaktu;
  final String versiAplikasi;

  HttpCloudApi(
    String url, {
    this.kunci,
    this.tokenSesi,
    this.perangkatId,
    http.Client? client,
    this.batasWaktu = const Duration(seconds: 20),
    this.versiAplikasi = versiAplikasiDefault,
  })  : dasar = Uri.parse(url.endsWith('/') ? url : '$url/'),
        _c = client ?? http.Client(),
        _milikSendiri = client == null;

  /// Membuat tampilan klien yang berbagi socket HTTP tetapi memakai sesi perangkat tertentu.
  HttpCloudApi denganSesi(String? token, String? idPerangkat) => HttpCloudApi(
        dasar.toString(),
        kunci: kunci,
        tokenSesi: token,
        perangkatId: idPerangkat,
        client: _c,
        batasWaktu: batasWaktu,
        versiAplikasi: versiAplikasi,
      );

  void aturSesi({String? token, String? idPerangkat}) {
    tokenSesi = token;
    perangkatId = idPerangkat;
  }

  void close() {
    if (_milikSendiri) _c.close();
  }

  Map<String, String> get _header => {
        'content-type': 'application/json',
        'x-app-version': versiAplikasi,
        if (kunci != null && kunci!.isNotEmpty) 'x-api-key': kunci!,
        if (tokenSesi != null && tokenSesi!.isNotEmpty)
          'authorization': 'Bearer $tokenSesi'
        else if (kunci != null && kunci!.isNotEmpty)
          'authorization': 'Bearer $kunci',
        if (perangkatId != null && perangkatId!.isNotEmpty)
          'x-perangkat-id': perangkatId!,
      };

  Future<Object?> _kirim(String metode, String path, [Object? body]) async {
    final uri = dasar.resolve(path);
    final http.Response r;
    try {
      switch (metode) {
        case 'GET':
          r = await _c.get(uri, headers: _header).timeout(batasWaktu);
        case 'PUT':
          r = await _c
              .put(uri, headers: _header, body: jsonEncode(body ?? {}))
              .timeout(batasWaktu);
        default:
          r = await _c
              .post(uri, headers: _header, body: jsonEncode(body ?? {}))
              .timeout(batasWaktu);
      }
    } catch (e) {
      throw ApiException('Tidak bisa menghubungi server ($uri): $e');
    }
    final isi = r.body.isEmpty ? null : jsonDecode(utf8.decode(r.bodyBytes));
    if (r.statusCode >= 400) {
      final pesan = isi is Map ? isi['galat'] : null;
      throw ApiException(
        '${pesan ?? 'Server menjawab ${r.statusCode}'}',
        statusCode: r.statusCode,
      );
    }
    return isi;
  }

  Future<String> _kirimTeks(String path) async {
    final uri = dasar.resolve(path);
    final http.Response r;
    try {
      r = await _c.get(uri, headers: _header).timeout(batasWaktu);
    } catch (e) {
      throw ApiException('Tidak bisa menghubungi server ($uri): $e');
    }
    final teks = utf8.decode(r.bodyBytes);
    if (r.statusCode >= 400) {
      String? pesan;
      try {
        final decoded = jsonDecode(teks);
        if (decoded is Map && decoded['galat'] != null) {
          pesan = '${decoded['galat']}';
        }
      } catch (_) {}
      throw ApiException(
        pesan ?? 'Server menjawab ${r.statusCode}',
        statusCode: r.statusCode,
      );
    }
    return teks;
  }

  Map<String, Object?> _m(Object? o) => (o as Map).cast<String, Object?>();
  List<T> _l<T>(Object? o, T Function(Map<String, Object?>) f) =>
      (o as List).map((e) => f(_m(e))).toList();

  /// Cek status server (`GET /status`) untuk validasi koneksi Wi-Fi / Hotspot lokal.
  Future<Map<String, Object?>> status() async =>
      _m(await _kirim('GET', 'status'));

  // ---------------------------------------------------------------- auth

  @override
  Future<StatusAuth> statusAuth() async =>
      StatusAuth.fromJson(_m(await _kirim('GET', 'auth/status')));

  @override
  Future<SesiPerangkat> klaimKantor({
    required String perangkatId,
    required String pin,
  }) async =>
      SesiPerangkat.fromJson(_m(await _kirim('POST', 'auth/klaim-kantor', {
        'perangkatId': perangkatId,
        'pin': pin,
      })));

  @override
  Future<SesiPerangkat> masuk({
    Peran? peran,
    required String pemilikId,
    required String perangkatId,
    required String pin,
  }) async =>
      SesiPerangkat.fromJson(_m(await _kirim('POST', 'auth/masuk', {
        if (peran != null) 'peran': peran.name,
        'pemilikId': pemilikId,
        'perangkatId': perangkatId,
        'pin': pin,
      })));

  @override
  Future<void> keluarSesi(String token) async {
    await _kirim('POST', 'auth/keluar', {'token': token});
  }

  @override
  Future<void> aturPinPerangkat({
    required Peran peran,
    required String pemilikId,
    required String pinBaru,
    required String oleh,
    String? kecualiToken,
  }) async {
    await _kirim('POST', 'auth/pin', {
      'peran': peran.name,
      'pemilikId': pemilikId,
      'pinBaru': pinBaru,
      'oleh': oleh,
    });
  }

  // ---------------------------------------------------------------- master CRUD

  @override
  Future<MasterData> master() async =>
      MasterData.fromJson(_m(await _kirim('GET', 'master')));

  @override
  Future<Kampung> simpanKampung(Kampung kampung, String oleh) async =>
      Kampung.fromJson(_m(await _kirim(
        'PUT',
        'master/kampung/${Uri.encodeComponent(kampung.id)}',
        {'kampung': kampung.toJson(), 'oleh': oleh},
      )));

  @override
  Future<Barang> simpanBarang(Barang barang, String oleh) async =>
      Barang.fromJson(_m(await _kirim(
        'PUT',
        'master/barang/${Uri.encodeComponent(barang.id)}',
        {'barang': barang.toJson(), 'oleh': oleh},
      )));

  @override
  Future<Agen> simpanAgen(Agen agen, String oleh) async =>
      Agen.fromJson(_m(await _kirim(
        'PUT',
        'master/agen/${Uri.encodeComponent(agen.id)}',
        {'agen': agen.toJson(), 'oleh': oleh},
      )));

  @override
  Future<Toko> simpanToko(Toko toko, String oleh) async =>
      Toko.fromJson(_m(await _kirim(
        'PUT',
        'master/toko/${Uri.encodeComponent(toko.id)}',
        {'toko': toko.toJson(), 'oleh': oleh},
      )));

  // ---------------------------------------------------------------- operasional

  @override
  Future<SyncResponse> sinkron(SyncRequest req) async =>
      SyncResponse.fromJson(_m(await _kirim('POST', 'sinkron', req.toJson())));

  @override
  Future<Dashboard> dashboard() async =>
      Dashboard.fromJson(_m(await _kirim('GET', 'dashboard')));

  @override
  Future<void> simpanInput(InputMutu input, String oleh) =>
      _kirim('POST', 'input', {'input': input.toJson(), 'oleh': oleh});

  @override
  Future<List<BatchPembayaran>> daftarBatch() async =>
      _l(await _kirim('GET', 'batch'), BatchPembayaran.fromJson);

  @override
  Future<BatchPembayaran> buatBatch(String oleh) async =>
      BatchPembayaran.fromJson(
          _m(await _kirim('POST', 'batch', {'oleh': oleh})));

  @override
  Future<BatchPembayaran> setujuiBatch(String id, String oleh) async =>
      BatchPembayaran.fromJson(
          _m(await _kirim('POST', 'batch/$id/setujui', {'oleh': oleh})));

  @override
  Future<BatchPembayaran> tolakBatch(
          String id, String alasan, String oleh) async =>
      BatchPembayaran.fromJson(_m(await _kirim(
          'POST', 'batch/$id/tolak', {'alasan': alasan, 'oleh': oleh})));

  @override
  Future<BatchPembayaran> bayarBatch(
    String id,
    String oleh, {
    MetodeBayar metode = MetodeBayar.tunai,
    String? referensi,
  }) async =>
      BatchPembayaran.fromJson(_m(await _kirim('POST', 'batch/$id/bayar', {
        'oleh': oleh,
        'metode': metode.name,
        if (referensi != null && referensi.trim().isNotEmpty)
          'referensi': referensi.trim(),
      })));

  @override
  Future<List<PenyerahanTunai>> daftarSerahTunai({String? batchId}) async {
    final q = (batchId != null && batchId.trim().isNotEmpty)
        ? '?batchId=${Uri.encodeQueryComponent(batchId.trim())}'
        : '';
    return _l(await _kirim('GET', 'serah-tunai$q'), PenyerahanTunai.fromJson);
  }

  @override
  Future<PenyerahanTunai> laporSengketaTunai(
          String id, String alasan, String oleh) async =>
      PenyerahanTunai.fromJson(_m(await _kirim(
        'POST',
        'serah-tunai/$id/sengketa',
        {'alasan': alasan, 'oleh': oleh},
      )));

  @override
  Future<List<Transaksi>> transaksiBatch(String id) async =>
      _l(await _kirim('GET', 'batch/$id/transaksi'), Transaksi.fromJson);

  @override
  Future<BatchPembayaran> putuskanTransaksiBatch(
    String batchId,
    String transaksiId, {
    required bool setujui,
    String? alasan,
    required String oleh,
  }) async =>
      BatchPembayaran.fromJson(_m(await _kirim(
        'POST',
        'batch/$batchId/transaksi/$transaksiId/keputusan',
        {
          'setujui': setujui,
          if (alasan != null && alasan.trim().isNotEmpty)
            'alasan': alasan.trim(),
          'oleh': oleh,
        },
      )));

  @override
  Future<BatchPembayaran> gantiTransaksiBatch(
    String batchId,
    String transaksiLamaId, {
    String? transaksiBaruId,
    required String oleh,
  }) async =>
      BatchPembayaran.fromJson(_m(await _kirim(
        'POST',
        'batch/$batchId/transaksi/$transaksiLamaId/ganti',
        {
          if (transaksiBaruId != null && transaksiBaruId.trim().isNotEmpty)
            'transaksiBaruId': transaksiBaruId.trim(),
          'oleh': oleh,
        },
      )));

  @override
  Future<List<PenerimaanWargaBatch>> penerimaBatch(String batchId) async => _l(
      await _kirim('GET', 'batch/$batchId/penerima'),
      PenerimaanWargaBatch.fromJson);

  @override
  Future<List<Transaksi>> kandidatBatch() async =>
      _l(await _kirim('GET', 'batch-kandidat'), Transaksi.fromJson);

  @override
  Future<List<StatusKiriman>> daftarKiriman() async =>
      _l(await _kirim('GET', 'kiriman'), StatusKiriman.fromJson);

  @override
  Future<List<Transaksi>> daftarTransaksiMutu({int batas = 100}) async => _l(
      await _kirim('GET', 'mutu/transaksi?batas=$batas'), Transaksi.fromJson);

  @override
  Future<void> laporTemuanMutu(
          String transaksiId, String alasan, String oleh) async =>
      await _kirim('POST', 'mutu/transaksi/$transaksiId/temuan',
          {'alasan': alasan, 'oleh': oleh});

  @override
  Future<List<LogAudit>> audit({int batas = 200}) async =>
      _l(await _kirim('GET', 'audit?batas=$batas'), LogAudit.fromJson);

  @override
  Future<TarifVersi> tetapkanTarif(
          {required int biayaTetap,
          required Map<int, int> perKg,
          required String oleh}) async =>
      TarifVersi.fromJson(_m(await _kirim('POST', 'tarif', {
        'biayaTetap': biayaTetap,
        'perKg': perKg.map((k, v) => MapEntry('$k', v)),
        'oleh': oleh,
      })));

  @override
  Future<List<HargaAgregat>> laporanHarga() async =>
      _l(await _kirim('GET', 'harga'), HargaAgregat.fromJson);

  @override
  Future<SyncResponse> teruskanEstafet(
    PaketEstafet paket,
    String kurirOleh,
  ) async =>
      SyncResponse.fromJson(_m(await _kirim('POST', 'estafet', {
        'paket': paket.toJson(),
        'kurirOleh': kurirOleh,
      })));

  // ---------------------------------------------------------------- ekspor & backup

  @override
  Future<String> eksporCsv(JenisLaporan jenis) =>
      _kirimTeks('laporan/ekspor?jenis=${jenis.name}');

  @override
  Future<BackupSnapshot> buatBackup(String oleh) async =>
      BackupSnapshot.fromJson(
          _m(await _kirim('GET', 'admin/backup?oleh=${Uri.encodeQueryComponent(oleh)}')));

  @override
  Future<BackupRingkasan> pulihkanBackup(
    BackupSnapshot snapshot,
    String oleh, {
    String? pertahankanTokenSesi,
  }) async =>
      BackupRingkasan.fromJson(_m(await _kirim('POST', 'admin/restore', {
        'snapshot': snapshot.toJson(),
        'oleh': oleh,
      })));

  @override
  Future<List<int>?> ambilMedia(String fotoId) async {
    final bersih = fotoId.trim();
    if (bersih.isEmpty) return null;
    final uri = dasar.resolve('media/${Uri.encodeComponent(bersih)}');
    final http.Response r;
    try {
      r = await _c.get(uri, headers: _header).timeout(batasWaktu);
    } catch (e) {
      throw ApiException('Tidak bisa mengunduh foto bukti ($uri): $e');
    }
    if (r.statusCode == 404) return null;
    if (r.statusCode >= 400) {
      throw ApiException(
        'Gagal memuat foto bukti (${r.statusCode})',
        statusCode: r.statusCode,
      );
    }
    return r.bodyBytes;
  }

  // ---------------------------------------------------------------- stok gudang

  @override
  Future<List<RingkasanStok>> daftarStok() async =>
      _l(await _kirim('GET', 'stok'), RingkasanStok.fromJson);

  @override
  Future<List<MutasiStok>> riwayatStok({
    String? barangId,
    int batas = 200,
  }) async {
    final q = <String>[
      if (barangId != null && barangId.trim().isNotEmpty)
        'barangId=${Uri.encodeQueryComponent(barangId.trim())}',
      'batas=$batas',
    ].join('&');
    return _l(await _kirim('GET', 'stok/mutasi?$q'), MutasiStok.fromJson);
  }

  @override
  Future<RingkasanStok> catatMutasiStok({
    required String barangId,
    required JenisMutasiStok jenis,
    required double qty,
    required String keterangan,
    required String oleh,
  }) async =>
      RingkasanStok.fromJson(_m(await _kirim('POST', 'stok/mutasi', {
        'barangId': barangId,
        'jenis': jenis.name,
        'qty': qty,
        'keterangan': keterangan,
        'oleh': oleh,
      })));

  @override
  Future<RingkasanStok> aturStokMinimum({
    required String barangId,
    required double stokMinimum,
    required String oleh,
  }) async =>
      RingkasanStok.fromJson(_m(await _kirim('POST', 'stok/minimum', {
        'barangId': barangId,
        'stokMinimum': stokMinimum,
        'oleh': oleh,
      })));
}
