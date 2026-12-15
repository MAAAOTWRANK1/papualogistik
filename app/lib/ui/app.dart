import 'package:flutter/material.dart';
import 'package:papua_core/papua_core.dart';

import '../state/app_state.dart';
import 'agen/agen_home.dart';
import 'kantor/kantor_home.dart';
import 'toko/toko_home.dart';
import 'umum/setup_screen.dart';
import 'umum/widgets.dart';

class PapuaApp extends StatefulWidget {
  final AppState state;
  const PapuaApp({super.key, required this.state});

  @override
  State<PapuaApp> createState() => _PapuaAppState();
}

class _PapuaAppState extends State<PapuaApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      widget.state.catatMasukLatarBelakang();
    } else if (state == AppLifecycleState.resumed) {
      widget.state.periksaAutoLock();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: widget.state,
      child: MaterialApp(
        title: 'PapuaLogistik Digital',
        debugShowCheckedModeBanner: false,
        theme: buatTema(),
        builder: (context, child) => ListenableBuilder(
          listenable: widget.state,
          builder: (context, _) {
            final lebar = MediaQuery.sizeOf(context).width;
            if ((widget.state.peran?.adalahKantor ?? false) || lebar <= 600) {
              return child!;
            }
            return ColoredBox(
              color: const Color(0xFFE6E2D8),
              child: Center(
                child: Container(
                  width: 460,
                  decoration: const BoxDecoration(boxShadow: [
                    BoxShadow(color: Color(0x22000000), blurRadius: 30),
                  ]),
                  child: MediaQuery(
                    data: MediaQuery.of(context).copyWith(
                        size: Size(460, MediaQuery.sizeOf(context).height)),
                    child: child!,
                  ),
                ),
              ),
            );
          },
        ),
        home: const _Akar(),
      ),
    );
  }
}

class _Akar extends StatelessWidget {
  const _Akar();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    if (!s.siap) return const SetupScreen(key: ValueKey('setup'));
    if (s.terkunci) return const _LayarKunciPin(key: ValueKey('kunci'));
    final id = s.pemilikId ?? '';
    return switch (s.peran!) {
      Peran.agen => AgenHome(key: ValueKey('agen-$id')),
      Peran.toko => TokoHome(key: ValueKey('toko-$id')),
      Peran.keuangan ||
      Peran.logistik ||
      Peran.mutu ||
      Peran.manajer =>
        KantorHome(key: ValueKey('kantor-${s.peran!.name}-$id')),
    };
  }
}

/// Layar kunci otomatis (Auto-Lock PIN) saat aplikasi kembali dari background > 15 menit.
/// Berjalan 100% offline menggunakan hash PBKDF2 PIN lokal.
class _LayarKunciPin extends StatefulWidget {
  const _LayarKunciPin({super.key});

  @override
  State<_LayarKunciPin> createState() => _LayarKunciPinState();
}

class _LayarKunciPinState extends State<_LayarKunciPin> {
  final _pin = TextEditingController();
  String? _galat;

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  void _buka() {
    final s = AppScope.of(context);
    final nilai = _pin.text.trim();
    if (!RegExp(r'^\d{4,8}$').hasMatch(nilai)) {
      setState(() => _galat = 'Masukkan PIN 4 sampai 8 digit angka');
      return;
    }
    if (!s.bukaKunciDenganPin(nilai)) {
      setState(() => _galat = 'PIN salah. Coba lagi.');
      _pin.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Icon(Icons.lock_clock_rounded,
                          size: 48, color: Warna.utama),
                      const SizedBox(height: 12),
                      const Text(
                        'Layar Terkunci Otomatis',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 20, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Aplikasi berada di latar belakang lebih dari 15 menit. '
                        'Masukkan PIN perangkat (${s.pemilikId ?? '-'}) untuk melanjutkan secara offline.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: 13.5, color: Warna.redup),
                      ),
                      const SizedBox(height: 20),
                      TextField(
                        controller: _pin,
                        keyboardType: TextInputType.number,
                        obscureText: true,
                        maxLength: 8,
                        autofocus: true,
                        onSubmitted: (_) => _buka(),
                        decoration: InputDecoration(
                          labelText: 'PIN Perangkat',
                          border: const OutlineInputBorder(),
                          errorText: _galat,
                          prefixIcon: const Icon(Icons.pin_rounded),
                        ),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: _buka,
                        icon: const Icon(Icons.lock_open_rounded),
                        label: const Text('Buka Kunci'),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: () => s.keluar(),
                        child: const Text('Keluar & Ganti Peran'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Layar pemulihan ramah pengguna ketika terjadi error UI tak terduga.
class LayarPemulihanGalat extends StatelessWidget {
  final String ringkasan;
  const LayarPemulihanGalat({super.key, required this.ringkasan});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFF6F4EE),
      child: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Icon(Icons.warning_amber_rounded,
                          size: 48, color: Warna.aksen),
                      const SizedBox(height: 12),
                      const Text(
                        'Terjadi Gangguan Tak Terduga',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 18, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Data transaksi Anda tetap tersimpan aman di penyimpanan lokal HP. '
                        'Ringkasan gangguan telah dicatat untuk tim teknis. '
                        'Silakan tutup lalu buka kembali aplikasi.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13.5),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.05),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          ringkasan,
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 11.5, fontFamily: 'monospace'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
