import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:papua_core/papua_core.dart';

import '../data/local_store.dart';

/// Aktifkan saat build APK operasional lapangan:
///   flutter build apk --release --dart-define=MODE_PRODUKSI=true
const bool modeProduksi =
    bool.fromEnvironment('MODE_PRODUKSI', defaultValue: false);

/// Cara aplikasi terhubung ke cloud/hub.
enum ModeKoneksi { demo, server }

class HasilSinkron {
  final int terkirim;
  final int duplikat;
  final Map<String, String> ditolak;
  final Map<String, String> tunda;
  final String tujuan;
  final DateTime waktu;
  const HasilSinkron(
    this.terkirim,
    this.duplikat,
    this.ditolak,
    this.tujuan,
    this.waktu, {
    this.tunda = const {},
  });

  String get ringkas {
    final b = StringBuffer('$terkirim catatan terkirim ke $tujuan');
    if (duplikat > 0) b.write(', $duplikat kiriman ulang diabaikan');
    if (tunda.isNotEmpty) {
      b.write(', ${tunda.length} ditunda (akan dicoba ulang)');
    }
    if (ditolak.isNotEmpty) b.write(', ${ditolak.length} ditolak');
    return b.toString();
  }

  Map<String, Object?> toJson() => {
        'terkirim': terkirim,
        'duplikat': duplikat,
        'ditolak': ditolak,
        'tunda': tunda,
        'tujuan': tujuan,
        'waktu': waktu.toIso8601String(),
      };
  factory HasilSinkron.fromJson(Map<String, Object?> j) => HasilSinkron(
        (j['terkirim'] as num).round(),
        (j['duplikat'] as num).round(),
        (j['ditolak'] as Map? ?? const {}).map((k, v) => MapEntry('$k', '$v')),
        j['tujuan'] as String,
        DateTime.parse(j['waktu'] as String),
        tunda:
            (j['tunda'] as Map? ?? const {}).map((k, v) => MapEntry('$k', '$v')),
      );
}

class SinkronGagal implements Exception {
  final String pesan;
  const SinkronGagal(this.pesan);
  @override
  String toString() => pesan;
}

/// Batas offline sesuai kebutuhan nonfungsional: tetap jalan 7 hari.
const batasOfflineHari = 7;

class AppState extends ChangeNotifier {
  final LocalStore store;
  final Random _acak = Random.secure();
  AppState(this.store);

  // ------------------------------------------------------------ pengaturan & sesi
  ModeKoneksi mode = modeProduksi ? ModeKoneksi.server : ModeKoneksi.demo;
  String url = 'http://192.168.43.1:8080';
  String kunci = '';
  String printerHost = '';
  int printerPort = 9100;
  Peran? peran;
  String? pemilikId;

  /// Token sesi terverifikasi PIN dari server lokal/cloud (dikirim lewat Bearer).
  String? tokenSesi;

  /// Hash PBKDF2 PIN lokal untuk verifikasi ganti peran dan Auto-Lock offline.
  String? _pinHashLokal;

  /// Kunci HMAC-SHA256 per perangkat dari server untuk menandatangani paket `.plg`.
  String? _kunciEstafet;

  /// Salt privasi lokal perangkat (tidak pernah dikirim ke server) untuk
  /// membuktikan keaslian identitas warga tanpa membuka data pribadi.
  String? _saltPrivasi;

  /// Batas waktu latar belakang sebelum aplikasi mengunci layar otomatis dengan PIN.
  static const durasiAutoLock = Duration(minutes: 15);

  /// Status layar terkunci oleh Auto-Lock PIN (memerlukan verifikasi PIN lokal).
  bool terkunci = false;
  DateTime? _waktuLatarBelakang;

  /// Ringkasan error tak terduga terakhir yang disimpan secara lokal untuk diagnosis.
  String? galatFatalTerakhir;

  /// Demo: ada sinyal di kampung atau tidak.
  bool sinyal = true;

  /// Demo: hub meneruskan ke cloud segera setelah menerima data.
  bool hubOtomatis = true;

  /// Demo: jam simulasi dimajukan sekian hari.
  int offsetHari = 0;

  // ------------------------------------------------------------ koneksi HTTP & master
  HttpCloudApi? _httpApi;
  String? _httpUrl;
  String? _httpKunci;

  /// Master & status PIN terakhir yang diambil dari server (dipakai di SetupScreen).
  MasterData? masterServer;
  StatusAuth? statusAuthServer;
  String? infoServer;
  bool sedangCekServer = false;
  String? galatServer;

  // ------------------------------------------------------------ demo backend
  CloudService? _cloud;
  HubService? _hub;
  Timer? _simpanCloud;

  // ------------------------------------------------------------ data perangkat
  MasterData? master;
  List<Warga> _wargaServer = [];
  List<Transaksi> _txServer = [];
  List<Konfirmasi> _konfServer = [];
  List<PenyerahanTunai> _serahTunaiServer = [];
  List<CatatanSinkron> outbox = [];

  /// Catatan yang sudah diterima Hub lokal tapi belum dikonfirmasi sampai Cloud.
  List<CatatanSinkron> _diHub = [];
  DateTime? terakhirSinkron;
  List<HasilSinkron> riwayatSinkron = [];
  bool sedangSinkron = false;
  String? galatSinkronTerakhir;

  DateTime get now => DateTime.now().add(Duration(days: offsetHari));
  String get perangkatId => 'HP-${pemilikId ?? '-'}';
  bool get siap =>
      peran != null &&
      pemilikId != null &&
      (tokenSesi != null && tokenSesi!.isNotEmpty);
  bool get punyaPinLokal => _pinHashLokal != null && _pinHashLokal!.isNotEmpty;
  int get antreanHub => _hub?.jumlahAntrean ?? 0;
  int get menungguCloudLokal => _diHub.length;
  DateTime? get hubTerakhirTeruskan => _hub?.terakhirTeruskan;

  /// Master yang tersedia untuk SetupScreen (tidak hardcode seed di mode server).
  MasterData? get masterTersedia {
    if (mode == ModeKoneksi.server) return masterServer ?? master;
    if (_cloud != null) {
      final st = _cloud!.state;
      return MasterData(
        kampung: st.kampung,
        barang: st.barang,
        agen: st.agen,
        toko: st.toko,
        tarif: st.tarifAktif,
      );
    }
    return master;
  }

  /// Status PIN perangkat yang tersedia di SetupScreen & MasterTab.
  bool get serverTerhubung => masterServer != null && galatServer == null;

  StatusAuth? get statusAuthTersedia {
    if (mode == ModeKoneksi.server) return statusAuthServer;
    if (_cloud != null) {
      final st = _cloud!.state;
      return StatusAuth(
        kantorTerdaftar:
            st.pinHash.containsKey(kunciPinPeran(Peran.manajer, idAkunManajer)) ||
                st.pinHash.containsKey('kantor:KANTOR'),
        pinAktif: {for (final k in st.pinHash.keys) k: true},
      );
    }
    return null;
  }

  /// Satu instance HttpCloudApi dipakai ulang agar tidak membocorkan soket,
  /// selalu menyertakan token sesi dan `X-Perangkat-Id`.
  HttpCloudApi _ambilHttpApi() {
    final k = kunci.trim();
    final u = url.trim();
    if (_httpApi == null || _httpUrl != u || _httpKunci != k) {
      _httpApi?.close();
      _httpUrl = u;
      _httpKunci = k;
      _httpApi = HttpCloudApi(
        u,
        kunci: k.isEmpty ? null : k,
        tokenSesi: tokenSesi,
        perangkatId: pemilikId == null ? null : perangkatId,
      );
    } else {
      _httpApi!.aturSesi(
        token: tokenSesi,
        idPerangkat: pemilikId == null ? null : perangkatId,
      );
    }
    return _httpApi!;
  }

  /// API cloud untuk dashboard kantor dan manajemen master data.
  CloudApi get cloudApi =>
      mode == ModeKoneksi.demo ? _cloud! : _ambilHttpApi();

  @override
  void dispose() {
    _simpanCloud?.cancel();
    _httpApi?.close();
    super.dispose();
  }

  // ------------------------------------------------------------ mulai

  Future<void> muat() async {
    try {
      final s = await store.bacaMap('pengaturan');
      if (s != null) {
        final savedMode = s['mode'] as String?;
        if (!modeProduksi && savedMode != null) {
          mode = ModeKoneksi.values
                  .where((m) => m.name == savedMode)
                  .firstOrNull ??
              ModeKoneksi.demo;
        }
        url = s['url'] as String? ?? url;
        kunci = s['kunci'] as String? ?? '';
        printerHost = s['printerHost'] as String? ?? '';
        printerPort = (s['printerPort'] as int?) ?? 9100;
        final savedPeran = s['peran'] as String?;
        peran = savedPeran == null
            ? null
            : (savedPeran == 'kantor'
                ? Peran.manajer
                : Peran.values.where((p) => p.name == savedPeran).firstOrNull);
        pemilikId = s['pemilikId'] as String?;
        tokenSesi = s['tokenSesi'] as String?;
        _pinHashLokal = s['pinHashLokal'] as String?;
        _kunciEstafet = s['kunciEstafet'] as String?;
        _saltPrivasi = s['saltPrivasi'] as String?;
        // Selalu kunci layar saat cold-start bila perangkat sudah login ber-PIN
        // agar Auto-Lock tidak bisa dilewati dengan menutup paksa (force-close) aplikasi.
        if (siap && punyaPinLokal) {
          terkunci = true;
        }
        sinyal = s['sinyal'] as bool? ?? true;
        hubOtomatis = s['hubOtomatis'] as bool? ?? true;
        offsetHari = s['offsetHari'] as int? ?? 0;
      }
      final rawMaster = await store.bacaMap('master_server');
      if (rawMaster != null) {
        masterServer = MasterData.fromJson(rawMaster);
      }
      final rawAuth = await store.bacaMap('auth_server');
      if (rawAuth != null) {
        statusAuthServer = StatusAuth.fromJson(rawAuth);
      }
      final rawGalat = await store.baca('galat_fatal_terakhir');
      if (rawGalat is String && rawGalat.isNotEmpty) {
        galatFatalTerakhir = rawGalat;
      }
    } catch (_) {
      peran = null;
      pemilikId = null;
      tokenSesi = null;
      _pinHashLokal = null;
    }
    if (modeProduksi) mode = ModeKoneksi.server;
    await _siapkanDemo();
    if (siap) await _muatPerangkat();
    notifyListeners();
  }

  Future<void> _simpanPengaturan() => store.tulis('pengaturan', {
        'mode': mode.name,
        'url': url,
        'kunci': kunci,
        'printerHost': printerHost,
        'printerPort': printerPort,
        'peran': peran?.name,
        'pemilikId': pemilikId,
        'tokenSesi': tokenSesi,
        'pinHashLokal': _pinHashLokal,
        'kunciEstafet': _kunciEstafet,
        'saltPrivasi': _saltPrivasi,
        'sinyal': sinyal,
        'hubOtomatis': hubOtomatis,
        'offsetHari': offsetHari,
      });

  Future<void> _siapkanDemo() async {
    if (mode != ModeKoneksi.demo) return;
    if (_cloud != null) return;
    CloudState state;
    try {
      final raw = await store.baca('demo_cloud');
      state = raw == null
          ? buatDataContoh(now)
          : CloudState.fromJson((jsonDecode(raw as String) as Map).cast());
    } catch (_) {
      state = buatDataContoh(now);
    }
    // Pastikan data demo lama tetap punya PIN demo untuk seluruh peran (termasuk 4 peran kantor).
    final hDemo = hashPin(pinDemoDefault);
    for (final (p, id, _) in daftarAkunKantorDefault) {
      state.pinHash.putIfAbsent(kunciPinPeran(p, id), () => hDemo);
    }
    for (final a in state.agen) {
      state.pinHash.putIfAbsent(kunciPinPeran(Peran.agen, a.id), () => hDemo);
    }
    for (final t in state.toko) {
      state.pinHash.putIfAbsent(kunciPinPeran(Peran.toko, t.id), () => hDemo);
    }
    _cloud =
        CloudService(state, clock: () => now, onChanged: _jadwalSimpanCloud);
    _hub = HubService('HUB-DEMO', _cloud!, clock: () => now);
    _cloud!.antreanHub = () => _hub!.jumlahAntrean;
    if (await store.baca('demo_cloud') == null) await _simpanCloudSekarang();
  }

  void _jadwalSimpanCloud() {
    _simpanCloud?.cancel();
    _simpanCloud = Timer(const Duration(milliseconds: 300), _simpanCloudSekarang);
  }

  Future<void> _simpanCloudSekarang() async {
    final c = _cloud;
    if (c == null) return;
    await store.tulis('demo_cloud', jsonEncode(c.state.toJson()));
  }

  Future<void> aturKoneksi(ModeKoneksi m, {String? url, String? kunci}) async {
    mode = modeProduksi ? ModeKoneksi.server : m;
    if (url != null) this.url = url.trim();
    if (kunci != null) this.kunci = kunci.trim();
    galatServer = null;
    await _simpanPengaturan();
    await _siapkanDemo();
    notifyListeners();
  }

  Future<void> aturPrinter(String host, int port) async {
    printerHost = host.trim();
    printerPort = port;
    await _simpanPengaturan();
    notifyListeners();
  }

  /// Menghubungi server lokal (Wi-Fi/Hotspot) untuk verifikasi, mengunduh
  /// daftar agen/toko/kampung/barang/tarif, dan memeriksa status PIN.
  Future<void> cekServerDanMuatMaster() async {
    if (sedangCekServer) return;
    sedangCekServer = true;
    galatServer = null;
    notifyListeners();
    try {
      final u = url.trim();
      final parsed = Uri.tryParse(u);
      if (parsed == null ||
          !(parsed.scheme == 'http' || parsed.scheme == 'https') ||
          parsed.host.isEmpty) {
        throw const ApiException(
            'URL tidak valid. Contoh: http://192.168.43.1:8080');
      }
      final api = _ambilHttpApi();
      final st = await api.status();
      final m = await api.master();
      final auth = await api.statusAuth();
      masterServer = m;
      statusAuthServer = auth;
      final modeSrv = st['mode'] ?? 'server';
      infoServer =
          'Terhubung ke $modeSrv (${m.agen.length} agen, ${m.toko.length} toko)';
      await store.tulis('master_server', m.toJson());
      await store.tulis('auth_server', auth.toJson());
    } on ApiException catch (e) {
      galatServer = e.pesan;
      infoServer = null;
    } catch (e) {
      galatServer = 'Gagal terhubung: $e';
      infoServer = null;
    } finally {
      sedangCekServer = false;
      notifyListeners();
    }
  }

  /// Menyegarkan cache master & status PIN setelah Admin Kantor mengubah data master.
  Future<void> segarkanMasterLokal() async {
    try {
      final m = await cloudApi.master();
      final auth = await cloudApi.statusAuth();
      master = m;
      if (mode == ModeKoneksi.server) {
        masterServer = m;
        statusAuthServer = auth;
        await store.tulis('master_server', m.toJson());
        await store.tulis('auth_server', auth.toJson());
      }
      notifyListeners();
    } catch (_) {}
  }

  // ------------------------------------------------------------ autentikasi PIN

  /// Klaim pertama kali untuk membuat PIN Admin Kantor di server produksi baru.
  Future<void> klaimKantorDenganPin(String pin) async {
    if (sedangSinkron) return;
    final devId = 'HP-$idAkunManajer';
    final sesi = await cloudApi.klaimKantor(perangkatId: devId, pin: pin);
    await _aktifkanSesi(sesi, pin);
  }

  /// Masuk dengan ID Pengguna + PIN (server otomatis mengenali peran).
  Future<void> masukDenganIdPin(String idPengguna, String pin) async {
    if (sedangSinkron) return;
    final idBersih = idPengguna.trim().toUpperCase();
    final devId = 'HP-$idBersih';
    final sesi = await cloudApi.masuk(
      pemilikId: idBersih,
      perangkatId: devId,
      pin: pin,
    );
    await _aktifkanSesi(sesi, pin);
  }

  /// Masuk dengan peran eksplisit + ID + PIN (kompatibel untuk pengujian & migrasi).
  Future<void> masukDenganPin(Peran p, String id, String pin) async {
    if (sedangSinkron) return;
    final idBersih = (p == Peran.manajer &&
            (id.trim().isEmpty || id.trim().toUpperCase() == 'KANTOR'))
        ? idAkunManajer
        : id.trim().toUpperCase();
    final devId = 'HP-$idBersih';
    final sesi = await cloudApi.masuk(
      peran: p,
      pemilikId: idBersih,
      perangkatId: devId,
      pin: pin,
    );
    await _aktifkanSesi(sesi, pin);
  }

  Future<void> _aktifkanSesi(SesiPerangkat sesi, String pin) async {
    peran = sesi.peran;
    pemilikId = sesi.pemilikId;
    tokenSesi = sesi.token;
    _pinHashLokal = hashPin(pin);
    _kunciEstafet = sesi.kunciEstafet;
    terkunci = false;
    _waktuLatarBelakang = null;
    if (mode == ModeKoneksi.server) {
      _ambilHttpApi(); // sinkronkan token & X-Perangkat-Id
    }
    await _simpanPengaturan();
    await _muatPerangkat();
    if (mode == ModeKoneksi.demo && !sesi.peran.adalahKantor && master == null) {
      final res = await _cloud!.sinkron(SyncRequest(
        perangkatId: perangkatId,
        peran: sesi.peran,
        pemilikId: sesi.pemilikId,
        catatan: const [],
        waktuPerangkat: now,
      ));
      master = res.master;
      _wargaServer = res.warga;
      _txServer = res.transaksi;
      _konfServer = res.konfirmasi;
      _serahTunaiServer = res.serahTunai;
      terakhirSinkron = now;
      await _simpanPerangkat();
    } else if (master == null &&
        mode == ModeKoneksi.server &&
        masterServer != null &&
        !sesi.peran.adalahKantor) {
      master = masterServer;
      await _simpanPerangkat();
    }
    if (mode == ModeKoneksi.server) {
      try {
        statusAuthServer = await _ambilHttpApi().statusAuth();
        await store.tulis('auth_server', statusAuthServer!.toJson());
      } catch (_) {}
    }
    notifyListeners();
    if (mode == ModeKoneksi.server && !sesi.peran.adalahKantor) {
      unawaited(sinkron().then<void>((_) {}, onError: (_) {}));
    }
  }

  /// Memverifikasi PIN perangkat aktif secara lokal (bekerja penuh saat offline).
  bool verifikasiPinAktif(String pin) {
    final h = _pinHashLokal;
    if (h == null || h.isEmpty) return false;
    return verifikasiPin(pin, h);
  }

  /// Memperbarui hash PIN lokal saat Admin Kantor mengganti PIN-nya sendiri.
  Future<void> perbaruiPinLokalSetelahUbah(String pinBaru) async {
    _pinHashLokal = hashPin(pinBaru);
    await _simpanPengaturan();
  }

  /// Keluar dari peran aktif dan mencabut token sesi di server bila terjangkau.
  Future<void> keluar() async {
    if (sedangSinkron) return;
    final tok = tokenSesi;
    final api = (tok != null && tok.isNotEmpty) ? cloudApi : null;
    peran = null;
    pemilikId = null;
    tokenSesi = null;
    _pinHashLokal = null;
    _kunciEstafet = null;
    terkunci = false;
    _waktuLatarBelakang = null;
    _httpApi?.aturSesi(token: null, idPerangkat: null);
    await _simpanPengaturan();
    notifyListeners();
    if (api != null && tok != null && tok.isNotEmpty) {
      unawaited(
        api.keluarSesi(tok).timeout(const Duration(seconds: 2)).then<void>(
              (_) {},
              onError: (_) {},
            ),
      );
    }
  }

  /// Mencatat waktu saat aplikasi masuk ke latar belakang (background).
  void catatMasukLatarBelakang([DateTime? sekarang]) {
    if (!siap || !punyaPinLokal) return;
    _waktuLatarBelakang ??= sekarang ?? DateTime.now();
  }

  /// Memeriksa apakah durasi background melebihi [durasiAutoLock] (15 menit).
  /// Jika ya, mengunci layar secara otomatis menggunakan PIN lokal (offline).
  void periksaAutoLock([DateTime? sekarang]) {
    final awal = _waktuLatarBelakang;
    if (awal == null) return;
    _waktuLatarBelakang = null;
    if (!siap || !punyaPinLokal) return;
    final selisih = (sekarang ?? DateTime.now()).difference(awal);
    if (selisih >= durasiAutoLock) {
      terkunci = true;
      notifyListeners();
    }
  }

  /// Membuka kunci Auto-Lock secara offline menggunakan hash PBKDF2 PIN lokal.
  bool bukaKunciDenganPin(String pin) {
    if (!terkunci) return true;
    final hash = _pinHashLokal;
    if (hash == null || hash.isEmpty) {
      terkunci = false;
      notifyListeners();
      return true;
    }
    if (!verifikasiPin(pin.trim(), hash)) return false;
    terkunci = false;
    _waktuLatarBelakang = null;
    notifyListeners();
    return true;
  }

  /// Menyimpan ringkasan error tak terduga terakhir di Sembast lokal untuk diagnosis lapangan.
  Future<void> simpanGalatFatal(String ringkasan) async {
    final bersih = ringkasan.replaceAll(
      RegExp(
        r'(pin|pinBaru|token|authorization)\s*[:=]\s*\S+',
        caseSensitive: false,
      ),
      '[REDACTED]',
    );
    final pendek =
        bersih.length > 1000 ? '${bersih.substring(0, 1000)}...' : bersih;
    final isi = '[${DateTime.now().toIso8601String()}] $pendek';
    galatFatalTerakhir = isi;
    try {
      await store.tulis('galat_fatal_terakhir', isi);
    } catch (_) {}
  }

  // ------------------------------------------------------------ data perangkat

  Future<void> _muatPerangkat() async {
    final devId = perangkatId;
    try {
      final d = await store.bacaMap('dev_$devId');
      List<T> l<T>(String k, T Function(Map<String, Object?>) f) =>
          (d?[k] as List? ?? const [])
              .map((e) => f((e as Map).cast<String, Object?>()))
              .toList();
      master = d?['master'] == null
          ? null
          : MasterData.fromJson((d!['master'] as Map).cast<String, Object?>());
      _wargaServer = l('warga', Warga.fromJson);
      _txServer = l('transaksi', Transaksi.fromJson);
      _konfServer = l('konfirmasi', Konfirmasi.fromJson);
      _serahTunaiServer = l('serahTunai', PenyerahanTunai.fromJson);
      _diHub = l('diHub', CatatanSinkron.fromJson);
      riwayatSinkron = l('riwayat', HasilSinkron.fromJson);
      terakhirSinkron = d?['terakhirSinkron'] == null
          ? null
          : DateTime.parse(d!['terakhirSinkron'] as String);
    } catch (_) {
      master = null;
      _wargaServer = [];
      _txServer = [];
      _konfServer = [];
      _serahTunaiServer = [];
      _diHub = [];
      riwayatSinkron = [];
      terakhirSinkron = null;
    }
    outbox = await store.outbox(devId);
  }

  Map<String, Object?> _petaPerangkat() => {
        'master': master?.toJson(),
        'warga': _wargaServer.map((e) => e.toJson()).toList(),
        'transaksi': _txServer.map((e) => e.toJson()).toList(),
        'konfirmasi': _konfServer.map((e) => e.toJson()).toList(),
        'serahTunai': _serahTunaiServer.map((e) => e.toJson()).toList(),
        'diHub': _diHub.map((e) => e.toJson()).toList(),
        'riwayat': riwayatSinkron.map((e) => e.toJson()).toList(),
        'terakhirSinkron': terakhirSinkron?.toIso8601String(),
      };

  Future<void> _simpanPerangkat() =>
      store.tulis('dev_$perangkatId', _petaPerangkat());

  int? get hariTanpaSinkron {
    final acuan = terakhirSinkron ??
        (outbox.isEmpty ? null : _waktuCatatan(outbox.first));
    return acuan == null ? null : now.difference(acuan).inHours ~/ 24;
  }

  DateTime? _waktuCatatan(CatatanSinkron c) {
    final v = c.data['dibuat'] ?? c.data['dipindai'];
    return v == null ? null : DateTime.tryParse('$v');
  }

  Set<String> get _idOutbox => outbox.map((c) => c.id).toSet();
  bool belumTerkirim(String id) => _idOutbox.contains(id);

  Iterable<CatatanSinkron> get _overlayLokal => [..._diHub, ...outbox];

  List<Warga> get warga {
    final lokal = _overlayLokal
        .where((c) => c.tipe == 'warga')
        .map((c) => Warga.fromJson(c.data));
    final m = {for (final w in _wargaServer) w.id: w};
    for (final w in lokal) {
      m[w.id] = w;
    }
    return m.values.toList()..sort((a, b) => a.nama.compareTo(b.nama));
  }

  Set<String> get _dibatalkanLokal => _overlayLokal
      .where((c) => c.tipe == 'pembatalan')
      .map((c) => c.data['transaksiId'] as String)
      .toSet();

  List<Transaksi> get transaksi {
    final m = {for (final t in _txServer) t.id: t};
    for (final c in _overlayLokal.where((c) => c.tipe == 'transaksi')) {
      m[c.id] = Transaksi.fromJson(c.data);
    }
    final batal = _dibatalkanLokal;
    return m.values
        .map((t) => batal.contains(t.id)
            ? t.copyWith(status: StatusTransaksi.dibatalkan)
            : t)
        .toList()
      ..sort((a, b) => b.dibuat.compareTo(a.dibuat));
  }

  /// Toko: kiriman ke toko ini beserta konfirmasinya (bila ada).
  Map<String, Konfirmasi> get konfirmasiToko {
    final m = {for (final k in _konfServer) k.kirimanId: k};
    for (final c in _overlayLokal.where((c) => c.tipe == 'konfirmasi')) {
      final k = Konfirmasi.fromJson(c.data);
      m[k.kirimanId] = k;
    }
    return m;
  }

  // ------------------------------------------------------------ aksi agen

  /// Daftar tugas serah terima uang tunai untuk agen ini (menggabungkan cache
  /// server dengan konfirmasi offline yang sedang mengantre di outbox).
  List<PenyerahanTunai> get serahTunai {
    final map = <String, PenyerahanTunai>{
      for (final st in _serahTunaiServer) st.id: st,
    };
    for (final c in outbox) {
      if (c.tipe != 'serah_tunai') continue;
      try {
        final k = KonfirmasiSerahTunai.fromJson(c.data);
        final lama = map[k.id];
        if (lama != null) {
          map[k.id] = lama.copyWith(
            status: StatusSerahTunai.diserahkan,
            diserahkanPada: k.diserahkanPada,
            gps: k.gps,
            terverifikasiKode: k.kodeKonfirmasi.trim().isNotEmpty,
            catatan: k.catatan,
          );
        }
      } catch (_) {}
    }
    return map.values.toList()..sort((a, b) => b.dibuat.compareTo(a.dibuat));
  }

  String _cap(DateTime t) =>
      '${t.year}${_dua(t.month)}${_dua(t.day)}${_dua(t.hour)}${_dua(t.minute)}';

  String _acak4() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    return List.generate(4, (_) => chars[_acak.nextInt(chars.length)]).join();
  }

  Future<int> _nomorUrut() async {
    final key = 'seq_$perangkatId';
    final n = ((await store.baca(key)) as int? ?? 0) + 1;
    await store.tulis(key, n);
    return n;
  }

  Future<String> _pastikanSaltPrivasi() async {
    if (_saltPrivasi != null && _saltPrivasi!.isNotEmpty) return _saltPrivasi!;
    _saltPrivasi = buatTokenSesi();
    await _simpanPengaturan();
    return _saltPrivasi!;
  }

  /// Membuat bukti matematis keaslian identitas warga untuk suatu transaksi
  /// tanpa membuka KTP, nama lengkap, atau nomor HP warga.
  Future<BuktiZkp> buatBuktiKeaslianWarga(Warga w, String konteks) async {
    final salt = await _pastikanSaltPrivasi();
    final rahasia = ZkpSchnorr.turunkanRahasiaIdentitas(
      wargaId: w.id,
      nama: w.nama,
      hp: w.hp,
      saltRahasia: salt,
    );
    return ZkpSchnorr.buatBukti(rahasiaX: rahasia, konteks: konteks);
  }

  /// Memverifikasi bukti keaslian identitas warga tanpa memerlukan data pribadi.
  bool cekBuktiKeaslianWarga(BuktiZkp bukti, String konteks) =>
      ZkpSchnorr.verifikasi(bukti, konteksDiharapkan: konteks);

  Future<Warga> daftarWarga(
      {required String nama, required String kampungId, String? hp}) async {
    final n = await _nomorUrut();
    final id = 'W-$pemilikId-${_cap(now)}${n.toString().padLeft(3, '0')}-${_acak4()}';
    final namaBersih = nama.trim();
    final hpBersih = (hp == null || hp.trim().isEmpty) ? null : hp.trim();
    final salt = await _pastikanSaltPrivasi();
    final rahasia = ZkpSchnorr.turunkanRahasiaIdentitas(
      wargaId: id,
      nama: namaBersih,
      hp: hpBersih,
      saltRahasia: salt,
    );
    final w = Warga(
      id: id,
      nama: namaBersih,
      kampungId: kampungId,
      hp: hpBersih,
      agenId: pemilikId!,
      dibuat: now,
      komitmenPrivasi: ZkpSchnorr.buatKomitmenPublik(rahasia),
    );
    await _antre(CatatanSinkron(w.id, 'warga', w.toJson()));
    return w;
  }

  RincianTarif hitungTarif(List<ItemTransaksi> items, String kampungId) {
    final m = master!;
    return m.tarif.hitung(items, m.barangById, m.kampungById[kampungId]!);
  }

  Future<Transaksi> catatTransaksi({
    required JenisTransaksi jenis,
    required String kampungId,
    String? wargaId,
    String? tokoId,
    required List<ItemTransaksi> items,
    KoordinatGps? gps,
    String? fotoBase64,
  }) async {
    final n = await _nomorUrut();
    final t0 = now;
    final r = hitungTarif(items, kampungId);
    final t = Transaksi(
      id: '$pemilikId-${n.toString().padLeft(5, '0')}-${_cap(t0)}-${_acak4()}',
      jenis: jenis,
      agenId: pemilikId!,
      kampungId: kampungId,
      wargaId: wargaId,
      tokoId: tokoId,
      items: items,
      tarifVersi: r.versi,
      tarif: r.total,
      dibuat: t0,
      gps: gps?.sanitasi(),
      fotoBase64: sanitasiFotoBase64(fotoBase64),
    );
    await _antre(CatatanSinkron(t.id, 'transaksi', t.toJson()));
    return t;
  }

  Future<void> batalkan(Transaksi t, String alasan) async {
    if (belumTerkirim(t.id)) {
      await store.hapusOutbox(perangkatId, [t.id]);
      outbox = await store.outbox(perangkatId);
      notifyListeners();
      return;
    }
    final p = Pembatalan(
      id: 'BTL-${t.id}',
      transaksiId: t.id,
      alasan: alasan,
      olehAgen: pemilikId!,
      dibuat: now,
    );
    await _antre(CatatanSinkron(p.id, 'pembatalan', p.toJson()));
  }

  // ------------------------------------------------------------ aksi toko

  Future<Konfirmasi> konfirmasi({
    required String kirimanId,
    required bool sesuai,
    List<String> alasan = const [],
    KoordinatGps? gps,
    String? fotoBase64,
  }) async {
    final k = Konfirmasi(
      id: 'KF-$pemilikId-$kirimanId',
      kirimanId: kirimanId,
      tokoId: pemilikId!,
      sesuaiStandar: sesuai,
      alasan: alasan,
      dipindai: now,
      gps: gps?.sanitasi(),
      fotoBase64: sanitasiFotoBase64(fotoBase64),
    );
    await _antre(CatatanSinkron(k.id, 'konfirmasi', k.toJson()));
    return k;
  }

  /// Mencatat serah terima uang tunai dari Agen kepada Warga (100% offline-safe).
  /// Memverifikasi kode klaim 6-digit warga terhadap `kodeHash` secara lokal.
  Future<void> konfirmasiSerahTunai({
    required PenyerahanTunai target,
    required String kodeKonfirmasi,
    KoordinatGps? gps,
    String? fotoBase64,
    String? catatan,
  }) async {
    final kode = kodeKonfirmasi.trim();
    final punyaHp = target.hpWarga != null && target.hpWarga!.trim().isNotEmpty;
    final fotoBersih = sanitasiFotoBase64(fotoBase64);

    if (kode.isNotEmpty) {
      if (!target.cekKode(kode)) {
        throw const ApiException(
          'Kode klaim 6-digit warga salah. Minta warga membaca ulang kode dari SMS/voucher koperasi.',
        );
      }
    } else if (punyaHp) {
      throw const ApiException(
        'Warga memiliki nomor HP: wajib memasukkan kode klaim 6-digit yang dibacakan warga.',
      );
    } else if (fotoBersih == null) {
      throw const ApiException(
        'Warga tanpa nomor HP wajib melampirkan foto bukti penyerahan uang tunai.',
      );
    }

    final payload = KonfirmasiSerahTunai(
      id: target.id,
      agenId: pemilikId!,
      diserahkanPada: now,
      kodeKonfirmasi: kode,
      gps: gps?.sanitasi(),
      fotoBase64: fotoBersih,
      catatan: catatan?.trim().isEmpty == true ? null : catatan?.trim(),
    );
    await _antre(CatatanSinkron(target.id, 'serah_tunai', payload.toJson()));
  }

  Future<void> _antre(CatatanSinkron c) async {
    await store.tambahOutbox(perangkatId, c);
    outbox = await store.outbox(perangkatId);
    notifyListeners();
  }

  // ------------------------------------------------------------ estafet (.plg)

  /// Membungkus antrean outbox perangkat menjadi paket estafet `.plg` ber-checksum SHA-256.
  PaketEstafet buatPaketEstafet() {
    if (!siap || (peran?.adalahKantor ?? true)) {
      throw const SinkronGagal(
        'Paket estafet hanya dapat dibuat dari perangkat Agen atau Toko.',
      );
    }
    if (outbox.isEmpty) {
      throw const SinkronGagal('Antrean outbox masih kosong.');
    }
    return PaketEstafet.buat(
      idPaket: 'PLG-${pemilikId!}-${_cap(now)}-${_acak4()}',
      perangkatId: perangkatId,
      peran: peran!,
      pemilikId: pemilikId!,
      dibuatPada: now,
      catatan: List<CatatanSinkron>.of(outbox),
      kunciHmac: _kunciEstafet,
    );
  }

  /// Memvalidasi dan meneruskan berkas paket estafet `.plg` milik perangkat lain ke server.
  Future<SyncResponse> imporPaketEstafet(String teksPlg) async {
    if (!siap) {
      throw const SinkronGagal('Masuk dengan PIN terlebih dahulu.');
    }
    final paket = PaketEstafet.decode(teksPlg);
    final res = await cloudApi.teruskanEstafet(paket, pemilikId ?? 'KANTOR');
    final h = HasilSinkron(
      res.diterima.length,
      res.duplikat.length,
      res.ditolak,
      'estafet (${paket.pemilikId})',
      now,
      tunda: res.tunda,
    );
    riwayatSinkron.insert(0, h);
    if (riwayatSinkron.length > 25) riwayatSinkron.removeLast();
    notifyListeners();
    return res;
  }

  // ------------------------------------------------------------ sinkron

  /// Mengirim antrean ke hub/cloud dengan header token sesi & `X-Perangkat-Id`
  /// secara atomik dan tahan race condition.
  Future<HasilSinkron> sinkron({bool putus = false}) async {
    if (sedangSinkron) throw const SinkronGagal('Sinkron sedang berjalan');
    if (!siap) throw const SinkronGagal('Belum ada perangkat terautentikasi');

    final devId = perangkatId;
    final p = peran!;
    final owner = pemilikId!;
    final kirimSnapshot = List<CatatanSinkron>.of(outbox);

    sedangSinkron = true;
    notifyListeners();
    try {
      final req = SyncRequest(
        perangkatId: devId,
        peran: p,
        pemilikId: owner,
        catatan: kirimSnapshot,
        waktuPerangkat: now,
      );
      SyncResponse res;
      if (mode == ModeKoneksi.demo) {
        if (!sinyal) {
          galatSinkronTerakhir = null;
          throw const SinkronGagal(
              'Tidak ada sinyal. Data tetap aman di HP dan akan dikirim saat ada sinyal.');
        }
        res = await _hub!.sinkron(req);
        if (putus) {
          if (hubOtomatis) await _hub!.teruskan();
          galatSinkronTerakhir = 'Koneksi terputus di tengah sinkronisasi';
          throw const SinkronGagal(
              'Koneksi terputus sebelum balasan diterima. Data tetap di HP; '
              'saat dikirim ulang, hub/cloud mengenali ID-nya sehingga tidak ganda.');
        }
        if (hubOtomatis) {
          await _hub!.teruskan();
          final segar = await _hub!.sinkron(SyncRequest(
            perangkatId: devId,
            peran: p,
            pemilikId: owner,
            catatan: const [],
            waktuPerangkat: now,
          ));
          res = SyncResponse(
            diterima: res.diterima,
            duplikat: res.duplikat,
            ditolak: {...res.ditolak, ...segar.ditolak},
            tunda: {...res.tunda, ...segar.tunda},
            tujuan: 'hub, lalu cloud',
            master: segar.master,
            warga: segar.warga,
            transaksi: segar.transaksi,
            konfirmasi: segar.konfirmasi,
            waktuServer: segar.waktuServer,
          );
        }
      } else {
        try {
          res = await _ambilHttpApi().sinkron(req);
        } on ApiException catch (e) {
          galatSinkronTerakhir = e.pesan;
          if (e.statusCode == 401 || e.statusCode == 403) {
            throw SinkronGagal(
                '${e.pesan}\nSilakan keluar dan masuk ulang dengan PIN perangkat terbaru.');
          }
          throw SinkronGagal('$e\nData tetap aman di HP.');
        }
      }

      if (perangkatId != devId) {
        throw const SinkronGagal('Perangkat berubah saat sinkron berlangsung');
      }

      galatSinkronTerakhir = null;

      final hapusIds = <String>[
        ...res.diterima,
        ...res.duplikat,
        ...res.ditolak.keys,
      ];

      if (res.tujuan == 'hub') {
        final diterimaSet = res.diterima.toSet();
        final byId = {for (final c in _diHub) c.id: c};
        for (final c in kirimSnapshot) {
          if (diterimaSet.contains(c.id)) byId[c.id] = c;
        }
        for (final id in res.ditolak.keys) {
          byId.remove(id);
        }
        _diHub = byId.values.toList();
      } else {
        _diHub = [];
      }

      master = res.master;
      if (mode == ModeKoneksi.server) {
        masterServer = res.master;
        await store.tulis('master_server', res.master.toJson());
      }
      if (res.warga.isNotEmpty || res.tujuan != 'hub') _wargaServer = res.warga;
      if (res.transaksi.isNotEmpty || res.tujuan != 'hub') {
        _txServer = res.transaksi;
      }
      if (res.konfirmasi.isNotEmpty || res.tujuan != 'hub') {
        _konfServer = res.konfirmasi;
      }
      if (res.serahTunai.isNotEmpty || res.tujuan != 'hub') {
        _serahTunaiServer = res.serahTunai;
      }
      terakhirSinkron = now;
      final h = HasilSinkron(
        res.diterima.length,
        res.duplikat.length,
        res.ditolak,
        res.tujuan,
        now,
        tunda: res.tunda,
      );
      riwayatSinkron = [h, ...riwayatSinkron].take(15).toList();

      await store.simpanHasilSinkron(
        perangkat: devId,
        hapusIds: hapusIds,
        dataPerangkat: _petaPerangkat(),
      );
      outbox = await store.outbox(devId);
      return h;
    } finally {
      sedangSinkron = false;
      notifyListeners();
    }
  }

  /// Demo: hub meneruskan antrean ke cloud.
  Future<int> teruskanHub() async {
    final n = await _hub!.teruskan();
    notifyListeners();
    return n;
  }

  // ------------------------------------------------------------ demo

  Future<void> aturSinyal(bool v) async {
    sinyal = v;
    await _simpanPengaturan();
    notifyListeners();
  }

  Future<void> aturHubOtomatis(bool v) async {
    hubOtomatis = v;
    await _simpanPengaturan();
    notifyListeners();
  }

  Future<void> majukanHari(int n) async {
    offsetHari += n;
    await _simpanPengaturan();
    notifyListeners();
  }

  Future<void> resetDemo() async {
    if (sedangSinkron) return;
    _simpanCloud?.cancel();
    _simpanCloud = null;
    await store.kosongkan();
    _cloud = null;
    _hub = null;
    offsetHari = 0;
    sinyal = true;
    hubOtomatis = true;
    peran = null;
    pemilikId = null;
    tokenSesi = null;
    _pinHashLokal = null;
    _kunciEstafet = null;
    terkunci = false;
    master = null;
    masterServer = null;
    statusAuthServer = null;
    outbox = [];
    _diHub = [];
    _wargaServer = [];
    _txServer = [];
    _konfServer = [];
    riwayatSinkron = [];
    terakhirSinkron = null;
    galatSinkronTerakhir = null;
    galatServer = null;
    infoServer = null;
    await _simpanPengaturan();
    await _siapkanDemo();
    notifyListeners();
  }
}

String _dua(int n) => n.toString().padLeft(2, '0');
