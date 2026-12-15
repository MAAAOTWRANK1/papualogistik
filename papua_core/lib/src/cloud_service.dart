import 'dart:math';

import 'api.dart';
import 'auth.dart';
import 'ekspor.dart';
import 'estafet.dart';
import 'format.dart';
import 'models.dart';
import 'mutex.dart';
import 'tarif.dart';

/// Semua data resmi di cloud. Bisa disimpan sebagai JSON.
class CloudState {
  List<Kampung> kampung;
  List<Barang> barang;
  List<Agen> agen;
  List<Toko> toko;
  List<TarifVersi> tarif;
  final Map<String, Warga> warga;
  final Map<String, Transaksi> transaksi;

  /// Kunci: id kiriman.
  final Map<String, Konfirmasi> konfirmasi;
  final List<BatchPembayaran> batch;
  final List<LogAudit> audit;

  /// ID semua catatan sinkron yang pernah diproses (anti-duplikat).
  final Set<String> diproses;
  InputMutu input;

  /// Hash PIN PBKDF2-HMAC-SHA256 per peran/pemilik (tidak pernah plaintext).
  final Map<String, String> pinHash;

  /// Sesi perangkat aktif (kunci: token sesi 256-bit).
  final Map<String, SesiPerangkat> sesi;

  /// Saldo stok gudang terkini per `barangId`.
  final Map<String, double> stok;

  /// Riwayat kartu stok gudang (terurut kronologis).
  final List<MutasiStok> mutasiStok;

  /// Tugas serah terima uang tunai ke warga via agen (kunci: id PenyerahanTunai).
  final Map<String, PenyerahanTunai> serahTunai;

  CloudState({
    required this.kampung,
    required this.barang,
    required this.agen,
    required this.toko,
    required this.tarif,
    required this.input,
    Map<String, Warga>? warga,
    Map<String, Transaksi>? transaksi,
    Map<String, Konfirmasi>? konfirmasi,
    List<BatchPembayaran>? batch,
    List<LogAudit>? audit,
    Set<String>? diproses,
    Map<String, String>? pinHash,
    Map<String, SesiPerangkat>? sesi,
    Map<String, double>? stok,
    List<MutasiStok>? mutasiStok,
    Map<String, PenyerahanTunai>? serahTunai,
  })  : warga = warga ?? {},
        transaksi = transaksi ?? {},
        konfirmasi = konfirmasi ?? {},
        batch = batch ?? [],
        audit = audit ?? [],
        diproses = diproses ?? {},
        pinHash = pinHash ?? {},
        sesi = sesi ?? {},
        stok = stok ?? {},
        mutasiStok = mutasiStok ?? [],
        serahTunai = serahTunai ?? {};

  TarifVersi get tarifAktif => tarif.last;

  Map<String, Object?> toJson() => {
        'kampung': kampung.map((e) => e.toJson()).toList(),
        'barang': barang.map((e) => e.toJson()).toList(),
        'agen': agen.map((e) => e.toJson()).toList(),
        'toko': toko.map((e) => e.toJson()).toList(),
        'tarif': tarif.map((e) => e.toJson()).toList(),
        'warga': warga.values.map((e) => e.toJson()).toList(),
        'transaksi': transaksi.values.map((e) => e.toJson()).toList(),
        'konfirmasi': konfirmasi.values.map((e) => e.toJson()).toList(),
        'batch': batch.map((e) => e.toJson()).toList(),
        'audit': audit.map((e) => e.toJson()).toList(),
        'diproses': diproses.toList(),
        'input': input.toJson(),
        'pinHash': Map<String, String>.of(pinHash),
        'sesi': sesi.values.map((e) => e.toJson()).toList(),
        'stok': Map<String, double>.of(stok),
        'mutasiStok': mutasiStok.map((e) => e.toJson()).toList(),
        'serahTunai': serahTunai.values.map((e) => e.toJson()).toList(),
      };

  factory CloudState.fromJson(Map<String, Object?> j) {
    List<Map<String, Object?>> l(String k) => (j[k] as List? ?? const [])
        .map((e) => (e as Map).cast<String, Object?>())
        .toList();
    final rawPin = j['pinHash'];
    final pinMap = <String, String>{};
    if (rawPin is Map) {
      for (final e in rawPin.entries) {
        if (e.value is String) pinMap['${e.key}'] = e.value as String;
      }
    }
    final rawStok = j['stok'];
    final stokMap = <String, double>{};
    if (rawStok is Map) {
      for (final e in rawStok.entries) {
        final v = e.value;
        if (v is num && v.isFinite) stokMap['${e.key}'] = v.toDouble();
      }
    }
    return CloudState(
      kampung: l('kampung').map(Kampung.fromJson).toList(),
      barang: l('barang').map(Barang.fromJson).toList(),
      agen: l('agen').map(Agen.fromJson).toList(),
      toko: l('toko').map(Toko.fromJson).toList(),
      tarif: l('tarif').map(TarifVersi.fromJson).toList(),
      warga: {for (final w in l('warga').map(Warga.fromJson)) w.id: w},
      transaksi: {
        for (final t in l('transaksi').map(Transaksi.fromJson)) t.id: t
      },
      konfirmasi: {
        for (final k in l('konfirmasi').map(Konfirmasi.fromJson)) k.kirimanId: k
      },
      batch: l('batch').map(BatchPembayaran.fromJson).toList(),
      audit: l('audit').map(LogAudit.fromJson).toList(),
      diproses: (j['diproses'] as List? ?? const []).cast<String>().toSet(),
      input: InputMutu.fromJson((j['input'] as Map).cast()),
      pinHash: pinMap,
      sesi: {
        for (final s in l('sesi').map(SesiPerangkat.fromJson)) s.token: s
      },
      stok: stokMap,
      mutasiStok: l('mutasiStok').map(MutasiStok.fromJson).toList(),
      serahTunai: {
        for (final st in l('serahTunai').map(PenyerahanTunai.fromJson))
          st.id: st
      },
    );
  }
}

/// Batas hari kiriman dianggap terlambat (tidak memenuhi standar).
const batasHariKirim = 3;

/// Toleransi selisih jam perangkat ke masa depan (anti clock-skew ekstrem).
const _toleransiJamMasaDepan = Duration(hours: 24);

class _HasilProses {
  final String? alasan;
  final bool sementara;
  const _HasilProses.terima()
      : alasan = null,
        sementara = false;
  const _HasilProses.tolak(this.alasan) : sementara = false;
  const _HasilProses.tunda(this.alasan) : sementara = true;
}

/// Layanan cloud: sumber data resmi, validasi ketat, audit trail, batch bayar,
/// dan perhitungan indikator MOV.
class CloudService implements CloudApi {
  final CloudState state;
  final DateTime Function() clock;

  /// Dipanggil setelah setiap perubahan data.
  final void Function()? onChanged;

  /// Callback opsional penyimpanan foto bukti lapangan ke disk (`data/media/`)
  /// agar blob foto tidak membebani ukuran database SQLite.
  final String? Function(String id, String fotoBase64)? onSimpanMedia;

  /// Antrean kunci penulisan asinkron agar sinkronisasi serentak aman dari race condition.
  final AsyncMutex writeLock = AsyncMutex();

  /// Jumlah catatan yang masih tertahan di hub (diisi oleh hub demo).
  int Function()? antreanHub;

  /// Hash PIN Kantor opsional dari environment (`PLG_PIN_KANTOR` / `--pin-kantor`).
  final String? _pinKantorEnvHash;

  CloudService(
    this.state, {
    DateTime Function()? clock,
    this.onChanged,
    this.onSimpanMedia,
    String? pinKantorEnv,
  })  : clock = clock ?? DateTime.now,
        _pinKantorEnvHash =
            (pinKantorEnv != null && pinKantorEnv.trim().isNotEmpty)
                ? hashPin(pinKantorEnv.trim())
                : null;

  void _log(String siapa, String aksi, String detail, [String? perangkat]) =>
      state.audit.add(LogAudit(clock(), siapa, aksi, detail, perangkat));

  void _changed() => onChanged?.call();

  MasterData _master() => MasterData(
        kampung: state.kampung,
        barang: state.barang,
        agen: state.agen,
        toko: state.toko,
        tarif: state.tarifAktif,
      );

  @override
  Future<MasterData> master() async => _master();

  // ---------------------------------------------------------------- auth & PIN

  bool get _kantorSudahPunyaPin =>
      _pinKantorEnvHash != null ||
      state.pinHash.containsKey(kunciPinPeran(Peran.manajer, idAkunManajer)) ||
      state.pinHash.containsKey('kantor:KANTOR');

  /// Menyelesaikan `(Peran, pemilikId)` secara otomatis dari ID Pengguna.
  (Peran, String) _selesaikanIdentitas(String pemilikId, {Peran? peranOpsional}) {
    final id = pemilikId.trim().toUpperCase();
    if (id.isEmpty) {
      throw const ApiException('ID pengguna wajib diisi', statusCode: 400);
    }
    if (peranOpsional != null) {
      final normId = (peranOpsional == Peran.manajer && id == 'KANTOR')
          ? idAkunManajer
          : id;
      return (peranOpsional, normId);
    }
    if (id == 'KANTOR') return (Peran.manajer, idAkunManajer);
    for (final a in state.agen) {
      if (a.id.toUpperCase() == id) return (Peran.agen, a.id);
    }
    for (final t in state.toko) {
      if (t.id.toUpperCase() == id) return (Peran.toko, t.id);
    }
    for (final (p, defId, _) in daftarAkunKantorDefault) {
      if (defId == id) return (p, defId);
    }
    for (final k in state.pinHash.keys) {
      final idx = k.indexOf(':');
      if (idx > 0 && k.substring(idx + 1).toUpperCase() == id) {
        return (parsePeran(k.substring(0, idx)), id);
      }
    }
    if (id.startsWith('KEU')) return (Peran.keuangan, id);
    if (id.startsWith('LOG')) return (Peran.logistik, id);
    if (id.startsWith('MUTU')) return (Peran.mutu, id);
    if (id.startsWith('MGR')) return (Peran.manajer, id);
    throw ApiException('ID pengguna "$id" tidak terdaftar', statusCode: 404);
  }

  @override
  Future<StatusAuth> statusAuth() async => StatusAuth(
        kantorTerdaftar: _kantorSudahPunyaPin,
        pinAktif: {
          for (final k in state.pinHash.keys) k: true,
          if (_pinKantorEnvHash != null)
            kunciPinPeran(Peran.manajer, idAkunManajer): true,
        },
      );

  @override
  Future<SesiPerangkat> klaimKantor({
    required String perangkatId,
    required String pin,
  }) =>
      writeLock.jalankan(() async {
        if (_kantorSudahPunyaPin) {
          throw const ApiException(
            'PIN Manajer Koperasi sudah terdaftar. Gunakan PIN yang ada untuk masuk.',
            statusCode: 409,
          );
        }
        final devId = perangkatId.trim();
        if (devId.isEmpty) {
          throw const ApiException('ID perangkat wajib diisi');
        }
        validasiFormatPin(pin);
        final hashBaru = hashPin(pin);
        state.pinHash[kunciPinPeran(Peran.manajer, idAkunManajer)] = hashBaru;
        final sesi = SesiPerangkat(
          token: buatTokenSesi(),
          peran: Peran.manajer,
          pemilikId: idAkunManajer,
          perangkatId: devId,
          dibuat: clock(),
          kunciEstafet:
              turunkanKunciEstafet(hashBaru, Peran.manajer, idAkunManajer),
        );
        state.sesi[sesi.token] = sesi;
        _log(idAkunManajer, 'KLAIM KANTOR',
            'PIN Manajer Koperasi ($idAkunManajer) pertama berhasil dibuat',
            devId);
        _changed();
        return sesi;
      });

  @override
  Future<SesiPerangkat> masuk({
    Peran? peran,
    required String pemilikId,
    required String perangkatId,
    required String pin,
  }) =>
      writeLock.jalankan(() async {
        final devId = perangkatId.trim();
        if (devId.isEmpty) {
          throw const ApiException('ID perangkat wajib diisi');
        }
        validasiFormatPin(pin);
        final (peranAsli, idPemilik) =
            _selesaikanIdentitas(pemilikId, peranOpsional: peran);
        if (peranAsli == Peran.agen) {
          final agen = state.agen.where((a) => a.id == idPemilik).firstOrNull;
          if (agen == null) {
            throw ApiException('Agen $idPemilik tidak terdaftar',
                statusCode: 404);
          }
          if (!agen.aktif) {
            throw ApiException(
              'Akun agen $idPemilik sedang dinonaktifkan oleh Manajer Koperasi',
              statusCode: 403,
            );
          }
        }
        if (peranAsli == Peran.toko) {
          final toko = state.toko.where((t) => t.id == idPemilik).firstOrNull;
          if (toko == null) {
            throw ApiException('Toko $idPemilik tidak terdaftar',
                statusCode: 404);
          }
          if (!toko.aktif) {
            throw ApiException(
              'Akun toko $idPemilik sedang dinonaktifkan oleh Manajer Koperasi',
              statusCode: 403,
            );
          }
        }
        final kunci = kunciPinPeran(peranAsli, idPemilik);
        final tersimpan = state.pinHash[kunci] ??
            (peranAsli == Peran.manajer
                ? (state.pinHash['kantor:KANTOR'] ?? _pinKantorEnvHash)
                : null);
        if (tersimpan == null) {
          throw ApiException(
            peranAsli == Peran.manajer
                ? 'PIN Manajer Koperasi belum dibuat. Lakukan pengaturan awal.'
                : 'PIN untuk ${peranAsli.label} ($idPemilik) belum diatur oleh Manajer Koperasi.',
            statusCode: 403,
          );
        }
        if (!verifikasiPin(pin, tersimpan)) {
          _log(idPemilik, 'LOGIN GAGAL', 'Percobaan PIN salah (${peranAsli.name})',
              devId);
          // Tidak memanggil _changed() pada login gagal untuk mencegah
          // write-amplification DoS ke SQLite saat percobaan brute-force.
          throw const ApiException(
              'PIN salah. Periksa kembali ID Pengguna & PIN Anda.',
              statusCode: 401);
        }
        // Bersihkan sesi yang sudah kedaluwarsa.
        final sekarang = clock();
        state.sesi.removeWhere((_, s) => s.sudahKedaluwarsa(sekarang));
        final sesi = SesiPerangkat(
          token: buatTokenSesi(),
          peran: peranAsli,
          pemilikId: idPemilik,
          perangkatId: devId,
          dibuat: sekarang,
          kunciEstafet: turunkanKunciEstafet(tersimpan, peranAsli, idPemilik),
        );
        state.sesi[sesi.token] = sesi;
        _log(idPemilik, 'MASUK PERANGKAT', 'Sesi ${peranAsli.name} aktif',
            devId);
        _changed();
        return sesi;
      });

  /// Memvalidasi token Bearer + header `X-Perangkat-Id` serta TTL sesi pada setiap request.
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
    for (final entry in state.sesi.entries) {
      if (samaKonstan(entry.key, token)) {
        final s = entry.value;
        if (!samaKonstan(s.perangkatId, devId)) return null;
        if (s.sudahKedaluwarsa(sekarang)) {
          tokenKedaluwarsa = entry.key;
          break;
        }
        if (s.peran == Peran.agen) {
          final a = state.agen.where((x) => x.id == s.pemilikId).firstOrNull;
          if (a == null || !a.aktif) return null;
        } else if (s.peran == Peran.toko) {
          final t = state.toko.where((x) => x.id == s.pemilikId).firstOrNull;
          if (t == null || !t.aktif) return null;
        }
        ditemukan = s;
        break;
      }
    }
    if (tokenKedaluwarsa != null) {
      final s = state.sesi.remove(tokenKedaluwarsa);
      if (s != null) {
        _log(s.pemilikId, 'SESI KEDALUWARSA',
            'Sesi ${s.peran.name} habis masa berlakunya', s.perangkatId);
        _changed();
      }
      return null;
    }
    return ditemukan;
  }

  /// Memperpanjang masa berlaku sesi aktif (dipanggil otomatis saat sinkronisasi berhasil).
  Future<SesiPerangkat?> perpanjangSesi(String token) =>
      writeLock.jalankan(() async {
        final s = state.sesi[token];
        if (s == null) return null;
        final sekarang = clock();
        if (s.sudahKedaluwarsa(sekarang)) {
          state.sesi.remove(token);
          _changed();
          return null;
        }
        final baru = s.perpanjang(sekarang);
        state.sesi[token] = baru;
        _changed();
        return baru;
      });

  @override
  Future<void> keluarSesi(String token) => writeLock.jalankan(() async {
        final removed = state.sesi.remove(token);
        if (removed != null) {
          _log(removed.pemilikId, 'KELUAR PERANGKAT',
              'Sesi ${removed.peran.name} diakhiri', removed.perangkatId);
          _changed();
        }
      });

  @override
  Future<void> aturPinPerangkat({
    required Peran peran,
    required String pemilikId,
    required String pinBaru,
    required String oleh,
    String? kecualiToken,
  }) =>
      writeLock.jalankan(() async {
        validasiFormatPin(pinBaru);
        final idPemilik = (peran == Peran.manajer &&
                (pemilikId.trim().isEmpty ||
                    pemilikId.trim().toUpperCase() == 'KANTOR'))
            ? idAkunManajer
            : pemilikId.trim().toUpperCase();
        if (peran == Peran.agen && !state.agen.any((a) => a.id == idPemilik)) {
          throw ApiException('Agen $idPemilik tidak terdaftar',
              statusCode: 404);
        }
        if (peran == Peran.toko && !state.toko.any((t) => t.id == idPemilik)) {
          throw ApiException('Toko $idPemilik tidak terdaftar',
              statusCode: 404);
        }
        state.pinHash[kunciPinPeran(peran, idPemilik)] = hashPin(pinBaru);
        // Cabut sesi lama perangkat terkait agar perangkat tak berizin tidak bisa lanjut sinkron.
        state.sesi.removeWhere((token, s) =>
            s.peran == peran &&
            s.pemilikId == idPemilik &&
            token != kecualiToken);
        _log(oleh, 'ATUR PIN', 'PIN ${peran.name} $idPemilik diperbarui');
        _changed();
      });

  // ---------------------------------------------------------------- master CRUD

  static final _polaId = RegExp(r'^[A-Za-z0-9_-]{2,24}$');

  void _validasiId(String id, String label) {
    if (!_polaId.hasMatch(id)) {
      throw ApiException(
          'ID $label harus 2-24 karakter (huruf, angka, "-" atau "_")');
    }
  }

  @override
  Future<Kampung> simpanKampung(Kampung kampung, String oleh) =>
      writeLock.jalankan(() async {
        final id = kampung.id.trim();
        final nama = kampung.nama.trim();
        final distrik = kampung.distrik.trim();
        _validasiId(id, 'kampung');
        if (nama.length < 2 || distrik.length < 2) {
          throw const ApiException('Nama kampung dan distrik minimal 2 karakter');
        }
        if (kampung.zona < 1 || kampung.zona > 3) {
          throw const ApiException('Zona tarif harus bernilai 1, 2, atau 3');
        }
        final bersih =
            Kampung(id, nama, distrik, kampung.zona, aktif: kampung.aktif);
        final idx = state.kampung.indexWhere((k) => k.id == id);
        final sebelumnya = idx >= 0 ? state.kampung[idx] : null;
        final aksi = sebelumnya == null
            ? 'TAMBAH KAMPUNG'
            : (sebelumnya.aktif != bersih.aktif
                ? (bersih.aktif ? 'AKTIFKAN KAMPUNG' : 'NONAKTIFKAN KAMPUNG')
                : 'UBAH KAMPUNG');
        if (idx >= 0) {
          state.kampung[idx] = bersih;
        } else {
          state.kampung.add(bersih);
        }
        _log(oleh, aksi,
            '$id ($nama, Distrik $distrik, Zona ${bersih.zona}, ${bersih.aktif ? 'aktif' : 'non-aktif'})');
        _changed();
        return bersih;
      });

  @override
  Future<Barang> simpanBarang(Barang barang, String oleh) =>
      writeLock.jalankan(() async {
        final id = barang.id.trim();
        final nama = barang.nama.trim();
        final satuan = barang.satuan.trim();
        _validasiId(id, 'barang');
        if (nama.length < 2 || satuan.isEmpty) {
          throw const ApiException('Nama dan satuan barang wajib diisi');
        }
        if (!barang.kgPerSatuan.isFinite || barang.kgPerSatuan <= 0) {
          throw const ApiException('Berat kg per satuan harus lebih dari 0');
        }
        if (barang.harga <= 0) {
          throw const ApiException('Harga barang harus lebih dari 0');
        }
        final bersih = Barang(
          id,
          nama,
          satuan,
          barang.kgPerSatuan,
          barang.harga,
          barang.jenis,
          aktif: barang.aktif,
        );
        final idx = state.barang.indexWhere((b) => b.id == id);
        final sebelumnya = idx >= 0 ? state.barang[idx] : null;
        final aksi = sebelumnya == null
            ? 'TAMBAH BARANG'
            : (sebelumnya.aktif != bersih.aktif
                ? (bersih.aktif ? 'AKTIFKAN BARANG' : 'NONAKTIFKAN BARANG')
                : 'UBAH BARANG');
        if (idx >= 0) {
          state.barang[idx] = bersih;
        } else {
          state.barang.add(bersih);
        }
        _log(
            oleh,
            aksi,
            '$id ($nama, ${bersih.jenis.name}, ${rupiah(bersih.harga)}/${bersih.satuan}, '
            '${bersih.aktif ? 'aktif' : 'non-aktif'})');
        _changed();
        return bersih;
      });

  @override
  Future<Agen> simpanAgen(Agen agen, String oleh) =>
      writeLock.jalankan(() async {
        final id = agen.id.trim();
        final nama = agen.nama.trim();
        _validasiId(id, 'agen');
        if (nama.length < 2) {
          throw const ApiException('Nama agen minimal 2 karakter');
        }
        final wilayah = agen.kampungIds.map((e) => e.trim()).toSet().toList();
        if (wilayah.isEmpty) {
          throw const ApiException(
              'Agen wajib memiliki minimal 1 kampung dampingan');
        }
        final validKampung = state.kampung.map((k) => k.id).toSet();
        for (final kId in wilayah) {
          if (!validKampung.contains(kId)) {
            throw ApiException('Kampung $kId tidak ditemukan di master kampung');
          }
        }
        final bersih = Agen(id, nama, wilayah, aktif: agen.aktif);
        final idx = state.agen.indexWhere((a) => a.id == id);
        final sebelumnya = idx >= 0 ? state.agen[idx] : null;
        final aksi = sebelumnya == null
            ? 'TAMBAH AGEN'
            : (sebelumnya.aktif != bersih.aktif
                ? (bersih.aktif ? 'AKTIFKAN AGEN' : 'NONAKTIFKAN AGEN')
                : 'UBAH AGEN');
        if (idx >= 0) {
          state.agen[idx] = bersih;
        } else {
          state.agen.add(bersih);
        }
        if (!bersih.aktif) {
          // Cabut semua sesi aktif agen agar perangkat segera terkunci.
          state.sesi
              .removeWhere((_, s) => s.peran == Peran.agen && s.pemilikId == id);
        }
        _log(oleh, aksi,
            '$id ($nama, wilayah: ${wilayah.join(', ')}, ${bersih.aktif ? 'aktif' : 'non-aktif'})');
        _changed();
        return bersih;
      });

  @override
  Future<Toko> simpanToko(Toko toko, String oleh) =>
      writeLock.jalankan(() async {
        final id = toko.id.trim();
        final nama = toko.nama.trim();
        final kampungId = toko.kampungId.trim();
        _validasiId(id, 'toko');
        if (nama.length < 2) {
          throw const ApiException('Nama toko minimal 2 karakter');
        }
        if (!state.kampung.any((k) => k.id == kampungId)) {
          throw ApiException(
              'Kampung $kampungId tidak ditemukan di master kampung');
        }
        final bersih = Toko(id, nama, kampungId, aktif: toko.aktif);
        final idx = state.toko.indexWhere((t) => t.id == id);
        final sebelumnya = idx >= 0 ? state.toko[idx] : null;
        final aksi = sebelumnya == null
            ? 'TAMBAH TOKO'
            : (sebelumnya.aktif != bersih.aktif
                ? (bersih.aktif ? 'AKTIFKAN TOKO' : 'NONAKTIFKAN TOKO')
                : 'UBAH TOKO');
        if (idx >= 0) {
          state.toko[idx] = bersih;
        } else {
          state.toko.add(bersih);
        }
        if (!bersih.aktif) {
          // Cabut semua sesi aktif toko agar perangkat segera terkunci.
          state.sesi
              .removeWhere((_, s) => s.peran == Peran.toko && s.pemilikId == id);
        }
        _log(oleh, aksi,
            '$id ($nama, kampung: $kampungId, ${bersih.aktif ? 'aktif' : 'non-aktif'})');
        _changed();
        return bersih;
      });

  // ---------------------------------------------------------------- sinkron

  @override
  Future<SyncResponse> sinkron(SyncRequest req) => writeLock.jalankan(() async {
        final diterima = <String>[];
        final duplikat = <String>[];
        final ditolak = <String, String>{};
        final tunda = <String, String>{};

        for (final c in req.catatan) {
          if (state.diproses.contains(c.id)) {
            duplikat.add(c.id);
            continue;
          }
          final hasil = _proses(c, req);
          if (hasil.alasan == null) {
            state.diproses.add(c.id);
            diterima.add(c.id);
          } else if (hasil.sementara) {
            tunda[c.id] = hasil.alasan!;
            _log(req.pemilikId, 'TUNDA', '${c.tipe} ${c.id}: ${hasil.alasan}',
                req.perangkatId);
          } else {
            ditolak[c.id] = hasil.alasan!;
            _log(req.pemilikId, 'TOLAK', '${c.tipe} ${c.id}: ${hasil.alasan}',
                req.perangkatId);
          }
        }
        if (duplikat.isNotEmpty) {
          _log(
              req.pemilikId,
              'DUPLIKAT',
              '${duplikat.length} catatan kiriman ulang diabaikan',
              req.perangkatId);
        }
        if (req.catatan.isNotEmpty) {
          _log(
            req.pemilikId,
            'SINKRON',
            '${diterima.length} diterima, ${duplikat.length} duplikat, '
                '${tunda.length} ditunda, ${ditolak.length} ditolak',
            req.perangkatId,
          );
          _changed();
        }
        return _respons(req, diterima, duplikat, ditolak, tunda);
      });

  @override
  Future<SyncResponse> teruskanEstafet(
    PaketEstafet paket,
    String kurirOleh,
  ) async {
    if (!paket.integritasValid) {
      throw const ApiException(
        'Checksum integritas paket estafet (.plg) tidak cocok',
      );
    }
    if (paket.peran == Peran.agen) {
      final a = state.agen.where((x) => x.id == paket.pemilikId).firstOrNull;
      if (a == null || !a.aktif) {
        throw ApiException(
          'Agen asal paket (${paket.pemilikId}) tidak terdaftar atau non-aktif',
          statusCode: 403,
        );
      }
    } else if (paket.peran == Peran.toko) {
      final t = state.toko.where((x) => x.id == paket.pemilikId).firstOrNull;
      if (t == null || !t.aktif) {
        throw ApiException(
          'Toko asal paket (${paket.pemilikId}) tidak terdaftar atau non-aktif',
          statusCode: 403,
        );
      }
    } else {
      throw const ApiException(
        'Paket estafet hanya berlaku untuk perangkat Agen atau Toko',
        statusCode: 403,
      );
    }
    // Verifikasi autentisitas pengirim dengan HMAC-SHA256 berbasis kunci perangkat asal.
    final hashPemilik =
        state.pinHash[kunciPinPeran(paket.peran, paket.pemilikId)];
    if (hashPemilik == null || hashPemilik.isEmpty) {
      throw ApiException(
        'Akun asal paket (${paket.pemilikId}) belum memiliki PIN aktif di server',
        statusCode: 403,
      );
    }
    final kunciDiharapkan =
        turunkanKunciEstafet(hashPemilik, paket.peran, paket.pemilikId);
    if (!paket.verifikasiHmac(kunciDiharapkan)) {
      throw const ApiException(
        'Tanda tangan autentikasi HMAC paket estafet (.plg) tidak valid atau hilang',
        statusCode: 403,
      );
    }

    final res = await sinkron(paket.keSyncRequest());
    await writeLock.jalankan(() {
      _log(
        kurirOleh,
        'ESTAFET',
        'Paket ${paket.idPaket} dari ${paket.pemilikId} (${paket.perangkatId}): '
            '${res.diterima.length} diterima, ${res.duplikat.length} duplikat, '
            '${res.ditolak.length} ditolak',
      );
      _changed();
    });
    // Jangan pernah membocorkan data warga / transaksi milik perangkat asal ke kurir!
    return SyncResponse(
      diterima: res.diterima,
      duplikat: res.duplikat,
      ditolak: res.ditolak,
      tunda: res.tunda,
      tujuan: res.tujuan,
      master: _master(),
      warga: const [],
      transaksi: const [],
      konfirmasi: const [],
      waktuServer: res.waktuServer,
    );
  }

  SyncResponse _respons(
    SyncRequest req,
    List<String> diterima,
    List<String> duplikat,
    Map<String, String> ditolak,
    Map<String, String> tunda,
  ) {
    final now = clock();
    final batas = now.subtract(const Duration(days: 30));
    List<Warga> warga = const [];
    List<Transaksi> tx = const [];
    if (req.peran == Peran.agen) {
      warga =
          state.warga.values.where((w) => w.agenId == req.pemilikId).toList();
      tx = state.transaksi.values
          .where((t) => t.agenId == req.pemilikId && t.dibuat.isAfter(batas))
          .toList();
    } else if (req.peran == Peran.toko) {
      tx = state.transaksi.values
          .where((t) =>
              t.tokoId == req.pemilikId &&
              t.jenis == JenisTransaksi.kirim &&
              t.dibuat.isAfter(batas))
          .toList();
    }
    return SyncResponse(
      diterima: diterima,
      duplikat: duplikat,
      ditolak: ditolak,
      tunda: tunda,
      tujuan: 'cloud',
      master: _master(),
      warga: warga,
      transaksi: tx,
      konfirmasi: req.peran == Peran.toko
          ? [for (final t in tx) ?state.konfirmasi[t.id]]
          : const [],
      serahTunai: req.peran == Peran.agen
          ? state.serahTunai.values
              .where((st) => st.agenId == req.pemilikId)
              .toList()
          : const [],
      waktuServer: now,
    );
  }

  _HasilProses _proses(CatatanSinkron c, SyncRequest req) {
    try {
      switch (c.tipe) {
        case 'warga':
          final w = Warga.fromJson(c.data);
          if (w.id != c.id) {
            return const _HasilProses.tolak('ID amplop tidak cocok dengan ID warga');
          }
          return _prosesWarga(w, req);
        case 'transaksi':
          final t = Transaksi.fromJson(c.data);
          if (t.id != c.id) {
            return const _HasilProses.tolak(
                'ID amplop tidak cocok dengan ID transaksi');
          }
          return _prosesTransaksi(t, req);
        case 'konfirmasi':
          final k = Konfirmasi.fromJson(c.data);
          if (k.id != c.id) {
            return const _HasilProses.tolak(
                'ID amplop tidak cocok dengan ID konfirmasi');
          }
          return _prosesKonfirmasi(k, req);
        case 'pembatalan':
          final p = Pembatalan.fromJson(c.data);
          if (p.id != c.id) {
            return const _HasilProses.tolak(
                'ID amplop tidak cocok dengan ID pembatalan');
          }
          return _prosesPembatalan(p, req);
        case 'serah_tunai':
          final k = KonfirmasiSerahTunai.fromJson(c.data);
          if (k.id != c.id) {
            return const _HasilProses.tolak(
                'ID amplop tidak cocok dengan ID serah tunai');
          }
          return _prosesSerahTunai(k, req);
      }
      return const _HasilProses.tolak('Tipe catatan tidak dikenal');
    } catch (e) {
      return _HasilProses.tolak('Data rusak: $e');
    }
  }

  _HasilProses _prosesWarga(Warga w, SyncRequest req) {
    if (req.peran != Peran.agen || w.agenId != req.pemilikId) {
      return const _HasilProses.tolak(
          'Hanya agen pendamping yang boleh mendaftarkan warga');
    }
    final agen = state.agen.where((a) => a.id == req.pemilikId).firstOrNull;
    if (agen == null) return const _HasilProses.tolak('Agen tidak dikenal');
    if (!agen.aktif) {
      return const _HasilProses.tolak('Akun agen sedang non-aktif');
    }
    if (state.warga.containsKey(w.id)) {
      return const _HasilProses.tolak('ID warga sudah terdaftar');
    }
    final kampung = state.kampung.where((k) => k.id == w.kampungId).firstOrNull;
    if (kampung == null) {
      return const _HasilProses.tolak('Kampung tidak dikenal');
    }
    if (!kampung.aktif) {
      return const _HasilProses.tolak('Kampung sedang non-aktif');
    }
    if (!agen.kampungIds.contains(w.kampungId)) {
      return const _HasilProses.tolak(
          'Kampung ini di luar wilayah dampingan agen');
    }
    if (w.nama.trim().length < 2) {
      return const _HasilProses.tolak('Nama warga kosong');
    }
    state.warga[w.id] = w;
    _log(req.pemilikId, 'WARGA BARU', '${w.id} (${w.nama})', req.perangkatId);
    return const _HasilProses.terima();
  }

  _HasilProses _prosesTransaksi(Transaksi t, SyncRequest req) {
    if (req.peran != Peran.agen || t.agenId != req.pemilikId) {
      return const _HasilProses.tolak(
          'Transaksi hanya boleh dikirim oleh agen pencatatnya');
    }
    final agen = state.agen.where((a) => a.id == req.pemilikId).firstOrNull;
    if (agen == null) return const _HasilProses.tolak('Agen tidak dikenal');
    if (!agen.aktif) {
      return const _HasilProses.tolak('Akun agen sedang non-aktif');
    }
    if (state.transaksi.containsKey(t.id)) {
      return const _HasilProses.tolak('ID transaksi sudah dipakai');
    }
    if (t.items.isEmpty ||
        t.items.any((i) => !i.qty.isFinite || i.qty <= 0 || i.qty > 100000)) {
      return const _HasilProses.tolak('Jumlah barang tidak valid');
    }
    final now = clock();
    if (t.dibuat.isAfter(now.add(_toleransiJamMasaDepan))) {
      return const _HasilProses.tolak(
          'Waktu transaksi terlalu jauh di masa depan (periksa jam HP)');
    }
    if (t.dibuat.isBefore(now.subtract(const Duration(days: 30)))) {
      return const _HasilProses.tolak(
          'Waktu transaksi terlalu jauh di masa lalu (> 30 hari)');
    }
    final kampung = state.kampung.where((k) => k.id == t.kampungId).firstOrNull;
    if (kampung == null) {
      return const _HasilProses.tolak('Kampung tidak dikenal');
    }
    if (!kampung.aktif) {
      return const _HasilProses.tolak('Kampung sedang non-aktif');
    }
    if (!agen.kampungIds.contains(t.kampungId)) {
      return const _HasilProses.tolak(
          'Kampung ini di luar wilayah dampingan agen');
    }
    final barang = {for (final b in state.barang) b.id: b};
    for (final i in t.items) {
      final b = barang[i.barangId];
      if (b == null) {
        return _HasilProses.tolak('Barang ${i.barangId} tidak dikenal');
      }
      if (!b.aktif) {
        return _HasilProses.tolak('${b.nama} sedang dinonaktifkan oleh Kantor');
      }
      final jenisCocok = t.jenis == JenisTransaksi.setor
          ? b.jenis == JenisBarang.setor
          : b.jenis == JenisBarang.pokok;
      if (!jenisCocok) {
        return _HasilProses.tolak(
            '${b.nama} tidak cocok untuk ${t.jenis.name}');
      }
      if (i.harga != b.harga) {
        return _HasilProses.tolak(
            'Harga ${b.nama} (${i.harga}) tidak sesuai master (${b.harga})');
      }
    }
    if (t.jenis == JenisTransaksi.setor) {
      final w = state.warga[t.wargaId];
      if (w == null) {
        // Bisa jadi pendaftaran warga belum sampai karena urutan sinkron.
        return const _HasilProses.tunda(
            'Warga belum terdaftar di cloud, akan dicoba ulang saat sinkron berikutnya');
      }
      if (w.agenId != req.pemilikId) {
        return const _HasilProses.tolak('Warga ini bukan dampingan agen ini');
      }
      if (w.kampungId != t.kampungId) {
        return const _HasilProses.tolak(
            'Kampung transaksi tidak sesuai dengan kampung warga');
      }
    } else {
      final toko = state.toko.where((k) => k.id == t.tokoId).firstOrNull;
      if (toko == null) return const _HasilProses.tolak('Toko tidak dikenal');
      if (!toko.aktif) {
        return const _HasilProses.tolak('Toko tujuan sedang non-aktif');
      }
      if (toko.kampungId != t.kampungId) {
        return const _HasilProses.tolak(
            'Kampung transaksi tidak sesuai dengan lokasi toko');
      }
    }
    final versi = state.tarif.where((v) => v.versi == t.tarifVersi).firstOrNull;
    if (versi == null) {
      return _HasilProses.tolak('Versi tarif ${t.tarifVersi} tidak dikenal');
    }
    // Cegah tariff downgrade: versi tarif lawas hanya diizinkan dalam masa tenggang
    // 7 hari setelah tarif terbaru mulai berlaku (toleransi perangkat offline).
    final tarifAktif = state.tarifAktif;
    if (versi.versi != tarifAktif.versi &&
        t.dibuat.isAfter(tarifAktif.berlakuMulai.add(const Duration(days: 7)))) {
      return _HasilProses.tolak(
          'Versi tarif ${t.tarifVersi} sudah kedaluwarsa (wajib versi ${tarifAktif.versi})');
    }
    final hitung = versi.hitung(t.items, barang, kampung).total;
    if (hitung != t.tarif) {
      return _HasilProses.tolak(
          'Tarif ${t.tarif} tidak sesuai formula ($hitung)');
    }
    if (t.jenis == JenisTransaksi.setor && t.total < 0) {
      return const _HasilProses.tolak(
          'Total pembayaran ke warga tidak boleh negatif');
    }
    String? fotoTersimpan;
    final fotoValid = sanitasiFotoBase64(t.fotoBase64);
    if (fotoValid != null && onSimpanMedia != null) {
      fotoTersimpan = onSimpanMedia!(t.id, fotoValid);
    }
    final bersih = t.sanitasiMasukCloud(now, fotoTersimpan: fotoTersimpan);
    state.transaksi[bersih.id] = bersih;
    _terapkanStokTransaksi(bersih, balik: false, oleh: req.pemilikId);
    _log(
      req.pemilikId,
      'TRANSAKSI',
      '${bersih.id} ${bersih.jenis.name} ${bersih.items.length} barang, total ${rupiah(bersih.total)}',
      req.perangkatId,
    );
    if (bersih.jenis == JenisTransaksi.setor) {
      final hp = state.warga[bersih.wargaId]?.hp;
      if (hp != null && hp.isNotEmpty) {
        _log('Gateway SMS', 'SMS',
            'Ke ${_samarkan(hp)}: transaksi ${bersih.id} tercatat, nilai ${rupiah(bersih.total)}');
      }
    }
    return const _HasilProses.terima();
  }

  _HasilProses _prosesKonfirmasi(Konfirmasi k, SyncRequest req) {
    if (req.peran != Peran.toko || k.tokoId != req.pemilikId) {
      return const _HasilProses.tolak(
          'Konfirmasi hanya boleh dikirim oleh toko tujuan');
    }
    final toko = state.toko.where((t) => t.id == req.pemilikId).firstOrNull;
    if (toko == null) {
      return const _HasilProses.tolak('Toko tidak dikenal');
    }
    if (!toko.aktif) {
      return const _HasilProses.tolak('Akun toko sedang non-aktif');
    }
    if (k.dipindai.isAfter(clock().add(_toleransiJamMasaDepan))) {
      return const _HasilProses.tolak(
          'Waktu konfirmasi terlalu jauh di masa depan (periksa jam HP)');
    }
    if (!k.sesuaiStandar && k.alasan.isEmpty) {
      return const _HasilProses.tolak(
          'Alasan ketidaksesuaian wajib diisi jika barang tidak sesuai');
    }
    final kiriman = state.transaksi[k.kirimanId];
    if (kiriman == null) {
      // Penolakan sementara: outbox toko tetap menyimpannya untuk retry otomatis.
      return const _HasilProses.tunda(
          'Kiriman belum masuk cloud (menunggu agen sinkron), akan dicoba ulang otomatis');
    }
    if (kiriman.jenis != JenisTransaksi.kirim) {
      return const _HasilProses.tolak('ID ini bukan transaksi kiriman ke toko');
    }
    if (kiriman.status == StatusTransaksi.dibatalkan) {
      return const _HasilProses.tolak('Kiriman sudah dibatalkan oleh agen');
    }
    if (kiriman.tokoId != k.tokoId) {
      return const _HasilProses.tolak('Kiriman ini bukan untuk toko ini');
    }
    if (state.konfirmasi.containsKey(k.kirimanId)) {
      return const _HasilProses.tolak('Kiriman sudah dikonfirmasi sebelumnya');
    }
    String? fotoTersimpan;
    final fotoValid = sanitasiFotoBase64(k.fotoBase64);
    if (fotoValid != null && onSimpanMedia != null) {
      fotoTersimpan = onSimpanMedia!(k.id, fotoValid);
    }
    state.konfirmasi[k.kirimanId] =
        k.sanitasiMasukCloud(fotoTersimpan: fotoTersimpan);
    _log(
      req.pemilikId,
      'TERIMA BARANG',
      '${k.kirimanId}: ${k.sesuaiStandar ? 'sesuai standar' : 'tidak sesuai (${k.alasan.join(', ')})'}',
      req.perangkatId,
    );
    return const _HasilProses.terima();
  }

  _HasilProses _prosesPembatalan(Pembatalan p, SyncRequest req) {
    if (req.peran != Peran.agen || p.olehAgen != req.pemilikId) {
      return const _HasilProses.tolak(
          'Pembatalan hanya boleh dikirim oleh agen pencatat');
    }
    final agen = state.agen.where((a) => a.id == req.pemilikId).firstOrNull;
    if (agen == null || !agen.aktif) {
      return const _HasilProses.tolak('Akun agen tidak aktif');
    }
    final t = state.transaksi[p.transaksiId];
    if (t == null) {
      return const _HasilProses.tunda(
          'Transaksi belum masuk cloud, pembatalan akan dicoba ulang');
    }
    if (t.agenId != req.pemilikId) {
      return const _HasilProses.tolak('Bukan transaksi agen ini');
    }
    if (t.status == StatusTransaksi.dibatalkan) {
      return const _HasilProses.tolak('Transaksi sudah dibatalkan sebelumnya');
    }
    if (t.batchId != null) {
      return const _HasilProses.tolak(
          'Transaksi sudah masuk batch bayar, koreksi lewat keuangan');
    }
    if (state.konfirmasi.containsKey(t.id)) {
      return const _HasilProses.tolak(
          'Kiriman sudah dikonfirmasi diterima oleh toko, tidak dapat dibatalkan');
    }
    state.transaksi[t.id] = t.copyWith(status: StatusTransaksi.dibatalkan);
    _terapkanStokTransaksi(t, balik: true, oleh: req.pemilikId);
    _log(req.pemilikId, 'BATAL', '${t.id}: ${p.alasan}', req.perangkatId);
    return const _HasilProses.terima();
  }

  _HasilProses _prosesSerahTunai(KonfirmasiSerahTunai k, SyncRequest req) {
    if (req.peran != Peran.agen || k.agenId != req.pemilikId) {
      return const _HasilProses.tolak(
          'Serah terima tunai hanya boleh dikirim oleh agen terkait');
    }
    final st = state.serahTunai[k.id];
    if (st == null) {
      return const _HasilProses.tolak('Data serah tunai tidak ditemukan');
    }
    if (st.agenId != req.pemilikId) {
      return const _HasilProses.tolak('Serah tunai ini bukan tugas agen ini');
    }
    if (st.status == StatusSerahTunai.diserahkan) {
      return const _HasilProses.tolak('Uang tunai sudah diserahkan sebelumnya');
    }
    if (k.diserahkanPada.isAfter(clock().add(_toleransiJamMasaDepan))) {
      return const _HasilProses.tolak(
          'Waktu serah terima terlalu jauh di masa depan');
    }
    final kodeMasuk = k.kodeKonfirmasi.trim();
    final punyaHp = st.hpWarga != null && st.hpWarga!.trim().isNotEmpty;
    var terverifikasiKode = false;
    if (kodeMasuk.isNotEmpty) {
      if (!st.cekKode(kodeMasuk)) {
        return const _HasilProses.tolak(
            'Kode klaim 6-digit warga salah. Pastikan kode dibacakan langsung oleh warga.');
      }
      terverifikasiKode = true;
    } else if (punyaHp) {
      return const _HasilProses.tolak(
          'Warga memiliki nomor HP: wajib memasukkan kode klaim 6-digit dari warga.');
    } else if (sanitasiFotoBase64(k.fotoBase64) == null) {
      return const _HasilProses.tolak(
          'Warga tanpa nomor HP wajib melampirkan foto bukti serah terima tunai.');
    }

    String? fotoTersimpan;
    final fotoValid = sanitasiFotoBase64(k.fotoBase64);
    if (fotoValid != null && onSimpanMedia != null) {
      fotoTersimpan = onSimpanMedia!(st.id, fotoValid);
    }
    state.serahTunai[st.id] = st.copyWith(
      status: StatusSerahTunai.diserahkan,
      diserahkanPada: k.diserahkanPada,
      gps: k.gps?.sanitasi(),
      fotoId: fotoTersimpan,
      fotoBase64: null,
      terverifikasiKode: terverifikasiKode,
      catatan: k.catatan,
    );
    _log(
      req.pemilikId,
      'SERAH TUNAI',
      '${st.id}: ${rupiah(st.nominal)} diserahkan ke ${st.namaWarga} '
          '(${terverifikasiKode ? 'Terverifikasi OTP Warga' : 'Foto/GPS Tanpa HP - Audit'})',
      req.perangkatId,
    );
    return const _HasilProses.terima();
  }

  String _samarkan(String hp) => hp.length <= 4
      ? hp
      : '${'*' * (hp.length - 4)}${hp.substring(hp.length - 4)}';

  // ---------------------------------------------------------------- batch bayar

  @override
  Future<List<BatchPembayaran>> daftarBatch() async =>
      state.batch.reversed.toList();

  @override
  Future<BatchPembayaran> buatBatch(String oleh) =>
      writeLock.jalankan(() async {
        final now = clock();
        final baseId = 'B-${now.year}${_dua(now.month)}${_dua(now.day)}';
        if (state.batch.any((b) =>
            (b.id == baseId || b.id.startsWith('$baseId-')) &&
            b.status != StatusBatch.ditolak)) {
          throw const ApiException(
              'Batch aktif hari ini sudah dibuat (satu batch aktif per hari)');
        }
        var id = baseId;
        var revisi = 2;
        while (state.batch.any((b) => b.id == id)) {
          id = '$baseId-R$revisi';
          revisi++;
        }
        final tx = state.transaksi.values
            .where((t) =>
                t.jenis == JenisTransaksi.setor &&
                t.status == StatusTransaksi.valid &&
                t.batchId == null)
            .toList()
          ..sort((a, b) => a.dibuat.compareTo(b.dibuat));
        if (tx.isEmpty) {
          throw const ApiException(
              'Tidak ada transaksi setor yang menunggu bayar');
        }
        final b = BatchPembayaran(
          id: id,
          tanggal: now,
          transaksiIds: tx.map((t) => t.id).toList(),
          total: tx.fold(0, (s, t) => s + t.total),
        );
        for (final t in tx) {
          state.transaksi[t.id] = t.copyWith(batchId: id);
        }
        state.batch.add(b);
        _log(oleh, 'BATCH DIBUAT',
            '$id: ${tx.length} transaksi, total ${rupiah(b.total)}');
        _changed();
        return b;
      });

  BatchPembayaran _ganti(
      String id, BatchPembayaran Function(BatchPembayaran) f) {
    final i = state.batch.indexWhere((b) => b.id == id);
    if (i < 0) throw ApiException('Batch $id tidak ditemukan');
    final b = f(state.batch[i]);
    state.batch[i] = b;
    return b;
  }

  @override
  Future<BatchPembayaran> setujuiBatch(String id, String oleh) =>
      writeLock.jalankan(() async {
        final b = _ganti(id, (b) {
          if (b.status != StatusBatch.menunggu) {
            throw const ApiException(
                'Hanya batch berstatus menunggu yang dapat disetujui');
          }
          if (b.transaksiIds.isEmpty) {
            throw const ApiException(
                'Batch tidak memiliki transaksi untuk disetujui');
          }
          final adaDitolak = b.transaksiIds.any(
            (tid) => b.statusUntukTx(tid) == StatusTxBatch.ditolak,
          );
          if (adaDitolak) {
            throw const ApiException(
                'Masih ada transaksi ditolak di batch ini. Silakan Ganti atau Keluarkan transaksi yang ditolak terlebih dahulu.');
          }
          final statusTxBaru = Map<String, StatusTxBatch>.from(b.statusTx);
          for (final tid in b.transaksiIds) {
            statusTxBaru[tid] = StatusTxBatch.disetujui;
          }
          return b.copyWith(
            status: StatusBatch.disetujui,
            penyetuju: oleh,
            statusTx: statusTxBaru,
          );
        });
        _log(oleh, 'BATCH DISETUJUI', id);
        _changed();
        return b;
      });

  @override
  Future<BatchPembayaran> putuskanTransaksiBatch(
    String batchId,
    String transaksiId, {
    required bool setujui,
    String? alasan,
    required String oleh,
  }) =>
      writeLock.jalankan(() async {
        final ket = alasan?.trim() ?? '';
        if (!setujui && ket.length < 3) {
          throw const ApiException(
              'Alasan penolakan transaksi minimal 3 karakter');
        }
        final b = _ganti(batchId, (b) {
          if (b.status != StatusBatch.menunggu) {
            throw const ApiException(
                'Keputusan per transaksi hanya bisa diubah saat batch berstatus menunggu');
          }
          if (!b.transaksiIds.contains(transaksiId)) {
            throw ApiException(
                'Transaksi $transaksiId tidak ada di dalam batch $batchId',
                statusCode: 404);
          }
          final statusBaru = Map<String, StatusTxBatch>.from(b.statusTx);
          final alasanBaru = Map<String, String>.from(b.alasanTolakTx);
          if (setujui) {
            statusBaru[transaksiId] = StatusTxBatch.disetujui;
            alasanBaru.remove(transaksiId);
          } else {
            statusBaru[transaksiId] = StatusTxBatch.ditolak;
            alasanBaru[transaksiId] = ket;
          }
          return b.copyWith(statusTx: statusBaru, alasanTolakTx: alasanBaru);
        });
        _log(
          oleh,
          setujui ? 'BATCH TX DISETUJUI' : 'BATCH TX DITOLAK',
          '$batchId / $transaksiId${setujui ? '' : ': $ket'}',
        );
        _changed();
        return b;
      });

  @override
  Future<BatchPembayaran> gantiTransaksiBatch(
    String batchId,
    String transaksiLamaId, {
    String? transaksiBaruId,
    required String oleh,
  }) =>
      writeLock.jalankan(() async {
        final existing = state.batch.firstWhere(
          (x) => x.id == batchId,
          orElse: () => throw ApiException('Batch $batchId tidak ditemukan',
              statusCode: 404),
        );
        if (existing.status != StatusBatch.menunggu) {
          throw const ApiException(
              'Penggantian transaksi hanya bisa dilakukan saat batch berstatus menunggu');
        }
        if (!existing.transaksiIds.contains(transaksiLamaId)) {
          throw ApiException(
              'Transaksi $transaksiLamaId tidak ada di dalam batch $batchId',
              statusCode: 404);
        }
        final baruId = transaksiBaruId?.trim();
        if (baruId == null || baruId.isEmpty) {
          if (existing.transaksiIds.length <= 1) {
            throw const ApiException(
                'Batch minimal memiliki 1 transaksi. Gunakan "Tolak Batch" jika seluruh batch dibatalkan.');
          }
        } else {
          if (baruId == transaksiLamaId) {
            throw const ApiException(
                'Transaksi pengganti tidak boleh sama dengan transaksi lama');
          }
          final txBaru = state.transaksi[baruId];
          if (txBaru == null) {
            throw ApiException('Transaksi pengganti $baruId tidak ditemukan',
                statusCode: 404);
          }
          if (txBaru.jenis != JenisTransaksi.setor ||
              txBaru.status != StatusTransaksi.valid ||
              txBaru.batchId != null) {
            throw const ApiException(
                'Transaksi pengganti harus berupa setor valid yang belum masuk batch');
          }
        }

        final idsBaru = List<String>.from(existing.transaksiIds);
        final idxLama = idsBaru.indexOf(transaksiLamaId);
        if (baruId == null || baruId.isEmpty) {
          idsBaru.removeAt(idxLama);
        } else {
          idsBaru[idxLama] = baruId;
        }

        final txLama = state.transaksi[transaksiLamaId];
        if (txLama != null && txLama.batchId == batchId) {
          state.transaksi[transaksiLamaId] =
              txLama.copyWith(hapusBatchId: true);
        }
        if (baruId != null && baruId.isNotEmpty) {
          final txBaru = state.transaksi[baruId]!;
          state.transaksi[baruId] = txBaru.copyWith(batchId: batchId);
        }

        final statusTxBaru = Map<String, StatusTxBatch>.from(existing.statusTx)
          ..remove(transaksiLamaId);
        final alasanBaru = Map<String, String>.from(existing.alasanTolakTx)
          ..remove(transaksiLamaId);
        if (baruId != null && baruId.isNotEmpty) {
          statusTxBaru[baruId] = StatusTxBatch.menunggu;
        }

        var totalBaru = 0;
        for (final tid in idsBaru) {
          totalBaru += state.transaksi[tid]?.total ?? 0;
        }

        final updated = _ganti(
          batchId,
          (b) => b.copyWith(
            transaksiIds: idsBaru,
            total: totalBaru,
            statusTx: statusTxBaru,
            alasanTolakTx: alasanBaru,
          ),
        );
        _log(
          oleh,
          baruId == null || baruId.isEmpty
              ? 'BATCH TX DIKELUARKAN'
              : 'BATCH TX DIGANTI',
          baruId == null || baruId.isEmpty
              ? '$batchId: $transaksiLamaId dikeluarkan (total ${rupiah(totalBaru)})'
              : '$batchId: $transaksiLamaId -> $baruId (total ${rupiah(totalBaru)})',
        );
        _changed();
        return updated;
      });

  @override
  Future<List<PenerimaanWargaBatch>> penerimaBatch(String batchId) async {
    final b = state.batch.firstWhere(
      (x) => x.id == batchId,
      orElse: () =>
          throw ApiException('Batch $batchId tidak ditemukan', statusCode: 404),
    );
    final perWarga = <String, _AkumulasiWargaBatch>{};
    for (final tid in b.transaksiIds) {
      if (b.statusUntukTx(tid) == StatusTxBatch.ditolak) continue;
      final t = state.transaksi[tid];
      if (t == null) continue;
      final wId = t.wargaId;
      if (wId == null) continue;
      final ak = perWarga.putIfAbsent(wId, _AkumulasiWargaBatch.new);
      ak.jumlahTransaksi += 1;
      ak.nilaiBruto += t.nilaiBarang;
      ak.potonganTarif += t.tarif;
      ak.totalDiterima += t.total;
      ak.transaksiIds.add(t.id);
    }
    final hasil = perWarga.entries.map((e) {
      final w = state.warga[e.key];
      final kampung = w == null
          ? null
          : state.kampung.where((k) => k.id == w.kampungId).firstOrNull;
      return PenerimaanWargaBatch(
        wargaId: e.key,
        namaWarga: w?.nama ?? 'Warga ${e.key}',
        kampung: kampung?.nama ?? (w?.kampungId ?? '-'),
        hp: w?.hp,
        jumlahTransaksi: e.value.jumlahTransaksi,
        nilaiBruto: e.value.nilaiBruto,
        potonganTarif: e.value.potonganTarif,
        totalDiterima: e.value.totalDiterima,
        transaksiIds: List.unmodifiable(e.value.transaksiIds),
      );
    }).toList()
      ..sort((a, b) => b.totalDiterima.compareTo(a.totalDiterima));
    return hasil;
  }

  @override
  Future<List<Transaksi>> kandidatBatch() async => state.transaksi.values
      .where((t) =>
          t.jenis == JenisTransaksi.setor &&
          t.status == StatusTransaksi.valid &&
          t.batchId == null)
      .toList()
    ..sort((a, b) => a.dibuat.compareTo(b.dibuat));

  @override
  Future<BatchPembayaran> tolakBatch(String id, String alasan, String oleh) =>
      writeLock.jalankan(() async {
        final ket = alasan.trim();
        if (ket.length < 3) {
          throw const ApiException('Alasan penolakan minimal 3 karakter');
        }
        final b = _ganti(id, (b) {
          if (b.status != StatusBatch.menunggu) {
            throw const ApiException(
                'Hanya batch berstatus menunggu yang dapat ditolak');
          }
          return b.copyWith(
            status: StatusBatch.ditolak,
            penyetuju: oleh,
            alasanTolak: ket,
          );
        });
        for (final tid in b.transaksiIds) {
          final t = state.transaksi[tid];
          if (t != null && t.batchId == id) {
            state.transaksi[tid] = t.copyWith(hapusBatchId: true);
          }
        }
        _log(oleh, 'BATCH DITOLAK', '$id: $ket');
        _changed();
        return b;
      });

  @override
  Future<BatchPembayaran> bayarBatch(
    String id,
    String oleh, {
    MetodeBayar metode = MetodeBayar.tunai,
    String? referensi,
  }) =>
      writeLock.jalankan(() async {
        final now = clock();
        final refBersih = referensi?.trim();
        if (metode == MetodeBayar.rekening &&
            (refBersih == null || refBersih.length < 3)) {
          throw const ApiException(
              'Referensi / nomor rekening transfer wajib diisi');
        }
        final existing = state.batch.firstWhere(
          (x) => x.id == id,
          orElse: () => throw ApiException('Batch $id tidak ditemukan'),
        );
        if (existing.status != StatusBatch.disetujui) {
          throw const ApiException('Batch harus disetujui sebelum dibayar');
        }

        final kodeKlaim = <String, String>{};
        if (metode == MetodeBayar.tunai) {
          final rng = Random.secure();
          // Kelompokkan per (agenId, wargaId) agar agen menyerahkan 1 paket tunai utuh per warga.
          final grup = <String, List<Transaksi>>{};
          for (final tid in existing.transaksiIds) {
            final t = state.transaksi[tid];
            if (t == null) continue;
            final wid = t.wargaId ?? '-';
            grup.putIfAbsent('${t.agenId}|$wid', () => []).add(t);
          }
          for (final e in grup.entries) {
            final parts = e.key.split('|');
            final agenId = parts[0];
            final wargaId = parts[1];
            final wargaObj = state.warga[wargaId];
            final txList = e.value;
            final nominal = txList.fold<int>(0, (s, t) => s + t.total);
            final stId = 'ST-$id-$wargaId';
            final kode = (100000 + rng.nextInt(900000)).toString();
            kodeKlaim[wargaId] = kode;
            state.serahTunai[stId] = PenyerahanTunai(
              id: stId,
              batchId: id,
              agenId: agenId,
              wargaId: wargaId,
              namaWarga: wargaObj?.nama ?? wargaId,
              hpWarga: wargaObj?.hp,
              transaksiIds: txList.map((t) => t.id).toList(),
              nominal: nominal,
              kodeHash: PenyerahanTunai.hashKode(stId, kode),
              dibuat: now,
            );
          }
        }

        final b = _ganti(
          id,
          (b) => b.copyWith(
            status: StatusBatch.dibayar,
            dibayar: now,
            metodeBayar: metode,
            referensiBayar: refBersih?.isEmpty == true ? null : refBersih,
            kodeKlaimWarga: kodeKlaim,
          ),
        );
        for (final tid in b.transaksiIds) {
          final t = state.transaksi[tid];
          if (t != null) state.transaksi[tid] = t.copyWith(dibayar: now);
        }
        _log(
          oleh,
          'BATCH DIBAYAR',
          '$id (${metode.name}${refBersih != null && refBersih.isNotEmpty ? ' · $refBersih' : ''}): '
              '${b.transaksiIds.length} transaksi',
        );
        _changed();
        return b;
      });

  @override
  Future<List<PenyerahanTunai>> daftarSerahTunai({String? batchId}) async {
    final filter = batchId?.trim();
    return state.serahTunai.values
        .where((st) => filter == null || filter.isEmpty || st.batchId == filter)
        .toList()
      ..sort((a, b) => b.dibuat.compareTo(a.dibuat));
  }

  @override
  Future<PenyerahanTunai> laporSengketaTunai(
          String id, String alasan, String oleh) =>
      writeLock.jalankan(() async {
        final ket = alasan.trim();
        if (ket.length < 3) {
          throw const ApiException('Alasan sengketa minimal 3 karakter');
        }
        final st = state.serahTunai[id];
        if (st == null) {
          throw ApiException('Data serah tunai $id tidak ditemukan',
              statusCode: 404);
        }
        final baru = st.copyWith(
          status: StatusSerahTunai.sengketa,
          catatan: 'SENGKETA ($oleh): $ket',
        );
        state.serahTunai[id] = baru;
        _log(oleh, 'SENGKETA TUNAI', '$id (${st.namaWarga}): $ket');
        _changed();
        return baru;
      });

  @override
  Future<List<Transaksi>> transaksiBatch(String id) async {
    final b = state.batch.firstWhere((b) => b.id == id,
        orElse: () => throw ApiException('Batch $id tidak ditemukan'));
    return [for (final t in b.transaksiIds) ?state.transaksi[t]];
  }

  @override
  Future<List<Transaksi>> daftarTransaksiMutu({int batas = 100}) async {
    final semua = state.transaksi.values.toList()
      ..sort((a, b) => b.dibuat.compareTo(a.dibuat));
    return semua.take(batas).toList();
  }

  @override
  Future<void> laporTemuanMutu(
          String transaksiId, String alasan, String oleh) =>
      writeLock.jalankan(() async {
        final ket = alasan.trim();
        if (ket.length < 3) {
          throw const ApiException('Keterangan temuan minimal 3 karakter');
        }
        final t = state.transaksi[transaksiId];
        if (t == null) {
          throw ApiException('Transaksi $transaksiId tidak ditemukan',
              statusCode: 404);
        }
        _log(oleh, 'TEMUAN MUTU', '$transaksiId (${t.agenId}): $ket');
        _changed();
      });

  // ---------------------------------------------------------------- tarif

  @override
  Future<TarifVersi> tetapkanTarif(
          {required int biayaTetap,
          required Map<int, int> perKg,
          required String oleh}) =>
      writeLock.jalankan(() async {
        if (biayaTetap < 0 || perKg.isEmpty || perKg.values.any((v) => v <= 0)) {
          throw const ApiException(
              'Tarif harus bernilai positif dan minimal memiliki 1 zona');
        }
        final kampungAktif = state.kampung.where((k) => k.aktif);
        final zonaAktif = (kampungAktif.isEmpty ? state.kampung : kampungAktif)
            .map((k) => k.zona)
            .toSet();
        final kurang = zonaAktif.where((z) => !perKg.containsKey(z)).toList();
        if (kurang.isNotEmpty) {
          throw ApiException('Tarif zona ${kurang.join(', ')} belum diisi');
        }
        final v = TarifVersi(
          versi: state.tarifAktif.versi + 1,
          berlakuMulai: clock(),
          biayaTetap: biayaTetap,
          perKg: perKg,
          dibuatOleh: oleh,
        );
        state.tarif.add(v);
        _log(oleh, 'TARIF BARU',
            'Versi ${v.versi}: tetap $biayaTetap, per kg ${perKg.toString()}');
        _changed();
        return v;
      });

  // ---------------------------------------------------------------- laporan

  @override
  Future<List<StatusKiriman>> daftarKiriman() async {
    final list = state.transaksi.values
        .where((t) => t.jenis == JenisTransaksi.kirim)
        .map(_statusKiriman)
        .toList()
      ..sort((a, b) => b.kiriman.dibuat.compareTo(a.kiriman.dibuat));
    return list;
  }

  StatusKiriman _statusKiriman(Transaksi t) {
    final k = state.konfirmasi[t.id];
    final rawLama = k == null
        ? null
        : k.dipindai.difference(t.dibuat).inMinutes / (60 * 24);
    final lama = rawLama == null ? null : (rawLama < 0 ? 0.0 : rawLama);
    final standar = k != null && k.sesuaiStandar && lama! <= batasHariKirim;
    return StatusKiriman(t, k, lama, standar);
  }

  @override
  Future<List<LogAudit>> audit({int batas = 200}) async {
    final aman = batas.clamp(1, 1000);
    return state.audit.reversed.take(aman).toList();
  }

  @override
  Future<void> simpanInput(InputMutu input, String oleh) =>
      writeLock.jalankan(() async {
        if (input.transaksiDiLuarSistem < 0 ||
            input.biayaOperasional < 0 ||
            input.biayaPerTransaksiAwal <= 0 ||
            input.gudangKeluar.values.any((v) => !v.isFinite || v < 0)) {
          throw const ApiException(
              'Input mutu tidak valid: nilai tidak boleh negatif dan biaya awal harus > 0');
        }
        state.input = input;
        _log(
            oleh,
            'INPUT MUTU',
            'Gudang keluar ${input.gudangKeluar}, di luar sistem ${input.transaksiDiLuarSistem}, '
                'biaya ${input.biayaOperasional}');
        _changed();
      });

  @override
  Future<List<HargaAgregat>> laporanHarga() async {
    final batas = clock().subtract(const Duration(days: 30));
    final grup = <String, ({double vol, int nilai, Set<String> warga})>{};
    for (final t in state.transaksi.values) {
      if (t.jenis != JenisTransaksi.setor ||
          t.status != StatusTransaksi.valid ||
          t.dibuat.isBefore(batas)) {
        continue;
      }
      for (final i in t.items) {
        final key = '${t.kampungId}|${i.barangId}';
        final g = grup[key] ?? (vol: 0.0, nilai: 0, warga: <String>{});
        grup[key] = (
          vol: g.vol + i.qty,
          nilai: g.nilai + i.nilai,
          warga: g.warga..add(t.wargaId ?? '-'),
        );
      }
    }
    return [
      for (final e in grup.entries)
        if (e.value.warga.length >= 3)
          HargaAgregat(e.key.split('|')[0], e.key.split('|')[1], e.value.vol,
              e.value.nilai, e.value.warga.length)
    ]..sort((a, b) => a.kampungId.compareTo(b.kampungId));
  }

  @override
  Future<Dashboard> dashboard() async {
    final now = clock();
    final dari = DateTime(now.year, now.month, now.day - 30);
    bool di(DateTime d) => !d.isBefore(dari) && !d.isAfter(now);
    final valid = state.transaksi.values
        .where((t) => t.status == StatusTransaksi.valid)
        .toList();
    final periode = valid.where((t) => di(t.dibuat)).toList();
    final n = periode.length;

    // 1. Lama pembayaran ke warga (hari), di-clamp >= 0 terhadap clock skew.
    final dibayar = valid.where((t) =>
        t.jenis == JenisTransaksi.setor &&
        t.dibayar != null &&
        di(t.dibayar!));
    final lamaBayar = dibayar.isEmpty
        ? null
        : dibayar.map((t) {
              final h = t.dibayar!.difference(t.dibuat).inHours / 24;
              return h < 0 ? 0.0 : h;
            }).reduce((a, b) => a + b) /
            dibayar.length;

    // 2. Pengiriman tidak memenuhi standar (%).
    final kiriman = periode.where((t) => t.jenis == JenisTransaksi.kirim);
    final dikonfirmasi =
        kiriman.where((t) => state.konfirmasi.containsKey(t.id)).toList();
    final tidakStandar = dikonfirmasi
        .where((t) => !_statusKiriman(t).memenuhiStandar)
        .length;
    final pctTidakStandar = dikonfirmasi.isEmpty
        ? null
        : 100 * tidakStandar / dikonfirmasi.length;

    // 3. Transaksi tercatat di sistem (%).
    final luar = state.input.transaksiDiLuarSistem;
    final pctTercatat = n + luar == 0 ? null : 100 * n / (n + luar);

    // 4. Selisih catatan operasional (%): log sistem vs catatan gudang.
    final sistemKeluar = <String, double>{};
    for (final t in kiriman) {
      for (final i in t.items) {
        sistemKeluar[i.barangId] = (sistemKeluar[i.barangId] ?? 0) + i.qty;
      }
    }
    double selisih = 0, totalGudang = 0;
    state.input.gudangKeluar.forEach((barang, gudang) {
      selisih += (gudang - (sistemKeluar[barang] ?? 0)).abs();
      totalGudang += gudang;
    });
    final pctSelisih = totalGudang == 0 ? null : 100 * selisih / totalGudang;

    // 5. Biaya per transaksi (indeks terhadap kondisi awal) - aman dari bagi 0.
    final indeksBiaya = (n == 0 || state.input.biayaPerTransaksiAwal <= 0)
        ? null
        : 100 *
            (state.input.biayaOperasional / n) /
            state.input.biayaPerTransaksiAwal;

    final sinkronCepat = periode
        .where((t) =>
            t.diterimaCloud != null &&
            t.diterimaCloud!.difference(t.dibuat).inHours <= 24)
        .length;
    final kirimanLama =
        kiriman.where((t) => now.difference(t.dibuat).inDays >= 1).toList();
    final terlacak =
        kirimanLama.where((t) => state.konfirmasi.containsKey(t.id)).length;

    final menunggu = valid.where(
        (t) => t.jenis == JenisTransaksi.setor && t.dibayar == null);

    // Agregat bisnis per distrik, agen, & komoditas (30 hari terakhir)
    final kampungById = {for (final k in state.kampung) k.id: k};
    final barangById = {for (final b in state.barang) b.id: b};
    final agenById = {for (final a in state.agen) a.id: a};

    var totalSetor = 0;
    var totalKirim = 0;
    var totalOngkos = 0;
    var totalBerat = 0.0;
    final perDistrik = <String, ({int tx, double kg, int nilai})>{};
    final perAgen = <String, ({int tx, int nilai})>{};
    final perKomoditas = <String, ({double qty, int nilai})>{};

    for (final t in periode) {
      if (t.jenis == JenisTransaksi.setor) {
        totalSetor += t.total;
      } else {
        totalKirim += t.total;
      }
      totalOngkos += t.tarif;

      var beratTx = 0.0;
      for (final item in t.items) {
        final b = barangById[item.barangId];
        beratTx += item.qty * (b?.kgPerSatuan ?? 1.0);
        final prevK = perKomoditas[item.barangId] ?? (qty: 0.0, nilai: 0);
        perKomoditas[item.barangId] = (
          qty: prevK.qty + item.qty,
          nilai: prevK.nilai + item.nilai,
        );
      }
      totalBerat += beratTx;

      final distrik = kampungById[t.kampungId]?.distrik ?? t.kampungId;
      final prevD = perDistrik[distrik] ?? (tx: 0, kg: 0.0, nilai: 0);
      perDistrik[distrik] = (
        tx: prevD.tx + 1,
        kg: prevD.kg + beratTx,
        nilai: prevD.nilai + t.total,
      );

      final prevA = perAgen[t.agenId] ?? (tx: 0, nilai: 0);
      perAgen[t.agenId] = (tx: prevA.tx + 1, nilai: prevA.nilai + t.total);
    }

    final totalSudahDibayar = dibayar.fold<int>(0, (s, t) => s + t.total);
    final rekapDistrik = [
      for (final e in perDistrik.entries)
        RekapDistrik(
          distrik: e.key,
          transaksi: e.value.tx,
          beratKg: e.value.kg,
          nilai: e.value.nilai,
        ),
    ]..sort((a, b) => b.nilai.compareTo(a.nilai));

    final rekapAgen = [
      for (final e in perAgen.entries)
        RekapAgen(
          agenId: e.key,
          nama: agenById[e.key]?.nama ?? e.key,
          transaksi: e.value.tx,
          nilai: e.value.nilai,
        ),
    ]..sort((a, b) => b.transaksi.compareTo(a.transaksi));

    final topKomoditas = [
      for (final e in perKomoditas.entries)
        RekapKomoditas(
          barangId: e.key,
          nama: barangById[e.key]?.nama ?? e.key,
          satuan: barangById[e.key]?.satuan ?? '',
          qty: e.value.qty,
          nilai: e.value.nilai,
        ),
    ]..sort((a, b) => b.nilai.compareTo(a.nilai));

    return Dashboard(
      dari: dari,
      sampai: now,
      jumlahTransaksi: n,
      menungguBayar: menunggu.length,
      nilaiMenungguBayar: menunggu.fold(0, (s, t) => s + t.total),
      kirimanBelumDikonfirmasi: valid
          .where((t) =>
              t.jenis == JenisTransaksi.kirim &&
              !state.konfirmasi.containsKey(t.id))
          .length,
      antreanHub: antreanHub?.call() ?? 0,
      input: state.input,
      totalNilaiSetor: totalSetor,
      totalNilaiKirim: totalKirim,
      totalOngkosAngkut: totalOngkos,
      totalSudahDibayar: totalSudahDibayar,
      totalBeratKg: totalBerat,
      totalWarga: state.warga.length,
      rekapDistrik: rekapDistrik,
      rekapAgen: rekapAgen,
      topKomoditas: topKomoditas.take(6).toList(),
      mov: [
        Indikator(
          kode: 'M1',
          nama: 'Selisih catatan operasional',
          satuan: '%',
          baseline: 14,
          targetPilot: 5,
          targetMov: 5,
          nilai: pctSelisih,
          makinKecilMakinBaik: true,
          metode: 'Log sistem dibanding catatan keluar gudang (stock opname)',
        ),
        Indikator(
          kode: 'M2',
          nama: 'Lama pembayaran ke warga',
          satuan: 'hari',
          baseline: 14,
          targetPilot: 5,
          targetMov: 7,
          nilai: lamaBayar,
          makinKecilMakinBaik: true,
          metode: 'Selisih tanggal transaksi dan tanggal batch dibayar',
        ),
        Indikator(
          kode: 'M3',
          nama: 'Pengiriman tidak memenuhi standar',
          satuan: '%',
          baseline: 17,
          targetPilot: 12,
          targetMov: 10,
          nilai: pctTidakStandar,
          makinKecilMakinBaik: true,
          metode:
              'Konfirmasi QR toko: tidak sesuai, atau diterima lebih dari $batasHariKirim hari',
        ),
        Indikator(
          kode: 'M4',
          nama: 'Transaksi tercatat di sistem',
          satuan: '%',
          baseline: 0,
          targetPilot: 60,
          targetMov: 70,
          nilai: pctTercatat,
          makinKecilMakinBaik: false,
          metode: 'Transaksi sistem dibagi total (termasuk sampel buku agen)',
        ),
        Indikator(
          kode: 'M5',
          nama: 'Biaya per transaksi (indeks)',
          satuan: '%',
          baseline: 100,
          targetPilot: 105,
          targetMov: 100,
          nilai: indeksBiaya,
          makinKecilMakinBaik: true,
          metode: 'Biaya operasional dibagi jumlah transaksi, dibanding awal',
        ),
      ],
      pendukung: [
        Indikator(
          kode: 'P1',
          nama: 'Tersinkron ke cloud dalam 24 jam',
          satuan: '%',
          baseline: 0,
          targetPilot: 98,
          targetMov: 98,
          nilai: n == 0 ? null : 100 * sinkronCepat / n,
          makinKecilMakinBaik: false,
          metode: 'Waktu diterima cloud dikurangi waktu dicatat di perangkat',
        ),
        Indikator(
          kode: 'P2',
          nama: 'Ketertelusuran QR kiriman',
          satuan: '%',
          baseline: 0,
          targetPilot: 95,
          targetMov: 95,
          nilai:
              kirimanLama.isEmpty ? null : 100 * terlacak / kirimanLama.length,
          makinKecilMakinBaik: false,
          metode: 'Kiriman (umur >= 1 hari) yang QR-nya sudah dipindai toko',
        ),
      ],
    );
  }

  // ---------------------------------------------------------------- ekspor CSV

  @override
  Future<String> eksporCsv(JenisLaporan jenis) async {
    final kampungById = {for (final k in state.kampung) k.id: k};
    final barangById = {for (final b in state.barang) b.id: b};
    final tokoById = {for (final t in state.toko) t.id: t};

    switch (jenis) {
      case JenisLaporan.transaksi:
        final daftar = state.transaksi.values.toList()
          ..sort((a, b) => b.dibuat.compareTo(a.dibuat));
        return buatCsv(
          const [
            'ID Transaksi',
            'Tanggal Dibuat',
            'Jenis',
            'Status',
            'Agen',
            'Kampung',
            'Distrik',
            'Zona',
            'Pihak (Warga/Toko)',
            'Rincian Barang',
            'Total Berat (kg)',
            'Nilai Barang (Rp)',
            'Tarif Angkut (Rp)',
            'Total Bersih (Rp)',
            'Batch Bayar',
            'Tanggal Dibayar',
            'Diterima Server',
          ],
          [
            for (final t in daftar)
              () {
                final k = kampungById[t.kampungId];
                final pihak = t.jenis == JenisTransaksi.setor
                    ? (state.warga[t.wargaId]?.nama ?? t.wargaId ?? '-')
                    : (tokoById[t.tokoId]?.nama ?? t.tokoId ?? '-');
                final beratKg = t.items.fold<double>(
                  0,
                  (sum, i) =>
                      sum + i.qty * (barangById[i.barangId]?.kgPerSatuan ?? 0),
                );
                final rincian = t.items
                    .map((i) =>
                        '${barangById[i.barangId]?.nama ?? i.barangId} x${i.qty}')
                    .join('; ');
                return <Object?>[
                  t.id,
                  t.dibuat.toIso8601String(),
                  t.jenis.name,
                  t.status.name,
                  t.agenId,
                  k?.nama ?? t.kampungId,
                  k?.distrik ?? '-',
                  k?.zona ?? '',
                  pihak,
                  rincian,
                  beratKg.toStringAsFixed(2),
                  t.nilaiBarang,
                  t.tarif,
                  t.total,
                  t.batchId ?? '',
                  t.dibayar?.toIso8601String() ?? '',
                  t.diterimaCloud?.toIso8601String() ?? '',
                ];
              }(),
          ],
        );

      case JenisLaporan.pembayaran:
        final daftar = state.batch.reversed.toList();
        return buatCsv(
          const [
            'ID Batch',
            'Tanggal Buat',
            'Jumlah Transaksi',
            'Total Pembayaran (Rp)',
            'Status',
            'Penyetuju',
            'Tanggal Dibayar',
            'Daftar ID Transaksi',
          ],
          [
            for (final b in daftar)
              <Object?>[
                b.id,
                b.tanggal.toIso8601String(),
                b.transaksiIds.length,
                b.total,
                b.status.name,
                b.penyetuju ?? '',
                b.dibayar?.toIso8601String() ?? '',
                b.transaksiIds.join('; '),
              ],
          ],
        );

      case JenisLaporan.mov:
        final d = await dashboard();
        return buatCsv(
          const [
            'Kode',
            'Kelompok',
            'Indikator',
            'Nilai Saat Ini',
            'Satuan',
            'Baseline',
            'Target Pilot',
            'Target MOV',
            'Status Tercapai',
            'Metode Pengukuran',
          ],
          [
            for (final i in d.mov)
              <Object?>[
                i.kode,
                'MOV',
                i.nama,
                i.nilai == null ? '' : i.nilai!.toStringAsFixed(2),
                i.satuan,
                i.baseline,
                i.targetPilot,
                i.targetMov,
                i.nilai == null
                    ? 'Belum Ada Data'
                    : (i.tercapai ? 'Tercapai' : 'Belum Tercapai'),
                i.metode,
              ],
            for (final i in d.pendukung)
              <Object?>[
                i.kode,
                'Pendukung',
                i.nama,
                i.nilai == null ? '' : i.nilai!.toStringAsFixed(2),
                i.satuan,
                i.baseline,
                i.targetPilot,
                i.targetMov,
                i.nilai == null
                    ? 'Belum Ada Data'
                    : (i.tercapai ? 'Tercapai' : 'Belum Tercapai'),
                i.metode,
              ],
          ],
        );

      case JenisLaporan.audit:
        final daftar = state.audit.reversed.take(1000).toList();
        return buatCsv(
          const ['Waktu', 'Pelaku', 'Aksi', 'Detail', 'Perangkat'],
          [
            for (final l in daftar)
              <Object?>[
                l.waktu.toIso8601String(),
                l.siapa,
                l.aksi,
                l.detail,
                l.perangkat ?? '',
              ],
          ],
        );
    }
  }

  // ---------------------------------------------------------------- backup & restore

  BackupRingkasan _ringkasanState(CloudState s) => BackupRingkasan(
        kampung: s.kampung.length,
        barang: s.barang.length,
        agen: s.agen.length,
        toko: s.toko.length,
        warga: s.warga.length,
        transaksi: s.transaksi.length,
        batch: s.batch.length,
      );

  @override
  Future<BackupSnapshot> buatBackup(String oleh) async {
    final raw = state.toJson();
    // Jangan pernah mengekspor token sesi aktif ke berkas backup.
    raw['sesi'] = <Object?>[];
    final checksum = hitungChecksumBackup(raw);
    final ringkasan = _ringkasanState(state);
    _log(
      oleh,
      'BACKUP DATA',
      'Snapshot dibuat (${ringkasan.transaksi} transaksi, ${ringkasan.warga} warga, sha256:${checksum.substring(0, 12)})',
    );
    _changed();
    return BackupSnapshot(
      versiSkema: BackupSnapshot.versiSkemaSaatIni,
      dibuatPada: clock(),
      dibuatOleh: oleh,
      checksumSha256: checksum,
      ringkasan: ringkasan,
      data: raw,
    );
  }

  @override
  Future<BackupRingkasan> pulihkanBackup(
    BackupSnapshot snapshot,
    String oleh, {
    String? pertahankanTokenSesi,
  }) =>
      writeLock.jalankan(() async {
        if (snapshot.versiSkema != BackupSnapshot.versiSkemaSaatIni) {
          throw ApiException(
            'Versi skema backup (${snapshot.versiSkema}) tidak didukung server ini',
          );
        }
        if (!snapshot.checksumValid) {
          throw const ApiException(
            'Checksum SHA-256 backup tidak cocok. Berkas mungkin rusak atau diubah.',
          );
        }
        final CloudState pulih;
        try {
          pulih = CloudState.fromJson(snapshot.data);
        } catch (e) {
          throw ApiException('Isi data backup tidak valid: $e');
        }
        if (pulih.tarif.isEmpty) {
          throw const ApiException(
              'Backup tidak memiliki konfigurasi tarif angkut yang valid');
        }

        // Pertahankan sesi admin yang sedang menjalankan restore + hash PIN Kantor jika backup kosong.
        final kunciKantor = kunciPinPeran(Peran.manajer, idAkunManajer);
        final pinKantorLama = state.pinHash[kunciKantor];
        final sesiAdminSaatIni = pertahankanTokenSesi == null
            ? null
            : state.sesi[pertahankanTokenSesi];

        state.kampung = pulih.kampung;
        state.barang = pulih.barang;
        state.agen = pulih.agen;
        state.toko = pulih.toko;
        state.tarif = pulih.tarif;
        state.warga
          ..clear()
          ..addAll(pulih.warga);
        state.transaksi
          ..clear()
          ..addAll(pulih.transaksi);
        state.konfirmasi
          ..clear()
          ..addAll(pulih.konfirmasi);
        state.batch
          ..clear()
          ..addAll(pulih.batch);
        state.audit
          ..clear()
          ..addAll(pulih.audit);
        state.diproses
          ..clear()
          ..addAll(pulih.diproses);
        state.input = pulih.input;
        state.pinHash
          ..clear()
          ..addAll(pulih.pinHash);
        if (!state.pinHash.containsKey(kunciKantor) &&
            _pinKantorEnvHash == null &&
            pinKantorLama != null) {
          state.pinHash[kunciKantor] = pinKantorLama;
        }
        // Cabut semua sesi perangkat lama setelah restore, kecuali sesi Admin Kantor pemanggil.
        state.sesi.clear();
        if (sesiAdminSaatIni != null) {
          state.sesi[sesiAdminSaatIni.token] = sesiAdminSaatIni;
        }

        final ringkasan = _ringkasanState(state);
        _log(
          oleh,
          'PULIHKAN BACKUP',
          'Database dipulihkan dari snapshot ${tanggalJam(snapshot.dibuatPada)} '
              '(${ringkasan.transaksi} transaksi, ${ringkasan.warga} warga)',
        );
        _changed();
        return ringkasan;
      });

  @override
  Future<List<int>?> ambilMedia(String fotoId) async => null;

  void _catatMutasiInternal({
    required String barangId,
    required JenisMutasiStok jenis,
    required double qty,
    required double saldoBaru,
    required String keterangan,
    required String oleh,
    String? referensiId,
  }) {
    final now = clock();
    state.mutasiStok.add(MutasiStok(
      id: 'STK-${now.microsecondsSinceEpoch}-${state.mutasiStok.length + 1}',
      barangId: barangId,
      jenis: jenis,
      qty: qty,
      saldoSetelah: saldoBaru,
      keterangan: keterangan,
      oleh: oleh,
      waktu: now,
      referensiId: referensiId,
    ));
    if (state.mutasiStok.length > 1000) {
      state.mutasiStok.removeRange(0, state.mutasiStok.length - 1000);
    }
  }

  void _terapkanStokTransaksi(
    Transaksi t, {
    required bool balik,
    required String oleh,
  }) {
    final isMasuk =
        (t.jenis == JenisTransaksi.setor && !balik) ||
        (t.jenis == JenisTransaksi.kirim && balik);
    for (final item in t.items) {
      final lama = state.stok[item.barangId] ?? 0;
      final baru = isMasuk ? (lama + item.qty) : (lama - item.qty);
      state.stok[item.barangId] = baru;
      _catatMutasiInternal(
        barangId: item.barangId,
        jenis: isMasuk ? JenisMutasiStok.masuk : JenisMutasiStok.keluar,
        qty: item.qty,
        saldoBaru: baru,
        keterangan: balik
            ? 'Pembatalan ${t.jenis.name} ${t.id}'
            : (t.jenis == JenisTransaksi.setor
                ? 'Setor warga (${t.id})'
                : 'Kiriman ke toko (${t.id})'),
        oleh: oleh,
        referensiId: t.id,
      );
    }
  }

  @override
  Future<List<RingkasanStok>> daftarStok() async => [
        for (final b in state.barang)
          RingkasanStok(barang: b, saldo: state.stok[b.id] ?? 0),
      ];

  @override
  Future<List<MutasiStok>> riwayatStok({
    String? barangId,
    int batas = 200,
  }) async {
    final filter = barangId?.trim();
    final cocok = state.mutasiStok.reversed.where(
      (m) => filter == null || filter.isEmpty || m.barangId == filter,
    );
    return cocok.take(batas).toList();
  }

  @override
  Future<RingkasanStok> catatMutasiStok({
    required String barangId,
    required JenisMutasiStok jenis,
    required double qty,
    required String keterangan,
    required String oleh,
  }) =>
      writeLock.jalankan(() async {
        final idx = state.barang.indexWhere((b) => b.id == barangId);
        if (idx < 0) {
          throw ApiException('Barang $barangId tidak ditemukan',
              statusCode: 404);
        }
        if (!qty.isFinite ||
            (jenis == JenisMutasiStok.penyesuaian ? qty < 0 : qty <= 0) ||
            qty > 1000000) {
          throw const ApiException('Jumlah mutasi stok tidak valid');
        }
        final ket = keterangan.trim();
        if (ket.length < 3) {
          throw const ApiException('Keterangan mutasi stok minimal 3 karakter');
        }
        final lama = state.stok[barangId] ?? 0;
        final baru = switch (jenis) {
          JenisMutasiStok.masuk => lama + qty,
          JenisMutasiStok.keluar => lama - qty,
          JenisMutasiStok.penyesuaian => qty,
        };
        if (baru < 0 && jenis == JenisMutasiStok.keluar) {
          throw ApiException(
            'Saldo stok ${state.barang[idx].nama} tidak mencukupi (tersedia: $lama)',
          );
        }
        state.stok[barangId] = baru;
        _catatMutasiInternal(
          barangId: barangId,
          jenis: jenis,
          qty: qty,
          saldoBaru: baru,
          keterangan: ket,
          oleh: oleh,
        );
        _log(
          oleh,
          'STOK ${jenis.name.toUpperCase()}',
          '${state.barang[idx].nama}: ${jenis == JenisMutasiStok.penyesuaian ? 'disesuaikan menjadi $baru' : '$qty'} (saldo: $baru)',
        );
        _changed();
        return RingkasanStok(barang: state.barang[idx], saldo: baru);
      });

  @override
  Future<RingkasanStok> aturStokMinimum({
    required String barangId,
    required double stokMinimum,
    required String oleh,
  }) =>
      writeLock.jalankan(() async {
        final idx = state.barang.indexWhere((b) => b.id == barangId);
        if (idx < 0) {
          throw ApiException('Barang $barangId tidak ditemukan',
              statusCode: 404);
        }
        if (!stokMinimum.isFinite || stokMinimum < 0 || stokMinimum > 1000000) {
          throw const ApiException('Batas stok minimum tidak valid');
        }
        final diperbarui = state.barang[idx].copyWith(stokMinimum: stokMinimum);
        state.barang[idx] = diperbarui;
        _log(
          oleh,
          'BATAS STOK',
          '${diperbarui.nama}: batas minimum $stokMinimum ${diperbarui.satuan}',
        );
        _changed();
        return RingkasanStok(
          barang: diperbarui,
          saldo: state.stok[barangId] ?? 0,
        );
      });
}

String _dua(int n) => n.toString().padLeft(2, '0');

class _AkumulasiWargaBatch {
  int jumlahTransaksi = 0;
  int nilaiBruto = 0;
  int potonganTarif = 0;
  int totalDiterima = 0;
  final List<String> transaksiIds = [];
}
