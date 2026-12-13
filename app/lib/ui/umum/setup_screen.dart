import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:papua_core/papua_core.dart';

import '../../state/app_state.dart';
import 'widgets.dart';

/// Mem-parsing hasil pindai QR Pairing server (`{"url":"http://..."}` atau URL langsung).
String? parseQrPairingUrl(String raw) {
  final teks = raw.trim();
  if (teks.isEmpty) return null;
  String? kandidat;
  if (teks.startsWith('{')) {
    try {
      final decoded = jsonDecode(teks);
      if (decoded is Map && decoded['url'] is String) {
        kandidat = (decoded['url'] as String).trim();
      }
    } catch (_) {
      return null;
    }
  } else {
    kandidat = teks;
  }
  if (kandidat == null || kandidat.isEmpty) return null;
  final uri = Uri.tryParse(kandidat);
  if (uri == null ||
      (uri.scheme != 'http' && uri.scheme != 'https') ||
      uri.host.isEmpty) {
    return null;
  }
  return kandidat.endsWith('/')
      ? kandidat.substring(0, kandidat.length - 1)
      : kandidat;
}

/// Layar awal: konfigurasi server lokal (Wi-Fi/Hotspot) dan masuk ke peran
/// perangkat (Agen, Toko, Kantor) dengan proteksi PIN.
class SetupScreen extends StatelessWidget {
  const SetupScreen({super.key});

  Future<void> _bukaDialogMasuk(
    BuildContext context,
    Peran peran,
    String pemilikId,
    String namaTampil,
  ) async {
    final s = AppScope.of(context);
    final auth = s.statusAuthTersedia;
    final perluKlaimKantor =
        peran == Peran.kantor && auth != null && !auth.kantorTerdaftar;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AppScope(
        state: s,
        child: _DialogPinMasuk(
          peran: peran,
          pemilikId: pemilikId,
          namaTampil: namaTampil,
          klaimKantorBaru: perluKlaimKantor,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final m = s.masterTersedia;
    final auth = s.statusAuthTersedia;
    String namaKampung(String id) => m?.kampungById[id]?.nama ?? id;

    Widget pilihan(Peran p, String id, String nama, String ket, IconData ikon,
        {bool akhir = false}) {
      final punyaPin = auth?.punyaPin(p, id);
      final kantorBelumKlaim =
          p == Peran.kantor && auth != null && !auth.kantorTerdaftar;
      return Column(children: [
        ListTile(
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          leading: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: Warna.utamaMuda,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(ikon, color: Warna.utama),
          ),
          title: Text(nama),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(ket),
              if (kantorBelumKlaim) ...[
                const SizedBox(height: 4),
                const Lencana('Buat PIN Admin pertama', warna: Warna.emas),
              ] else if (punyaPin == false) ...[
                const SizedBox(height: 4),
                const Lencana('PIN belum diatur Kantor', warna: Warna.kuning),
              ] else if (punyaPin == true) ...[
                const SizedBox(height: 4),
                const Lencana('Terlindungi PIN', warna: Warna.hijau),
              ],
            ],
          ),
          trailing: const Icon(Icons.lock_open_rounded,
              size: 18, color: Warna.redup),
          onTap: () => _bukaDialogMasuk(context, p, id, nama),
        ),
        if (!akhir) const Divider(indent: 76),
      ]);
    }

    Widget grup(String judul, List<Widget> isi) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Seksi(judul),
            Card(
                margin: EdgeInsets.zero,
                clipBehavior: Clip.antiAlias,
                child: Column(children: isi)),
          ],
        );

    final daftarAgen = m?.agenAktif ?? const <Agen>[];
    final daftarToko = m?.tokoAktif ?? const <Toko>[];

    return Scaffold(
      body: ListView(padding: EdgeInsets.zero, children: [
        NokenPatternHeader(
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 28),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                          color: Warna.emas,
                          borderRadius: BorderRadius.circular(18)),
                      child: const Icon(Icons.local_shipping_rounded,
                          color: Colors.white, size: 30),
                    ),
                    const SizedBox(height: 18),
                    const Text('PapuaLogistik Digital',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            height: 1.1)),
                    const SizedBox(height: 6),
                    Text(
                        'Distribusi Pegunungan Tengah yang aman ber-PIN & tetap jalan tanpa sinyal.',
                        style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.88),
                            fontSize: 15)),
                    const SizedBox(height: 22),
                    const _Alur(),
                  ]),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Seksi('Koneksi server'),
            const _KoneksiCard(),
            if (s.mode == ModeKoneksi.server && m == null) ...[
              const SizedBox(height: 12),
              Kotak(
                warna: Warna.kuningMuda,
                garis: Warna.kuning,
                child: const Text(
                  'Masukkan alamat IP laptop server di jaringan Wi-Fi / Hotspot lokal, '
                  'lalu ketuk "Tes & Muat Daftar Perangkat" untuk mengunduh daftar agen dan toko.',
                  style: TextStyle(fontSize: 13),
                ),
              ),
            ] else ...[
              if (daftarAgen.isNotEmpty)
                grup('Masuk sebagai agen distribusi', [
                  for (final (i, a) in daftarAgen.indexed)
                    pilihan(
                      Peran.agen,
                      a.id,
                      a.nama,
                      '${a.id} · ${a.kampungIds.map(namaKampung).join(', ')}',
                      Icons.person_pin_circle_rounded,
                      akhir: i == daftarAgen.length - 1,
                    ),
                ]),
              if (daftarToko.isNotEmpty)
                grup('Masuk sebagai toko kampung', [
                  for (final (i, t) in daftarToko.indexed)
                    pilihan(
                      Peran.toko,
                      t.id,
                      t.nama,
                      '${t.id} · ${namaKampung(t.kampungId)}',
                      Icons.storefront_rounded,
                      akhir: i == daftarToko.length - 1,
                    ),
                ]),
              grup('Masuk sebagai kantor koperasi', [
                pilihan(
                  Peran.kantor,
                  'KANTOR',
                  'Dashboard kantor',
                  'Logistik, keuangan, mutu, master data & PIN',
                  Icons.space_dashboard_rounded,
                  akhir: true,
                ),
              ]),
            ],
            if (!modeProduksi && s.mode == ModeKoneksi.demo) ...[
              const SizedBox(height: 16),
              Text(
                'Mode demo aktif (PIN contoh: $pinDemoDefault). '
                'Pada mode Server lapangan, Admin Kantor mengatur PIN tiap perangkat.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ]),
        ),
      ]),
    );
  }
}

class _DialogPinMasuk extends StatefulWidget {
  final Peran peran;
  final String pemilikId;
  final String namaTampil;
  final bool klaimKantorBaru;

  const _DialogPinMasuk({
    required this.peran,
    required this.pemilikId,
    required this.namaTampil,
    required this.klaimKantorBaru,
  });

  @override
  State<_DialogPinMasuk> createState() => _DialogPinMasukState();
}

class _DialogPinMasukState extends State<_DialogPinMasuk> {
  final _pin = TextEditingController();
  final _konfirmasi = TextEditingController();
  bool _loading = false;
  String? _galat;

  @override
  void dispose() {
    _pin.dispose();
    _konfirmasi.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final s = AppScope.of(context);
    final pin = _pin.text.trim();
    if (!RegExp(r'^\d{4,8}$').hasMatch(pin)) {
      setState(() => _galat = 'PIN harus berupa 4 sampai 8 digit angka');
      return;
    }
    if (widget.klaimKantorBaru && pin != _konfirmasi.text.trim()) {
      setState(() => _galat = 'Konfirmasi PIN tidak cocok');
      return;
    }
    setState(() {
      _loading = true;
      _galat = null;
    });
    try {
      if (widget.klaimKantorBaru) {
        await s.klaimKantorDenganPin(pin);
      } else {
        await s.masukDenganPin(widget.peran, widget.pemilikId, pin);
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _galat = '$e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final isDemo = s.mode == ModeKoneksi.demo;
    return AlertDialog(
      title: Text(widget.klaimKantorBaru
          ? 'Buat PIN Admin Kantor'
          : 'Verifikasi PIN Perangkat'),
      content: SingleChildScrollView(
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.klaimKantorBaru
                    ? 'Server baru belum memiliki PIN Kantor. Buat PIN 4-8 digit untuk mengamankan Dashboard Kantor dan mengelola PIN Agen/Toko.'
                    : 'Masuk sebagai ${widget.namaTampil} (${widget.pemilikId})',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (isDemo) ...[
                const SizedBox(height: 8),
                Kotak(
                  warna: Warna.utamaMuda,
                  garis: Warna.utama.withValues(alpha: 0.3),
                  padding: const EdgeInsets.all(10),
                  child: const Text(
                    'Mode Demo · PIN contoh: $pinDemoDefault',
                    style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: Warna.utama),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              TextField(
                controller: _pin,
                autofocus: true,
                obscureText: true,
                maxLength: 8,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: widget.klaimKantorBaru
                      ? 'PIN Admin baru (4-8 digit)'
                      : 'Masukkan PIN (4-8 digit)',
                  prefixIcon: const Icon(Icons.pin_rounded),
                ),
                onSubmitted: (_) {
                  if (!widget.klaimKantorBaru) _submit();
                },
              ),
              if (widget.klaimKantorBaru) ...[
                const SizedBox(height: 10),
                TextField(
                  controller: _konfirmasi,
                  obscureText: true,
                  maxLength: 8,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Ulangi PIN Admin',
                    prefixIcon: Icon(Icons.verified_user_rounded),
                  ),
                  onSubmitted: (_) => _submit(),
                ),
              ],
              if (_galat != null) ...[
                const SizedBox(height: 10),
                Kotak(
                  warna: Warna.aksenMuda,
                  garis: Warna.aksen,
                  padding: const EdgeInsets.all(10),
                  child: Text(_galat!,
                      style: const TextStyle(
                          fontSize: 12.5,
                          color: Warna.aksen,
                          fontWeight: FontWeight.w600)),
                ),
              ],
            ]),
      ),
      actions: [
        TextButton(
          onPressed: _loading ? null : () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton.icon(
          onPressed: _loading ? null : _submit,
          icon: _loading
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white))
              : const Icon(Icons.login_rounded),
          label: Text(widget.klaimKantorBaru ? 'Simpan & Masuk' : 'Masuk'),
        ),
      ],
    );
  }
}

/// Ilustrasi kecil arsitektur: kampung -> hub -> cloud.
class _Alur extends StatelessWidget {
  const _Alur();
  @override
  Widget build(BuildContext context) {
    Widget simpul(IconData i, String t) => Column(children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.14),
                shape: BoxShape.circle),
            child: Icon(i, color: Colors.white, size: 22),
          ),
          const SizedBox(height: 6),
          Text(t,
              style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.85), fontSize: 12)),
        ]);
    Widget garis() => Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 20),
            child: Container(
                height: 2, color: Colors.white.withValues(alpha: 0.25)),
          ),
        );
    return Row(children: [
      simpul(Icons.phone_android_rounded, 'Kampung'),
      garis(),
      simpul(Icons.cell_tower_rounded, 'Hub'),
      garis(),
      simpul(Icons.cloud_rounded, 'Server'),
    ]);
  }
}

class _KoneksiCard extends StatefulWidget {
  const _KoneksiCard();
  @override
  State<_KoneksiCard> createState() => _KoneksiCardState();
}

class _KoneksiCardState extends State<_KoneksiCard> {
  final TextEditingController _url = TextEditingController();
  final TextEditingController _kunci = TextEditingController();
  bool _inisial = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_inisial) {
      final s = AppScope.of(context);
      _url.text = s.url;
      _kunci.text = s.kunci;
      _inisial = true;
    }
  }

  @override
  void dispose() {
    _url.dispose();
    _kunci.dispose();
    super.dispose();
  }

  Future<void> _pindaiQrServer() async {
    final s = AppScope.of(context);
    final urlHasil = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const _PindaiQrServerScreen()),
    );
    if (urlHasil == null || !mounted) return;
    _url.text = urlHasil;
    await s.aturKoneksi(ModeKoneksi.server, url: urlHasil);
    await s.cekServerDanMuatMaster();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (!modeProduksi) ...[
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<ModeKoneksi>(
                segments: const [
                  ButtonSegment(
                      value: ModeKoneksi.demo,
                      label: Text('Demo'),
                      icon: Icon(Icons.science)),
                  ButtonSegment(
                      value: ModeKoneksi.server,
                      label: Text('Server'),
                      icon: Icon(Icons.dns)),
                ],
                selected: {s.mode},
                onSelectionChanged: (v) => s.aturKoneksi(v.first),
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (s.mode == ModeKoneksi.demo)
            Text(
                'Hub dan server berjalan di dalam aplikasi. Cocok untuk pelatihan & demo tanpa laptop.',
                style: Theme.of(context).textTheme.bodySmall)
          else ...[
            TextField(
              controller: _url,
              decoration: const InputDecoration(
                labelText: 'URL Server Laptop / Hub',
                hintText: 'http://192.168.43.1:8080',
                helperText:
                    'Samakan Wi-Fi/Hotspot dengan laptop. Cek IP di terminal server.',
              ),
              keyboardType: TextInputType.url,
              onChanged: (v) => s.aturKoneksi(ModeKoneksi.server, url: v),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _kunci,
              decoration: const InputDecoration(
                  labelText: 'Kunci API (opsional, isi jika server pakai --kunci)'),
              obscureText: true,
              onChanged: (v) => s.aturKoneksi(ModeKoneksi.server, kunci: v),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: s.sedangCekServer ? null : _pindaiQrServer,
              icon: const Icon(Icons.qr_code_scanner_rounded),
              label: const Text('Pindai QR Server Laptop'),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: s.sedangCekServer ? null : s.cekServerDanMuatMaster,
              icon: s.sedangCekServer
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.wifi_find_rounded),
              label: const Text('Tes & Muat Daftar Perangkat'),
            ),
            if (s.infoServer != null) ...[
              const SizedBox(height: 10),
              Kotak(
                warna: Warna.hijauMuda,
                garis: Warna.hijau,
                padding: const EdgeInsets.all(10),
                child: Row(children: [
                  const Icon(Icons.check_circle_rounded,
                      color: Warna.hijau, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                      child: Text(s.infoServer!,
                          style: const TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w600))),
                ]),
              ),
            ],
            if (s.galatServer != null) ...[
              const SizedBox(height: 10),
              Kotak(
                warna: Warna.aksenMuda,
                garis: Warna.aksen,
                padding: const EdgeInsets.all(10),
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.error_outline,
                          color: Warna.aksen, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                          child: Text(s.galatServer!,
                              style: const TextStyle(fontSize: 12.5))),
                    ]),
              ),
            ],
          ],
        ]),
      ),
    );
  }
}

/// Layar kamera pemindai QR Pairing server laptop (`{"url":"http://192.168.x.x:8080"}`).
class _PindaiQrServerScreen extends StatefulWidget {
  const _PindaiQrServerScreen();

  @override
  State<_PindaiQrServerScreen> createState() => _PindaiQrServerScreenState();
}

class _PindaiQrServerScreenState extends State<_PindaiQrServerScreen> {
  final _ctrl = MobileScannerController();
  bool _selesai = false;
  String? _galat;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_selesai) return;
    for (final b in capture.barcodes) {
      final raw = b.rawValue;
      if (raw == null || raw.isEmpty) continue;
      final url = parseQrPairingUrl(raw);
      if (url != null) {
        _selesai = true;
        Navigator.pop(context, url);
        return;
      } else {
        setState(() => _galat = 'QR tidak dikenali. Pindai QR Pairing dari server laptop.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Pindai QR Server Laptop')),
      body: Stack(children: [
        MobileScanner(controller: _ctrl, onDetect: _onDetect),
        Positioned(
          left: 16,
          right: 16,
          bottom: 24,
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                _galat ??
                    'Arahkan kamera ke QR Code di terminal laptop atau halaman /pairing.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13.5,
                  color: _galat != null ? Warna.aksen : Warna.tinta,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}
