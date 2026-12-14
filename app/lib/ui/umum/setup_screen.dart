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

/// Layar Masuk (Login) realistis: Pengaturan Koneksi Server + QR Pairing
/// di bagian atas, serta form ID Pengguna + PIN (server mengenali peran otomatis).
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key});

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  final _idCtrl = TextEditingController();
  final _pinCtrl = TextEditingController();
  final _urlCtrl = TextEditingController();
  final _kunciCtrl = TextEditingController();
  bool _sembunyiPin = true;
  bool _memuat = false;
  bool _bukaKoneksi = false;
  String? _galat;
  bool _initCtrl = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initCtrl) {
      final s = AppScope.of(context);
      _urlCtrl.text = s.url;
      _kunciCtrl.text = s.kunci;
      _bukaKoneksi = s.mode == ModeKoneksi.server && !s.serverTerhubung;
      _initCtrl = true;
    }
  }

  @override
  void dispose() {
    _idCtrl.dispose();
    _pinCtrl.dispose();
    _urlCtrl.dispose();
    _kunciCtrl.dispose();
    super.dispose();
  }

  Future<void> _masuk() async {
    final s = AppScope.of(context);
    final id = _idCtrl.text.trim().toUpperCase();
    final pin = _pinCtrl.text.trim();
    if (id.isEmpty) {
      setState(() => _galat = 'Masukkan ID Pengguna (contoh: AG01, TK01, KEU01)');
      return;
    }
    if (!RegExp(r'^\d{4,8}$').hasMatch(pin)) {
      setState(() => _galat = 'PIN harus berupa 4 sampai 8 digit angka');
      return;
    }
    setState(() {
      _memuat = true;
      _galat = null;
    });
    try {
      await s.masukDenganIdPin(id, pin);
    } catch (e) {
      if (mounted) {
        setState(() {
          _memuat = false;
          _galat = e is ApiException ? e.pesan : '$e';
        });
      }
    }
  }

  Future<void> _simpanDanCekServer() async {
    final s = AppScope.of(context);
    final u = _urlCtrl.text.trim();
    if (u.isEmpty) {
      tampilkanPesan(context, 'Alamat server belum diisi', galat: true);
      return;
    }
    await s.aturKoneksi(
      ModeKoneksi.server,
      url: u,
      kunci: _kunciCtrl.text.trim(),
    );
    await s.cekServerDanMuatMaster();
    if (!mounted) return;
    if (s.serverTerhubung) {
      tampilkanPesan(context, 'Terhubung ke server: $u');
      setState(() => _bukaKoneksi = false);
    } else if (s.galatServer != null) {
      tampilkanPesan(context, s.galatServer!, galat: true);
    }
  }

  Future<void> _pindaiQrPairing() async {
    final hasil = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const _PindaiQrPairingScreen()),
    );
    if (hasil == null || !mounted) return;
    final urlParsed = parseQrPairingUrl(hasil);
    if (urlParsed == null) {
      tampilkanPesan(context, 'QR tidak berisi alamat server yang valid',
          galat: true);
      return;
    }
    _urlCtrl.text = urlParsed;
    await _simpanDanCekServer();
  }

  Future<void> _klaimManajerPertama() async {
    final s = AppScope.of(context);
    final pin1 = TextEditingController();
    final pin2 = TextEditingController();
    String? err;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Aktifkan Manajer Koperasi (MGR01)'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Buat PIN Manajer pertama (4–8 digit) untuk mengelola master data, tarif, dan PIN perangkat lain.',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: pin1,
                keyboardType: TextInputType.number,
                obscureText: true,
                maxLength: 8,
                decoration: const InputDecoration(
                    labelText: 'PIN Baru (4–8 digit)', counterText: ''),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: pin2,
                keyboardType: TextInputType.number,
                obscureText: true,
                maxLength: 8,
                decoration: InputDecoration(
                  labelText: 'Ulangi PIN Baru',
                  counterText: '',
                  errorText: err,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () async {
                final p1 = pin1.text.trim();
                if (!RegExp(r'^\d{4,8}$').hasMatch(p1)) {
                  setD(() => err = 'PIN harus 4–8 digit angka');
                  return;
                }
                if (p1 != pin2.text.trim()) {
                  setD(() => err = 'Konfirmasi PIN tidak cocok');
                  return;
                }
                try {
                  await s.klaimKantorDenganPin(p1);
                  if (ctx.mounted) Navigator.pop(ctx);
                } catch (e) {
                  setD(() => err = e is ApiException ? e.pesan : '$e');
                }
              },
              child: const Text('Simpan & Masuk'),
            ),
          ],
        ),
      ),
    );
    pin1.dispose();
    pin2.dispose();
  }

  void _bukaDaftarAkunDemo() {
    const akunDemo = [
      ('AG01', 'Agen Distribusi · Yosep Wenda (Kurima)', Icons.person_pin_circle),
      ('AG02', 'Agen Distribusi · Maria Kogoya (Bokondini)', Icons.person_pin_circle),
      ('TK01', 'Toko Kampung · Toko Kurima Jaya', Icons.storefront),
      ('TK02', 'Toko Kampung · Kios Kayo', Icons.storefront),
      ('KEU01', 'Keuangan · Batch Pembayaran & CSV', Icons.payments),
      ('LOG01', 'Logistik · Status Kiriman & Estafet', Icons.local_shipping),
      ('MUTU01', 'Petugas Mutu · Stock Opname & Audit', Icons.fact_check),
      ('MGR01', 'Manajer Koperasi · Akses Penuh', Icons.admin_panel_settings),
    ];
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.65,
          maxChildSize: 0.9,
          builder: (_, scrollCtrl) => ListView(
            controller: scrollCtrl,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            children: [
              const Text(
                'Daftar Akun Demo (PIN: $pinDemoDefault)',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              const Text(
                'Ketuk satu akun untuk mengisi otomatis ID Pengguna dan PIN.',
                style: TextStyle(fontSize: 12.5, color: Warna.redup),
              ),
              const SizedBox(height: 10),
              for (final (id, ket, ikon) in akunDemo)
                ListTile(
                  dense: true,
                  leading: CircleAvatar(
                    backgroundColor: Warna.utamaMuda,
                    foregroundColor: Warna.utama,
                    child: Icon(ikon, size: 20),
                  ),
                  title: Text(id,
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text(ket, style: const TextStyle(fontSize: 12)),
                  trailing: const Icon(Icons.login_rounded, size: 18),
                  onTap: () {
                    _idCtrl.text = id;
                    _pinCtrl.text = pinDemoDefault;
                    setState(() => _galat = null);
                    Navigator.pop(ctx);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final auth = s.statusAuthTersedia;
    final belumAdaManajer = auth != null && !auth.kantorTerdaftar;

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            NokenPatternHeader(
              borderRadius: BorderRadius.circular(radiusKartu),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.local_shipping_rounded,
                              color: Colors.white),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'PapuaLogistik Digital',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                'Koperasi Logistik Pegunungan Tengah',
                                style: TextStyle(
                                  color: Warna.emasMuda,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const ServerStatusBadge(terang: true),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Kartu Pengaturan Koneksi Server + QR Pairing (ringkas & dapat dilipat)
            Card(
              clipBehavior: Clip.antiAlias,
              child: ExpansionTile(
                shape: const Border(),
                initiallyExpanded: _bukaKoneksi,
                onExpansionChanged: (v) => setState(() => _bukaKoneksi = v),
                leading: Icon(
                  s.mode == ModeKoneksi.demo
                      ? Icons.phonelink_setup_rounded
                      : (s.serverTerhubung
                          ? Icons.wifi_rounded
                          : Icons.wifi_off_rounded),
                  color: s.mode == ModeKoneksi.server && !s.serverTerhubung
                      ? Warna.aksen
                      : Warna.utama,
                ),
                title: const Text('Koneksi Server',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(
                  s.mode == ModeKoneksi.demo
                      ? 'Mode Demo (data simulasi di HP)'
                      : (s.serverTerhubung
                          ? 'Terhubung · ${s.url}'
                          : 'Belum terhubung · ${s.url}'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12),
                ),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (!modeProduksi) ...[
                          SegmentedButton<ModeKoneksi>(
                            segments: const [
                              ButtonSegment(
                                value: ModeKoneksi.demo,
                                label: Text('Mode Demo'),
                                icon: Icon(Icons.smartphone_rounded, size: 16),
                              ),
                              ButtonSegment(
                                value: ModeKoneksi.server,
                                label: Text('Server Lokal'),
                                icon: Icon(Icons.dns_rounded, size: 16),
                              ),
                            ],
                            selected: {s.mode},
                            onSelectionChanged: (sel) =>
                                s.aturKoneksi(sel.first),
                          ),
                          const SizedBox(height: 12),
                        ],
                        if (s.mode == ModeKoneksi.server) ...[
                          FilledButton.tonalIcon(
                            onPressed: _pindaiQrPairing,
                            icon: const Icon(Icons.qr_code_scanner_rounded),
                            label: const Text('Pindai QR Server Laptop'),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _urlCtrl,
                            keyboardType: TextInputType.url,
                            decoration: const InputDecoration(
                              labelText: 'URL Server Laptop',
                              hintText: 'http://192.168.43.1:8080',
                              prefixIcon: Icon(Icons.link_rounded),
                            ),
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _kunciCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Kunci API (opsional)',
                              prefixIcon: Icon(Icons.vpn_key_outlined),
                            ),
                          ),
                          if (s.galatServer != null) ...[
                            const SizedBox(height: 8),
                            Text(s.galatServer!,
                                style: const TextStyle(
                                    fontSize: 12, color: Warna.aksen)),
                          ],
                          const SizedBox(height: 10),
                          FilledButton.icon(
                            onPressed: s.sedangCekServer
                                ? null
                                : _simpanDanCekServer,
                            icon: s.sedangCekServer
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2, color: Colors.white),
                                  )
                                : const Icon(Icons.check_circle_outline),
                            label: const Text('Simpan & Cek Koneksi'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 14),

            // Banner aktivasi awal jika server produksi belum memiliki PIN Manajer
            if (belumAdaManajer) ...[
              Card(
                color: Warna.emasMuda.withValues(alpha: 0.35),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Pengaturan Awal Server',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Server ini belum memiliki PIN Manajer Koperasi (MGR01). Aktifkan akun Manajer pertama terlebih dahulu.',
                        style: TextStyle(fontSize: 12.5),
                      ),
                      const SizedBox(height: 10),
                      FilledButton.icon(
                        onPressed: _klaimManajerPertama,
                        icon: const Icon(Icons.admin_panel_settings_rounded),
                        label: const Text('Buat PIN Manajer Pertama (MGR01)'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
            ],

            // Form Utama: ID Pengguna + PIN
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Masuk ke Aplikasi',
                      style:
                          TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Masukkan ID Pengguna dan PIN. Sistem otomatis mengenali peran Anda.',
                      style: TextStyle(fontSize: 12.5, color: Warna.redup),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _idCtrl,
                      textCapitalization: TextCapitalization.characters,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'ID Pengguna',
                        hintText: 'Contoh: AG01, TK01, KEU01, LOG01, MUTU01, MGR01',
                        prefixIcon: Icon(Icons.badge_outlined),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _pinCtrl,
                      keyboardType: TextInputType.number,
                      obscureText: _sembunyiPin,
                      maxLength: 8,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _masuk(),
                      decoration: InputDecoration(
                        labelText: 'PIN (4–8 digit)',
                        counterText: '',
                        prefixIcon: const Icon(Icons.pin_outlined),
                        suffixIcon: IconButton(
                          icon: Icon(_sembunyiPin
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined),
                          onPressed: () =>
                              setState(() => _sembunyiPin = !_sembunyiPin),
                        ),
                      ),
                    ),
                    if (_galat != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Warna.aksen.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          _galat!,
                          style: const TextStyle(
                              color: Warna.aksen,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: _memuat ? null : _masuk,
                      icon: _memuat
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.login_rounded),
                      label: const Text('Masuk'),
                    ),
                    if (!modeProduksi) ...[
                      const SizedBox(height: 8),
                      TextButton.icon(
                        onPressed: _bukaDaftarAkunDemo,
                        icon: const Icon(Icons.groups_2_outlined, size: 18),
                        label: const Text('Daftar Akun Demo'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Layar pemindai kamera QR untuk pairing URL server laptop secara instan.
class _PindaiQrPairingScreen extends StatefulWidget {
  const _PindaiQrPairingScreen();

  @override
  State<_PindaiQrPairingScreen> createState() => _PindaiQrPairingScreenState();
}

class _PindaiQrPairingScreenState extends State<_PindaiQrPairingScreen> {
  bool _selesai = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Pindai QR Server Laptop')),
      body: Stack(
        children: [
          MobileScanner(
            onDetect: (capture) {
              if (_selesai) return;
              for (final b in capture.barcodes) {
                final v = b.rawValue;
                if (v != null && v.trim().isNotEmpty) {
                  _selesai = true;
                  Navigator.pop(context, v.trim());
                  return;
                }
              }
            },
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              margin: const EdgeInsets.all(20),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.72),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                'Arahkan kamera ke QR Code di terminal laptop atau halaman /pairing.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white, fontSize: 13),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
