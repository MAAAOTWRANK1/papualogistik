import 'dart:convert';
import 'dart:io';

import 'package:papua_core/papua_core.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'src/hardening.dart';
import 'src/qr_pairing.dart';

export 'src/hardening.dart';
export 'src/qr_pairing.dart';
export 'src/sqlite_store.dart';

/// Batas ukuran body JSON standar per request (2 MB).
const _batasBodyByte = 2 * 1024 * 1024;

/// Batas ukuran body khusus restore backup (5 MB).
const _batasRestoreByte = 5 * 1024 * 1024;

Response _json(Object? o, [int status = 200]) => Response(status,
    body: jsonEncode(o),
    headers: {'content-type': 'application/json; charset=utf-8'});

Future<Map<String, Object?>> _body(Request r,
    {int batasByte = _batasBodyByte}) async {
  final bytes = <int>[];
  await for (final chunk in r.read()) {
    bytes.addAll(chunk);
    if (bytes.length > batasByte) {
      final mb = (batasByte / (1024 * 1024)).round();
      throw ApiException('Ukuran data terlalu besar (maksimal $mb MB)',
          statusCode: 413);
    }
  }
  if (bytes.isEmpty) return {};
  final decoded = jsonDecode(utf8.decode(bytes));
  if (decoded is! Map) {
    throw const FormatException('Body JSON harus berupa objek');
  }
  return decoded.cast<String, Object?>();
}

String _reqStr(Map<String, Object?> b, String key) {
  final v = b[key];
  if (v is String && v.trim().isNotEmpty) return v.trim();
  throw FormatException('Field "$key" wajib diisi');
}

String? _ekstrakBearer(Request req) {
  final auth = req.headers['authorization'];
  if (auth == null) return null;
  if (auth.length > 7 && auth.substring(0, 7).toLowerCase() == 'bearer ') {
    final token = auth.substring(7).trim();
    return token.isEmpty ? null : token;
  }
  return null;
}

Peran _parsePeran(Object? raw) => parsePeran(raw);

Peran? _parsePeranOpsional(Object? raw) => raw == null ? null : parsePeran(raw);

const _peranKantorSemua = {
  Peran.manajer,
  Peran.keuangan,
  Peran.logistik,
  Peran.mutu,
};
const _peranKeuangan = {Peran.manajer, Peran.keuangan};
const _peranKeuanganBaca = {Peran.manajer, Peran.keuangan, Peran.mutu};
const _peranLogistikBaca = {Peran.manajer, Peran.logistik, Peran.mutu};
const _peranMutu = {Peran.manajer, Peran.mutu};

SesiPerangkat _wajibSesi(
  Request req,
  CloudService cloud, {
  Peran? peranWajib,
  Set<Peran>? peranDiizinkan,
}) {
  final token = _ekstrakBearer(req);
  final perangkatId = req.headers['x-perangkat-id'];
  final sesi = cloud.validasiSesi(token, perangkatId);
  if (sesi == null) {
    throw const ApiException(
      'Sesi perangkat tidak valid atau belum masuk dengan PIN',
      statusCode: 401,
    );
  }
  if (peranWajib != null && sesi.peran != peranWajib) {
    throw ApiException(
      'Akses ditolak: hanya peran ${peranWajib.label} yang diizinkan',
      statusCode: 403,
    );
  }
  if (peranDiizinkan != null && !peranDiizinkan.contains(sesi.peran)) {
    throw ApiException(
      'Akses ditolak untuk peran ${sesi.peran.label}',
      statusCode: 403,
    );
  }
  return sesi;
}

SesiPerangkat _wajibSesiHub(Request req, HubService hub) {
  final token = _ekstrakBearer(req);
  final perangkatId = req.headers['x-perangkat-id'];
  final sesi = hub.validasiSesi(token, perangkatId);
  if (sesi == null) {
    throw const ApiException(
      'Perangkat belum terautentikasi PIN pada hub ini',
      statusCode: 401,
    );
  }
  return sesi;
}

Map<String, Object?> _ekstrakObjekMaster(
  Map<String, Object?> body,
  String key,
  String? pathId,
) {
  final raw = body[key];
  final map = raw is Map
      ? Map<String, Object?>.of(raw.cast<String, Object?>())
      : Map<String, Object?>.of(body);
  if (pathId != null && pathId.isNotEmpty) {
    final decodedId = Uri.decodeComponent(pathId);
    final existingId = map['id'];
    if (existingId is String && existingId.isNotEmpty && existingId != decodedId) {
      throw const ApiException('ID pada URL tidak cocok dengan isi data');
    }
    map['id'] = decodedId;
  }
  return map;
}

/// Menentukan aktor resmi audit trail yang selalu terikat pada sesi terautentikasi
/// (mencegah spoofing aktor melalui field `oleh` dari klien).
String _ekstrakOleh(Map<String, Object?> body, SesiPerangkat sesi) {
  final resmi = '${sesi.pemilikId} (${sesi.perangkatId})';
  final raw = body['oleh'];
  if (raw is String && raw.trim().isNotEmpty) {
    final label = raw.trim();
    if (label != resmi) return '$resmi · $label';
  }
  return resmi;
}

bool _originLokal(String origin) {
  final uri = Uri.tryParse(origin);
  if (uri == null || !(uri.scheme == 'http' || uri.scheme == 'https')) {
    return false;
  }
  return uri.host == 'localhost' || uri.host == '127.0.0.1';
}

bool _ipLoopback(String ip) =>
    ip == '127.0.0.1' || ip == '::1' || ip == '::ffff:127.0.0.1';

/// Mengekstrak IP klien secara aman. Header `X-Forwarded-For` HANYA dipercaya
/// bila [trustProxy] aktif dan koneksi soket berasal dari loopback (Caddy/Nginx lokal).
String _ekstrakIp(Request req, {bool trustProxy = false}) {
  final info = req.context['shelf.io.connection_info'];
  final peerIp = info is HttpConnectionInfo ? info.remoteAddress.address : null;
  if (trustProxy && peerIp != null && _ipLoopback(peerIp)) {
    final xff = req.headers['x-forwarded-for'];
    if (xff != null && xff.trim().isNotEmpty) {
      return xff.split(',').first.trim();
    }
  }
  return peerIp ?? 'unknown';
}

Response _tolakRateLimit(Duration sisa) {
  final detik = sisa.inSeconds < 1 ? 1 : sisa.inSeconds;
  return Response(
    429,
    body: jsonEncode({
      'galat': AuthRateLimiter.formatPesanBlokir(sisa),
      'retryAfterDetik': detik,
    }),
    headers: {
      'content-type': 'application/json; charset=utf-8',
      'retry-after': '$detik',
    },
  );
}

/// Middleware: CORS ketat (tanpa wildcard pada endpoint terautentikasi),
/// kunci API opsional (constant-time), pengecekan versi protokol `X-App-Version`,
/// structured file logging (dengan redaksi kredensial), dan penanganan galat bersih.
Middleware dasar({
  String? kunci,
  List<String>? corsOrigins,
  StructuredFileLogger? logger,
  String serverVersion = versiServerDefault,
  String minAppVersion = minVersiAplikasiDefault,
  bool trustProxy = false,
}) =>
    (inner) => (req) async {
          final sw = Stopwatch()..start();
          final ip = _ekstrakIp(req, trustProxy: trustProxy);
          final perangkatId = req.headers['x-perangkat-id'];
          final origin = req.headers['origin'];
          String? allowOrigin;
          if (origin != null && origin.isNotEmpty) {
            if (corsOrigins != null && corsOrigins.isNotEmpty) {
              if (corsOrigins.contains(origin)) allowOrigin = origin;
            } else if (_originLokal(origin)) {
              allowOrigin = origin;
            }
          }
          final cors = <String, String>{
            'access-control-allow-origin': ?allowOrigin,
            if (allowOrigin != null) 'vary': 'origin',
            'access-control-allow-headers':
                'content-type, authorization, x-perangkat-id, x-api-key, x-app-version',
            'access-control-allow-methods': 'GET, POST, PUT, OPTIONS',
          };

          final securityHeaders = <String, String>{
            ...cors,
            'x-content-type-options': 'nosniff',
            'x-frame-options': 'DENY',
            'referrer-policy': 'no-referrer',
            'cache-control': 'no-store',
          };

          Response selesai(Response res, {Object? error}) {
            sw.stop();
            logger?.catatRequest(
              method: req.method,
              path: '/${req.url.path}',
              status: res.statusCode,
              durasiMs: sw.elapsedMilliseconds,
              perangkatId: perangkatId,
              ip: ip,
              error: error,
            );
            return res.change(headers: securityHeaders);
          }

          if (req.method == 'OPTIONS') return Response.ok('', headers: cors);

          final publikTanpaVersi =
              req.url.path == 'status' || req.url.path == 'pairing';

          // Cek kompatibilitas versi aplikasi via header X-App-Version (kecuali /status & /pairing).
          final appVer = req.headers['x-app-version'];
          if (!publikTanpaVersi &&
              appVer != null &&
              appVer.trim().isNotEmpty &&
              !versiKompatibel(appVer, minAppVersion)) {
            final pesan =
                'Versi aplikasi ($appVer) terlalu lama. Minimal versi $minAppVersion. Silakan perbarui APK.';
            return selesai(
              _json({
                'galat': pesan,
                'minAppVersion': minAppVersion,
                'serverVersion': serverVersion,
              }, 426),
              error: pesan,
            );
          }

          if (kunci != null && kunci.isNotEmpty && !publikTanpaVersi) {
            final apiKey = req.headers['x-api-key'] ?? '';
            final bearer = _ekstrakBearer(req) ?? '';
            final cocok =
                samaKonstan(apiKey, kunci) || samaKonstan(bearer, kunci);
            if (!cocok) {
              return selesai(_json({'galat': 'Kunci API salah'}, 401),
                  error: 'Kunci API salah');
            }
          }
          try {
            final res = await inner(req);
            return selesai(res);
          } on ApiException catch (e) {
            return selesai(_json({'galat': e.pesan}, e.statusCode),
                error: e.pesan);
          } on FormatException catch (e) {
            final msg = 'Data tidak valid: ${e.message}';
            return selesai(_json({'galat': msg}, 400), error: msg);
          } on TypeError catch (e) {
            return selesai(
              _json({'galat': 'Format tipe data JSON tidak sesuai'}, 400),
              error: e,
            );
          } on ArgumentError catch (e) {
            final msg = 'Parameter tidak valid: ${e.message}';
            return selesai(_json({'galat': msg}, 400), error: msg);
          } catch (e) {
            return selesai(
              _json({'galat': 'Terjadi kesalahan internal server'}, 500),
              error: e,
            );
          }
        };

/// Rute untuk mode cloud (server lokal laptop / pusat) dengan autentikasi PIN
/// perangkat, rate limiter anti brute-force, validasi header `Authorization` +
/// `X-Perangkat-Id`, CRUD Master Data, ekspor CSV, dan backup/restore SHA-256.
Handler ruteCloud(
  CloudService cloud, {
  String? kunci,
  List<String>? corsOrigins,
  void Function()? onBeforeRestore,
  AuthRateLimiter? rateLimiter,
  StructuredFileLogger? logger,
  MediaFileStore? mediaStore,
  String serverVersion = versiServerDefault,
  String minAppVersion = minVersiAplikasiDefault,
  String? pairingUrl,
  List<String> pairingAlternatif = const [],
  bool trustProxy = false,
  String? kodeKlaim,
}) {
  final limiter = rateLimiter ?? AuthRateLimiter();
  final r = Router()
    // --- Endpoint publik / autentikasi ---
    ..get('/pairing', (Request q) {
      final url = (pairingUrl != null && pairingUrl.trim().isNotEmpty)
          ? pairingUrl.trim()
          : q.requestedUri.origin;
      return Response.ok(
        buatHalamanPairingHtml(url, alternatif: pairingAlternatif),
        headers: {
          'content-type': 'text/html; charset=utf-8',
          'content-security-policy':
              "default-src 'none'; style-src 'unsafe-inline'; img-src 'self' data:",
        },
      );
    })
    ..get('/status', (Request _) async {
      final auth = await cloud.statusAuth();
      return _json({
        'mode': 'cloud',
        'ok': true,
        'kantorTerdaftar': auth.kantorTerdaftar,
        'serverVersion': serverVersion,
        'minAppVersion': minAppVersion,
      });
    })
    ..get('/master',
        (Request _) async => _json((await cloud.master()).toJson()))
    ..get('/auth/status',
        (Request _) async => _json((await cloud.statusAuth()).toJson()))
    ..post('/auth/klaim-kantor', (Request q) async {
      final ip = _ekstrakIp(q, trustProxy: trustProxy);
      final sisa = limiter.sisaBlokir(ip, 'KANTOR');
      if (sisa != null) return _tolakRateLimit(sisa);
      final b = await _body(q);
      if (kodeKlaim != null && kodeKlaim.trim().isNotEmpty) {
        final kirim =
            (q.headers['x-kode-klaim'] ?? '${b['kodeKlaim'] ?? ''}').trim();
        if (!samaKonstan(kirim, kodeKlaim.trim())) {
          limiter.catatGagal(ip, 'KANTOR');
          throw const ApiException(
            'Kode klaim bootstrap Admin Kantor tidak valid',
            statusCode: 403,
          );
        }
      }
      try {
        final sesi = await cloud.klaimKantor(
          perangkatId: _reqStr(b, 'perangkatId'),
          pin: _reqStr(b, 'pin'),
        );
        limiter.reset(ip, 'KANTOR');
        return _json(sesi.toJson());
      } on ApiException {
        limiter.catatGagal(ip, 'KANTOR');
        rethrow;
      }
    })
    ..post('/auth/masuk', (Request q) async {
      final ip = _ekstrakIp(q, trustProxy: trustProxy);
      final b = await _body(q);
      final peran = _parsePeranOpsional(b['peran']);
      final rawId = b['pemilikId'];
      final pemilikId = (rawId is String && rawId.trim().isNotEmpty)
          ? rawId.trim().toUpperCase()
          : (peran == Peran.manajer ? idAkunManajer : _reqStr(b, 'pemilikId'));
      final sisa = limiter.sisaBlokir(ip, pemilikId);
      if (sisa != null) return _tolakRateLimit(sisa);
      try {
        final sesi = await cloud.masuk(
          peran: peran,
          pemilikId: pemilikId,
          perangkatId: _reqStr(b, 'perangkatId'),
          pin: _reqStr(b, 'pin'),
        );
        limiter.reset(ip, pemilikId);
        return _json(sesi.toJson());
      } on ApiException {
        limiter.catatGagal(ip, pemilikId);
        rethrow;
      }
    })
    ..post('/auth/keluar', (Request q) async {
      final sesi = _wajibSesi(q, cloud);
      await cloud.keluarSesi(sesi.token);
      return _json({'ok': true});
    })
    ..post('/auth/pin', (Request q) async {
      final sesi = _wajibSesi(q, cloud, peranWajib: Peran.manajer);
      final b = await _body(q);
      final peran = _parsePeran(b['peran']);
      final rawId = b['pemilikId'];
      final pemilikId = (rawId is String && rawId.trim().isNotEmpty)
          ? rawId.trim().toUpperCase()
          : (peran == Peran.manajer ? idAkunManajer : _reqStr(b, 'pemilikId'));
      await cloud.aturPinPerangkat(
        peran: peran,
        pemilikId: pemilikId,
        pinBaru: _reqStr(b, 'pinBaru'),
        oleh: _ekstrakOleh(b, sesi),
        kecualiToken: sesi.token,
      );
      return _json({'ok': true});
    })
    // --- Endpoint sinkronisasi perangkat (terikat sesi & ID perangkat) ---
    ..post('/sinkron', (Request q) async {
      final sesi = _wajibSesi(q, cloud);
      final syncReq = SyncRequest.fromJson(await _body(q));
      if (syncReq.peran != sesi.peran ||
          syncReq.pemilikId != sesi.pemilikId ||
          !samaKonstan(syncReq.perangkatId, sesi.perangkatId)) {
        throw const ApiException(
          'Identitas sinkronisasi tidak cocok dengan sesi perangkat terautentikasi',
          statusCode: 403,
        );
      }
      final res = await cloud.sinkron(syncReq);
      // Perpanjang masa berlaku sesi secara otomatis saat sinkronisasi berhasil.
      await cloud.perpanjangSesi(sesi.token);
      return _json(res.toJson());
    })
    ..post('/estafet', (Request q) async {
      final sesi = _wajibSesi(q, cloud);
      final b = await _body(q);
      final rawPaket = b['paket'] is Map
          ? (b['paket'] as Map).cast<String, Object?>()
          : b;
      final paket = PaketEstafet.fromJson(rawPaket);
      final res = await cloud.teruskanEstafet(paket, _ekstrakOleh(b, sesi));
      return _json(res.toJson());
    })
    // --- Endpoint CRUD Master Data (khusus Manajer Koperasi) ---
    ..post('/master/kampung', (Request q) async {
      final sesi = _wajibSesi(q, cloud, peranWajib: Peran.manajer);
      final b = await _body(q);
      final k = Kampung.fromJson(_ekstrakObjekMaster(b, 'kampung', null));
      return _json((await cloud.simpanKampung(k, _ekstrakOleh(b, sesi))).toJson());
    })
    ..put('/master/kampung/<id>', (Request q, String id) async {
      final sesi = _wajibSesi(q, cloud, peranWajib: Peran.manajer);
      final b = await _body(q);
      final k = Kampung.fromJson(_ekstrakObjekMaster(b, 'kampung', id));
      return _json((await cloud.simpanKampung(k, _ekstrakOleh(b, sesi))).toJson());
    })
    ..post('/master/barang', (Request q) async {
      final sesi = _wajibSesi(q, cloud, peranDiizinkan: _peranLogistikBaca);
      final b = await _body(q);
      final brg = Barang.fromJson(_ekstrakObjekMaster(b, 'barang', null));
      return _json((await cloud.simpanBarang(brg, _ekstrakOleh(b, sesi))).toJson());
    })
    ..put('/master/barang/<id>', (Request q, String id) async {
      final sesi = _wajibSesi(q, cloud, peranWajib: Peran.manajer);
      final b = await _body(q);
      final brg = Barang.fromJson(_ekstrakObjekMaster(b, 'barang', id));
      return _json((await cloud.simpanBarang(brg, _ekstrakOleh(b, sesi))).toJson());
    })
    ..post('/master/agen', (Request q) async {
      final sesi = _wajibSesi(q, cloud, peranWajib: Peran.manajer);
      final b = await _body(q);
      final ag = Agen.fromJson(_ekstrakObjekMaster(b, 'agen', null));
      return _json((await cloud.simpanAgen(ag, _ekstrakOleh(b, sesi))).toJson());
    })
    ..put('/master/agen/<id>', (Request q, String id) async {
      final sesi = _wajibSesi(q, cloud, peranWajib: Peran.manajer);
      final b = await _body(q);
      final ag = Agen.fromJson(_ekstrakObjekMaster(b, 'agen', id));
      return _json((await cloud.simpanAgen(ag, _ekstrakOleh(b, sesi))).toJson());
    })
    ..post('/master/toko', (Request q) async {
      final sesi = _wajibSesi(q, cloud, peranWajib: Peran.manajer);
      final b = await _body(q);
      final tk = Toko.fromJson(_ekstrakObjekMaster(b, 'toko', null));
      return _json((await cloud.simpanToko(tk, _ekstrakOleh(b, sesi))).toJson());
    })
    ..put('/master/toko/<id>', (Request q, String id) async {
      final sesi = _wajibSesi(q, cloud, peranWajib: Peran.manajer);
      final b = await _body(q);
      final tk = Toko.fromJson(_ekstrakObjekMaster(b, 'toko', id));
      return _json((await cloud.simpanToko(tk, _ekstrakOleh(b, sesi))).toJson());
    })
    // --- Endpoint Operasional Kantor (RBAC Separation of Duties) ---
    ..get('/dashboard', (Request q) async {
      _wajibSesi(q, cloud, peranDiizinkan: _peranKantorSemua);
      return _json((await cloud.dashboard()).toJson());
    })
    ..post('/input', (Request q) async {
      final sesi = _wajibSesi(q, cloud, peranDiizinkan: _peranMutu);
      final b = await _body(q);
      final rawInput = b['input'];
      if (rawInput is! Map) {
        throw const FormatException('Field "input" harus berupa objek');
      }
      await cloud.simpanInput(
          InputMutu.fromJson(rawInput.cast<String, Object?>()),
          _ekstrakOleh(b, sesi));
      return _json({'ok': true});
    })
    ..get('/batch', (Request q) async {
      _wajibSesi(q, cloud, peranDiizinkan: _peranKeuanganBaca);
      return _json(
          (await cloud.daftarBatch()).map((e) => e.toJson()).toList());
    })
    ..post('/batch', (Request q) async {
      final sesi = _wajibSesi(q, cloud, peranDiizinkan: _peranKeuangan);
      final b = await _body(q);
      return _json((await cloud.buatBatch(_ekstrakOleh(b, sesi))).toJson());
    })
    ..post('/batch/<id>/setujui', (Request q, String id) async {
      final sesi = _wajibSesi(q, cloud, peranDiizinkan: _peranKeuangan);
      final b = await _body(q);
      return _json(
          (await cloud.setujuiBatch(id, _ekstrakOleh(b, sesi))).toJson());
    })
    ..post('/batch/<id>/tolak', (Request q, String id) async {
      final sesi = _wajibSesi(q, cloud, peranDiizinkan: _peranKeuangan);
      final b = await _body(q);
      return _json((await cloud.tolakBatch(
        id,
        _reqStr(b, 'alasan'),
        _ekstrakOleh(b, sesi),
      ))
          .toJson());
    })
    ..post('/batch/<id>/bayar', (Request q, String id) async {
      final sesi = _wajibSesi(q, cloud, peranDiizinkan: _peranKeuangan);
      final b = await _body(q);
      final rawMetode = b['metode'] as String?;
      final metode = rawMetode == null
          ? MetodeBayar.tunai
          : MetodeBayar.values.where((e) => e.name == rawMetode).firstOrNull;
      if (metode == null) {
        throw ApiException('Metode bayar "$rawMetode" tidak dikenal');
      }
      final ref = b['referensi'] as String?;
      return _json((await cloud.bayarBatch(
        id,
        _ekstrakOleh(b, sesi),
        metode: metode,
        referensi: ref,
      ))
          .toJson());
    })
    ..get('/serah-tunai', (Request q) async {
      _wajibSesi(q, cloud, peranDiizinkan: _peranKeuanganBaca);
      final batchId = q.url.queryParameters['batchId'];
      return _json((await cloud.daftarSerahTunai(batchId: batchId))
          .map((e) => e.toJson())
          .toList());
    })
    ..post('/serah-tunai/<id>/sengketa', (Request q, String id) async {
      final sesi = _wajibSesi(q, cloud, peranDiizinkan: _peranKeuangan);
      final b = await _body(q);
      return _json((await cloud.laporSengketaTunai(
        id,
        _reqStr(b, 'alasan'),
        _ekstrakOleh(b, sesi),
      ))
          .toJson());
    })
    ..get('/batch/<id>/transaksi', (Request q, String id) async {
      _wajibSesi(q, cloud, peranDiizinkan: _peranKeuanganBaca);
      return _json(
          (await cloud.transaksiBatch(id)).map((e) => e.toJson()).toList());
    })
    ..get('/batch/<id>/penerima', (Request q, String id) async {
      _wajibSesi(q, cloud, peranDiizinkan: _peranKeuanganBaca);
      return _json(
          (await cloud.penerimaBatch(id)).map((e) => e.toJson()).toList());
    })
    ..get('/batch-kandidat', (Request q) async {
      _wajibSesi(q, cloud, peranDiizinkan: _peranKeuanganBaca);
      return _json(
          (await cloud.kandidatBatch()).map((e) => e.toJson()).toList());
    })
    ..post('/batch/<id>/transaksi/<txId>/keputusan',
        (Request q, String id, String txId) async {
      final sesi = _wajibSesi(q, cloud, peranDiizinkan: _peranKeuangan);
      final b = await _body(q);
      final setujui = b['setujui'];
      if (setujui is! bool) {
        throw const ApiException('Field setujui (bool) wajib diisi');
      }
      return _json((await cloud.putuskanTransaksiBatch(
        id,
        txId,
        setujui: setujui,
        alasan: b['alasan'] as String?,
        oleh: _ekstrakOleh(b, sesi),
      ))
          .toJson());
    })
    ..post('/batch/<id>/transaksi/<txId>/ganti',
        (Request q, String id, String txId) async {
      final sesi = _wajibSesi(q, cloud, peranDiizinkan: _peranKeuangan);
      final b = await _body(q);
      return _json((await cloud.gantiTransaksiBatch(
        id,
        txId,
        transaksiBaruId: b['transaksiBaruId'] as String?,
        oleh: _ekstrakOleh(b, sesi),
      ))
          .toJson());
    })
    ..get('/kiriman', (Request q) async {
      _wajibSesi(q, cloud, peranDiizinkan: _peranLogistikBaca);
      return _json(
          (await cloud.daftarKiriman()).map((e) => e.toJson()).toList());
    })
    ..get('/mutu/transaksi', (Request q) async {
      _wajibSesi(q, cloud, peranDiizinkan: _peranMutu);
      final batas =
          int.tryParse(q.url.queryParameters['batas'] ?? '') ?? 100;
      return _json((await cloud.daftarTransaksiMutu(batas: batas))
          .map((e) => e.toJson())
          .toList());
    })
    ..post('/mutu/transaksi/<id>/temuan', (Request q, String id) async {
      final sesi = _wajibSesi(q, cloud, peranDiizinkan: _peranMutu);
      final b = await _body(q);
      await cloud.laporTemuanMutu(
        id,
        _reqStr(b, 'alasan'),
        _ekstrakOleh(b, sesi),
      );
      return _json({'ok': true});
    })
    ..get('/audit', (Request q) async {
      _wajibSesi(q, cloud, peranDiizinkan: _peranMutu);
      final rawBatas = int.tryParse(q.url.queryParameters['batas'] ?? '') ?? 200;
      final batas = rawBatas.clamp(1, 1000);
      return _json(
          (await cloud.audit(batas: batas)).map((e) => e.toJson()).toList());
    })
    ..post('/tarif', (Request q) async {
      final sesi = _wajibSesi(q, cloud, peranWajib: Peran.manajer);
      final b = await _body(q);
      final biayaTetap = b['biayaTetap'];
      final rawPerKg = b['perKg'];
      if (biayaTetap is! int || rawPerKg is! Map) {
        throw const FormatException(
            'Field "biayaTetap" (int) dan "perKg" (map) wajib valid');
      }
      final perKg = <int, int>{};
      for (final e in rawPerKg.entries) {
        final zona = int.tryParse('${e.key}');
        final tarif = e.value;
        if (zona == null || tarif is! int) {
          throw const FormatException('Zona dan tarif perKg harus bilangan bulat');
        }
        perKg[zona] = tarif;
      }
      final v = await cloud.tetapkanTarif(
        biayaTetap: biayaTetap,
        perKg: perKg,
        oleh: _ekstrakOleh(b, sesi),
      );
      return _json(v.toJson());
    })
    ..get('/harga', (Request q) async {
      _wajibSesi(q, cloud, peranWajib: Peran.manajer);
      return _json(
          (await cloud.laporanHarga()).map((e) => e.toJson()).toList());
    })
    // --- Fase 3: Ekspor CSV & Backup / Restore (RBAC) ---
    ..get('/laporan/ekspor', (Request q) async {
      final sesi = _wajibSesi(q, cloud, peranDiizinkan: _peranKantorSemua);
      final rawJenis = (q.url.queryParameters['jenis'] ?? 'transaksi').trim();
      final jenis = JenisLaporan.values
          .where((e) => e.name == rawJenis)
          .firstOrNull;
      if (jenis == null) {
        throw ApiException(
          'Jenis laporan "$rawJenis" tidak dikenal (pilih: transaksi, pembayaran, mov, audit)',
        );
      }
      final boleh = switch (sesi.peran) {
        Peran.manajer => true,
        Peran.keuangan =>
          jenis == JenisLaporan.pembayaran || jenis == JenisLaporan.transaksi,
        Peran.mutu =>
          jenis == JenisLaporan.mov || jenis == JenisLaporan.audit,
        Peran.logistik => jenis == JenisLaporan.transaksi,
        _ => false,
      };
      if (!boleh) {
        throw ApiException(
          'Akses ditolak: peran ${sesi.peran.label} tidak diizinkan mengekspor laporan ${jenis.name}',
          statusCode: 403,
        );
      }
      final csv = await cloud.eksporCsv(jenis);
      return Response.ok(
        csv,
        headers: {
          'content-type': 'text/csv; charset=utf-8',
          'content-disposition':
              'attachment; filename="papualogistik_${jenis.name}.csv"',
          'x-content-type-options': 'nosniff',
        },
      );
    })
    ..get('/admin/backup', (Request q) async {
      final sesi = _wajibSesi(q, cloud, peranWajib: Peran.manajer);
      final rawOleh = q.url.queryParameters['oleh']?.trim();
      final oleh = (rawOleh != null && rawOleh.isNotEmpty)
          ? rawOleh
          : 'Kantor (${sesi.perangkatId})';
      final snap = await cloud.buatBackup(oleh);
      return _json(snap.toJson());
    })
    ..post('/admin/restore', (Request q) async {
      final sesi = _wajibSesi(q, cloud, peranWajib: Peran.manajer);
      final b = await _body(q, batasByte: _batasRestoreByte);
      final rawSnap = b['snapshot'] is Map
          ? (b['snapshot'] as Map).cast<String, Object?>()
          : b;
      final snap = BackupSnapshot.fromJson(rawSnap);
      if (!snap.checksumValid) {
        throw const ApiException(
          'Checksum SHA-256 backup tidak cocok. Berkas mungkin rusak atau diubah.',
        );
      }
      onBeforeRestore?.call();
      final ringkasan = await cloud.pulihkanBackup(
        snap,
        _ekstrakOleh(b, sesi),
        pertahankanTokenSesi: sesi.token,
      );
      return _json(ringkasan.toJson());
    })
    ..get('/media/<nama>', (Request q, String nama) async {
      _wajibSesi(q, cloud, peranDiizinkan: _peranKantorSemua);
      final decoded = Uri.decodeComponent(nama);
      final bytes = mediaStore?.bacaMedia(decoded);
      if (bytes == null) {
        return _json({'galat': 'Foto bukti tidak ditemukan'}, 404);
      }
      final contentType =
          decoded.endsWith('.png') ? 'image/png' : 'image/jpeg';
      return Response.ok(
        bytes,
        headers: {
          'content-type': contentType,
          'x-content-type-options': 'nosniff',
        },
      );
    })
    // --- Manajemen Stok Gudang (Kartu Stok) ---
    ..get('/stok', (Request q) async {
      _wajibSesi(q, cloud, peranDiizinkan: _peranKantorSemua);
      return _json(
          (await cloud.daftarStok()).map((e) => e.toJson()).toList());
    })
    ..get('/stok/mutasi', (Request q) async {
      _wajibSesi(q, cloud, peranDiizinkan: _peranKantorSemua);
      final barangId = q.url.queryParameters['barangId'];
      final rawBatas = int.tryParse(q.url.queryParameters['batas'] ?? '') ?? 200;
      final batas = rawBatas.clamp(1, 500);
      return _json(
          (await cloud.riwayatStok(barangId: barangId, batas: batas))
              .map((e) => e.toJson())
              .toList());
    })
    ..post('/stok/mutasi', (Request q) async {
      final sesi = _wajibSesi(q, cloud, peranDiizinkan: _peranLogistikBaca);
      final b = await _body(q);
      final rawJenis = _reqStr(b, 'jenis');
      final jenis = JenisMutasiStok.values
          .where((e) => e.name == rawJenis)
          .firstOrNull;
      if (jenis == null) {
        throw ApiException('Jenis mutasi "$rawJenis" tidak dikenal');
      }
      final rawQty = b['qty'];
      if (rawQty is! num || !rawQty.isFinite) {
        throw const FormatException('Field "qty" harus berupa angka');
      }
      final res = await cloud.catatMutasiStok(
        barangId: _reqStr(b, 'barangId'),
        jenis: jenis,
        qty: rawQty.toDouble(),
        keterangan: _reqStr(b, 'keterangan'),
        oleh: _ekstrakOleh(b, sesi),
      );
      return _json(res.toJson());
    })
    ..post('/stok/minimum', (Request q) async {
      final sesi = _wajibSesi(q, cloud, peranWajib: Peran.manajer);
      final b = await _body(q);
      final rawMin = b['stokMinimum'];
      if (rawMin is! num || !rawMin.isFinite) {
        throw const FormatException('Field "stokMinimum" harus berupa angka');
      }
      final res = await cloud.aturStokMinimum(
        barangId: _reqStr(b, 'barangId'),
        stokMinimum: rawMin.toDouble(),
        oleh: _ekstrakOleh(b, sesi),
      );
      return _json(res.toJson());
    });
  return const Pipeline()
      .addMiddleware(dasar(
        kunci: kunci,
        corsOrigins: corsOrigins,
        logger: logger,
        serverVersion: serverVersion,
        minAppVersion: minAppVersion,
        trustProxy: trustProxy,
      ))
      .addHandler(r.call);
}

/// Rute untuk mode hub kecamatan (store and forward + cache sesi perangkat).
Handler ruteHub(
  HubService hub, {
  String? kunci,
  List<String>? corsOrigins,
  AuthRateLimiter? rateLimiter,
  StructuredFileLogger? logger,
  String serverVersion = versiServerDefault,
  String minAppVersion = minVersiAplikasiDefault,
  String? pairingUrl,
  List<String> pairingAlternatif = const [],
  bool trustProxy = false,
}) {
  final limiter = rateLimiter ?? AuthRateLimiter();
  final r = Router()
    ..get('/pairing', (Request q) {
      final url = (pairingUrl != null && pairingUrl.trim().isNotEmpty)
          ? pairingUrl.trim()
          : q.requestedUri.origin;
      return Response.ok(
        buatHalamanPairingHtml(url, alternatif: pairingAlternatif),
        headers: {
          'content-type': 'text/html; charset=utf-8',
          'content-security-policy':
              "default-src 'none'; style-src 'unsafe-inline'; img-src 'self' data:",
        },
      );
    })
    ..get(
        '/status',
        (Request _) => _json({
              'mode': 'hub',
              'ok': true,
              'id': hub.id,
              'antrean': hub.jumlahAntrean,
              'terakhirTeruskan': hub.terakhirTeruskan?.toIso8601String(),
              'serverVersion': serverVersion,
              'minAppVersion': minAppVersion,
            }))
    ..get('/master',
        (Request _) async => _json((await hub.master()).toJson()))
    ..get('/auth/status',
        (Request _) async => _json((await hub.upstream.statusAuth()).toJson()))
    ..post('/auth/masuk', (Request q) async {
      final ip = _ekstrakIp(q, trustProxy: trustProxy);
      final b = await _body(q);
      final peran = _parsePeranOpsional(b['peran']);
      final rawId = b['pemilikId'];
      final pemilikId = (rawId is String && rawId.trim().isNotEmpty)
          ? rawId.trim().toUpperCase()
          : (peran == Peran.manajer ? idAkunManajer : _reqStr(b, 'pemilikId'));
      final sisa = limiter.sisaBlokir(ip, pemilikId);
      if (sisa != null) return _tolakRateLimit(sisa);
      try {
        final sesi = await hub.masuk(
          peran: peran,
          pemilikId: pemilikId,
          perangkatId: _reqStr(b, 'perangkatId'),
          pin: _reqStr(b, 'pin'),
        );
        limiter.reset(ip, pemilikId);
        return _json(sesi.toJson());
      } on ApiException {
        limiter.catatGagal(ip, pemilikId);
        rethrow;
      }
    })
    ..post('/auth/keluar', (Request q) async {
      final sesi = _wajibSesiHub(q, hub);
      await hub.keluarSesi(sesi.token);
      return _json({'ok': true});
    })
    ..post('/sinkron', (Request q) async {
      final sesi = _wajibSesiHub(q, hub);
      final syncReq = SyncRequest.fromJson(await _body(q));
      if (syncReq.peran != sesi.peran ||
          syncReq.pemilikId != sesi.pemilikId ||
          !samaKonstan(syncReq.perangkatId, sesi.perangkatId)) {
        throw const ApiException(
          'Identitas sinkronisasi tidak cocok dengan sesi perangkat terautentikasi',
          statusCode: 403,
        );
      }
      final res = await hub.sinkron(syncReq);
      return _json(res.toJson());
    })
    ..post('/teruskan', (Request q) async {
      _wajibSesiHub(q, hub);
      return _json({'diteruskan': await hub.teruskan()});
    });
  return const Pipeline()
      .addMiddleware(dasar(
        kunci: kunci,
        corsOrigins: corsOrigins,
        logger: logger,
        serverVersion: serverVersion,
        minAppVersion: minAppVersion,
        trustProxy: trustProxy,
      ))
      .addHandler(r.call);
}

/// Memuat state cloud dari berkas JSON, atau inisialisasi baru.
/// Secara default (`contoh: false`), memakai state produksi bersih tanpa warga/transaksi dummy.
CloudState muatState(File berkas, {required bool contoh}) {
  if (berkas.existsSync()) {
    return CloudState.fromJson(
        (jsonDecode(berkas.readAsStringSync()) as Map).cast<String, Object?>());
  }
  return contoh
      ? buatDataContoh(DateTime.now(), denganRiwayat: true)
      : buatStateProduksi(DateTime.now());
}

void simpanState(File berkas, CloudState s) => _tulisJsonAman(berkas, s.toJson());

/// Membuat salinan pengaman otomatis di disk (nama ditentukan server berbasis
/// timestamp UTC, bukan dari input klien) sebelum proses restore dijalankan.
File? cadangkanFileSebelumRestore(File berkas) {
  if (!berkas.existsSync()) return null;
  final cap = DateTime.now().toUtc().millisecondsSinceEpoch;
  final salinan = File('${berkas.path}.bak.$cap');
  berkas.copySync(salinan.path);
  return salinan;
}

/// Memuat state Hub dari berkas JSON disk agar tahan mati listrik / restart terminal.
HubService muatHubState(
  File berkas, {
  required String id,
  required CloudApi upstream,
  CloudApi Function(SesiPerangkat? sesi)? buatUpstream,
  DateTime Function()? clock,
  void Function()? onChanged,
}) {
  if (berkas.existsSync()) {
    try {
      final raw =
          (jsonDecode(berkas.readAsStringSync()) as Map).cast<String, Object?>();
      return HubService.fromJson(
        raw,
        upstream,
        buatUpstream: buatUpstream,
        clock: clock,
        onChanged: onChanged,
      );
    } catch (e) {
      stderr.writeln(
          'Peringatan: gagal membaca ${berkas.path} ($e), memulai hub baru.');
    }
  }
  return HubService(
    id,
    upstream,
    buatUpstream: buatUpstream,
    clock: clock,
    onChanged: onChanged,
  );
}

void simpanHubState(File berkas, HubService hub) =>
    _tulisJsonAman(berkas, hub.toJson());

/// Penulisan file JSON atomik dengan fallback aman untuk Windows.
void _tulisJsonAman(File berkas, Map<String, Object?> data) {
  berkas.parent.createSync(recursive: true);
  final konten = jsonEncode(data);
  final tmp = File('${berkas.path}.tmp')..writeAsStringSync(konten, flush: true);
  try {
    tmp.renameSync(berkas.path);
  } on FileSystemException {
    berkas.writeAsStringSync(konten, flush: true);
    if (tmp.existsSync()) tmp.deleteSync();
  }
}
