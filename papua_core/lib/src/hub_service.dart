import 'api.dart';
import 'auth.dart';
import 'models.dart';
import 'mutex.dart';

/// Hub kecamatan (VSAT + server lokal): store-and-forward yang tahan putus daya,
/// menyimpan cache sesi terautentikasi perangkat, dan aman dari race condition.
class HubService {
  final String id;
  final CloudApi upstream;
  final CloudApi Function(SesiPerangkat? sesi)? buatUpstream;
  final DateTime Function() clock;
  final void Function()? onChanged;

  /// Antrean per perangkat, urutan dipertahankan.
  final Map<String, _Antrean> _antrean = {};

  /// Respons terakhir dari cloud per perangkat (warga, transaksi, konfirmasi).
  final Map<String, SyncResponse> _cache = {};

  /// Penolakan permanen dari cloud yang belum disampaikan ke perangkat.
  final Map<String, Map<String, String>> _ditolak = {};

  /// ID yang sudah selesai diproses di cloud (diterima/duplikat/ditolak permanen).
  final Set<String> _sudahDiteruskan = {};

  /// Cache sesi perangkat terverifikasi dari cloud (kunci: token sesi).
  final Map<String, SesiPerangkat> _sesi = {};

  /// Token terakhir per perangkatId untuk meneruskan antrean ke cloud.
  final Map<String, String> _tokenPerangkat = {};

  MasterData? _master;
  DateTime? terakhirTeruskan;
  bool _sedangMeneruskan = false;

  /// Antrean kunci penulisan asinkron untuk mencegah race condition antrean & disk.
  final AsyncMutex writeLock = AsyncMutex();

  HubService(
    this.id,
    this.upstream, {
    this.buatUpstream,
    DateTime Function()? clock,
    this.onChanged,
  }) : clock = clock ?? DateTime.now;

  int get jumlahAntrean =>
      _antrean.values.fold(0, (s, a) => s + a.catatan.length);

  bool get sedangMeneruskan => _sedangMeneruskan;

  /// Mengambil data master: coba ke upstream bila perlu, fallback ke cache lokal
  /// agar hub tetap jalan saat VSAT/cloud sedang offline.
  Future<MasterData> master() async {
    try {
      final segar = await upstream.master();
      _master = segar;
      onChanged?.call();
      return segar;
    } catch (_) {
      if (_master != null) return _master!;
      throw const ApiException(
          'Hub belum memiliki data master dan belum bisa menghubungi cloud');
    }
  }

  /// Meneruskan login PIN ke cloud dan menyimpan sesi di cache hub untuk sinkron offline.
  Future<SesiPerangkat> masuk({
    required Peran peran,
    required String pemilikId,
    required String perangkatId,
    required String pin,
  }) =>
      writeLock.jalankan(() async {
        final sesi = await upstream.masuk(
          peran: peran,
          pemilikId: pemilikId,
          perangkatId: perangkatId,
          pin: pin,
        );
        _sesi[sesi.token] = sesi;
        _tokenPerangkat[sesi.perangkatId] = sesi.token;
        onChanged?.call();
        return sesi;
      });

  /// Memvalidasi token sesi + ID perangkat + TTL di cache hub (dan status aktif master).
  SesiPerangkat? validasiSesi(String? token, String? perangkatId) {
    if (token == null ||
        token.isEmpty ||
        perangkatId == null ||
        perangkatId.trim().isEmpty) {
      return null;
    }
    final devId = perangkatId.trim();
    final sekarang = clock();
    String? tokenKedaluwarsa;
    SesiPerangkat? ditemukan;
    for (final entry in _sesi.entries) {
      if (samaKonstan(entry.key, token) &&
          samaKonstan(entry.value.perangkatId, devId)) {
        final s = entry.value;
        if (s.sudahKedaluwarsa(sekarang)) {
          tokenKedaluwarsa = entry.key;
          break;
        }
        final m = _master;
        if (m != null) {
          if (s.peran == Peran.agen &&
              !(m.agenById[s.pemilikId]?.aktif ?? false)) {
            return null;
          }
          if (s.peran == Peran.toko &&
              !(m.tokoById[s.pemilikId]?.aktif ?? false)) {
            return null;
          }
        }
        ditemukan = s;
        break;
      }
    }
    if (tokenKedaluwarsa != null) {
      final s = _sesi.remove(tokenKedaluwarsa);
      if (s != null && _tokenPerangkat[s.perangkatId] == tokenKedaluwarsa) {
        _tokenPerangkat.remove(s.perangkatId);
      }
      onChanged?.call();
      return null;
    }
    return ditemukan;
  }

  Future<void> keluarSesi(String token) => writeLock.jalankan(() async {
        final s = _sesi.remove(token);
        if (s != null && _tokenPerangkat[s.perangkatId] == token) {
          _tokenPerangkat.remove(s.perangkatId);
        }
        try {
          await upstream.keluarSesi(token);
        } catch (_) {}
        onChanged?.call();
      });

  Future<SyncResponse> sinkron(SyncRequest req) => writeLock.jalankan(() async {
        final a = _antrean.putIfAbsent(req.perangkatId, () => _Antrean(req));
        a.req = req;
        final diterima = <String>[];
        final duplikat = <String>[];
        for (final c in req.catatan) {
          if (_sudahDiteruskan.contains(c.id) ||
              a.catatan.any((x) => x.id == c.id)) {
            duplikat.add(c.id);
          } else {
            a.catatan.add(c);
            diterima.add(c.id);
          }
        }
        if (_master == null) {
          try {
            _master = await upstream.master();
          } catch (_) {
            onChanged?.call();
            throw const ApiException(
                'Data disimpan di hub, tetapi hub belum memiliki data master dari cloud');
          }
        }
        final cache = _cache[req.perangkatId];
        final ditolak = _ditolak.remove(req.perangkatId) ?? {};
        onChanged?.call();
        return SyncResponse(
          diterima: diterima,
          duplikat: duplikat,
          ditolak: ditolak,
          tujuan: 'hub',
          master: _master!,
          warga: cache?.warga ?? const [],
          transaksi: cache?.transaksi ?? const [],
          konfirmasi: cache?.konfirmasi ?? const [],
          waktuServer: clock(),
        );
      });

  /// Meneruskan semua antrean ke cloud secara aman (anti-overlap & tidak
  /// menghapus catatan baru yang datang selama pengiriman berlangsung).
  Future<int> teruskan() async {
    if (_sedangMeneruskan) return 0;
    _sedangMeneruskan = true;
    var n = 0;
    try {
      final daftar = await writeLock.jalankan(() => _antrean.entries.toList());
      for (final e in daftar) {
        final a = e.value;
        final dikirim =
            await writeLock.jalankan(() => List<CatatanSinkron>.of(a.catatan));
        final req = SyncRequest(
          perangkatId: a.req.perangkatId,
          peran: a.req.peran,
          pemilikId: a.req.pemilikId,
          catatan: dikirim,
          waktuPerangkat: a.req.waktuPerangkat,
        );
        final tok = _tokenPerangkat[a.req.perangkatId];
        final sesi = tok == null ? null : _sesi[tok];
        final client = buatUpstream != null ? buatUpstream!(sesi) : upstream;
        final SyncResponse res;
        try {
          res = await client.sinkron(req);
        } on ApiException catch (err) {
          if (err.statusCode == 401 || err.statusCode == 403) {
            await writeLock.jalankan(() {
              // Sesi perangkat ini dicabut (PIN diubah / akun non-aktif / kedaluwarsa):
              // bersihkan cache sesi lokal agar tidak memblokir antrean perangkat lain.
              if (tok != null) _sesi.remove(tok);
              _tokenPerangkat.remove(a.req.perangkatId);
              onChanged?.call();
            });
            continue;
          }
          rethrow;
        }
        await writeLock.jalankan(() {
          final selesai = <String>{
            ...res.diterima,
            ...res.duplikat,
            ...res.ditolak.keys,
          };
          n += res.diterima.length;
          _sudahDiteruskan.addAll(selesai);
          a.catatan.removeWhere((c) => selesai.contains(c.id));
          _cache[e.key] = res;
          _master = res.master;
          if (res.ditolak.isNotEmpty) {
            (_ditolak[e.key] ??= {}).addAll(res.ditolak);
          }
          if (tok != null && sesi != null) {
            _sesi[tok] = sesi.perpanjang(clock());
          }
          onChanged?.call();
        });
      }
      if (_antrean.isEmpty || _master == null) {
        final segar = await upstream.master();
        await writeLock.jalankan(() {
          _master = segar;
        });
      }
      await writeLock.jalankan(() {
        terakhirTeruskan = clock();
        onChanged?.call();
      });
      return n;
    } finally {
      _sedangMeneruskan = false;
    }
  }

  /// Serialisasi seluruh state hub untuk persistensi ke disk (tahan mati listrik).
  Map<String, Object?> toJson() => {
        'id': id,
        'master': _master?.toJson(),
        'terakhirTeruskan': terakhirTeruskan?.toIso8601String(),
        'sudahDiteruskan': _sudahDiteruskan.toList(),
        'ditolak': _ditolak,
        'cache': _cache.map((k, v) => MapEntry(k, v.toJson())),
        'sesi': _sesi.values.map((s) => s.toJson()).toList(),
        'tokenPerangkat': _tokenPerangkat,
        'antrean': _antrean.map((k, a) => MapEntry(k, {
              'req': a.req.toJson(),
              'catatan': a.catatan.map((c) => c.toJson()).toList(),
            })),
      };

  /// Memuat state hub dari JSON disk.
  factory HubService.fromJson(
    Map<String, Object?> j,
    CloudApi upstream, {
    CloudApi Function(SesiPerangkat? sesi)? buatUpstream,
    DateTime Function()? clock,
    void Function()? onChanged,
  }) {
    final hub = HubService(
      j['id'] as String? ?? 'HUB-01',
      upstream,
      buatUpstream: buatUpstream,
      clock: clock,
      onChanged: onChanged,
    );
    if (j['master'] is Map) {
      hub._master =
          MasterData.fromJson((j['master'] as Map).cast<String, Object?>());
    }
    if (j['terakhirTeruskan'] is String) {
      hub.terakhirTeruskan = DateTime.tryParse(j['terakhirTeruskan'] as String);
    }
    if (j['sudahDiteruskan'] is List) {
      hub._sudahDiteruskan
          .addAll((j['sudahDiteruskan'] as List).cast<String>());
    }
    if (j['ditolak'] is Map) {
      for (final e in (j['ditolak'] as Map).entries) {
        if (e.value is Map) {
          hub._ditolak['${e.key}'] =
              (e.value as Map).map((k, v) => MapEntry('$k', '$v'));
        }
      }
    }
    if (j['cache'] is Map) {
      for (final e in (j['cache'] as Map).entries) {
        if (e.value is Map) {
          hub._cache['${e.key}'] = SyncResponse.fromJson(
              (e.value as Map).cast<String, Object?>());
        }
      }
    }
    if (j['sesi'] is List) {
      for (final raw in j['sesi'] as List) {
        if (raw is Map) {
          final s = SesiPerangkat.fromJson(raw.cast<String, Object?>());
          hub._sesi[s.token] = s;
        }
      }
    }
    if (j['tokenPerangkat'] is Map) {
      for (final e in (j['tokenPerangkat'] as Map).entries) {
        if (e.value is String) {
          hub._tokenPerangkat['${e.key}'] = e.value as String;
        }
      }
    }
    if (j['antrean'] is Map) {
      for (final e in (j['antrean'] as Map).entries) {
        if (e.value is Map) {
          final m = (e.value as Map).cast<String, Object?>();
          final req = SyncRequest.fromJson(
              (m['req'] as Map).cast<String, Object?>());
          final a = _Antrean(req);
          for (final raw in (m['catatan'] as List? ?? const [])) {
            a.catatan.add(
                CatatanSinkron.fromJson((raw as Map).cast<String, Object?>()));
          }
          hub._antrean['${e.key}'] = a;
        }
      }
    }
    return hub;
  }
}

class _Antrean {
  SyncRequest req;
  final List<CatatanSinkron> catatan = [];
  _Antrean(this.req);
}
