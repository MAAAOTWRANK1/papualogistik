import 'package:flutter/material.dart';
import 'package:papua_core/papua_core.dart';

import '../../state/app_state.dart';
import 'widgets.dart';

/// Menu pengaturan: identitas perangkat terverifikasi PIN, ganti peran
/// berproteksi PIN (bekerja offline), ubah PIN Kantor, dan kendali demo.
class TombolPengaturan extends StatelessWidget {
  final bool terang;
  const TombolPengaturan({super.key, this.terang = false});

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'Pengaturan',
        color: terang ? Colors.white : null,
        icon: const Icon(Icons.tune_rounded),
        onPressed: () => showModalBottomSheet<void>(
          context: context,
          showDragHandle: true,
          builder: (_) => AppScope(
            state: AppScope.of(context),
            child: const _Isi(),
          ),
        ),
      );
}

class _Isi extends StatelessWidget {
  const _Isi();

  Future<void> _gantiPeranDenganPin(BuildContext context) async {
    final s = AppScope.of(context);
    if (!s.punyaPinLokal) {
      Navigator.of(context, rootNavigator: true).popUntil((r) => r.isFirst);
      await s.keluar();
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AppScope(state: s, child: const _DialogKonfirmasiPin()),
    );
    if (ok == true && context.mounted) {
      Navigator.of(context, rootNavigator: true).popUntil((r) => r.isFirst);
      await s.keluar();
    }
  }

  Future<void> _ubahPinKantor(BuildContext context) async {
    final s = AppScope.of(context);
    await showDialog<void>(
      context: context,
      builder: (_) => AppScope(state: s, child: const _DialogUbahPinKantor()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final demo = s.mode == ModeKoneksi.demo;
    return SafeArea(
      child: ListView(shrinkWrap: true, children: [
        ListTile(
          leading: const Icon(Icons.verified_user_rounded, color: Warna.hijau),
          title: Text('Perangkat ${s.perangkatId}'),
          subtitle: Text(
              '${demo ? 'Mode demo' : 'Server ${s.url}'} · Sesi terverifikasi PIN'),
        ),
        if (s.peran == Peran.manajer)
          ListTile(
            leading: const Icon(Icons.lock_reset_rounded, color: Warna.utama),
            title: const Text('Ubah PIN Manajer Koperasi'),
            subtitle: const Text('Ganti PIN akses Manajer (MGR01) di server'),
            onTap: () => _ubahPinKantor(context),
          ),
        ListTile(
          leading: const Icon(Icons.swap_horiz_rounded),
          title: const Text('Ganti peran / perangkat'),
          subtitle: const Text(
              'Wajib konfirmasi PIN aktif · Data tiap perangkat tetap tersimpan'),
          onTap: () => _gantiPeranDenganPin(context),
        ),
        if (demo) ...[
          const Divider(),
          SwitchListTile(
            secondary: const Icon(Icons.signal_cellular_alt),
            title: const Text('Ada sinyal di kampung'),
            value: s.sinyal,
            onChanged: s.aturSinyal,
          ),
          ListTile(
            leading: const Icon(Icons.fast_forward),
            title: const Text('Majukan waktu 1 hari'),
            subtitle: Text('Jam simulasi: ${s.offsetHari} hari ke depan. '
                'Untuk mencoba peringatan offline dan batch bayar harian.'),
            onTap: () => s.majukanHari(1),
          ),
          ListTile(
            leading: const Icon(Icons.restart_alt, color: Warna.aksen),
            title: const Text('Reset data demo'),
            subtitle: const Text('Kembali ke data contoh awal'),
            onTap: () async {
              final ya = await showDialog<bool>(
                context: context,
                builder: (c) => AlertDialog(
                  title: const Text('Reset data demo?'),
                  content: const Text(
                      'Semua transaksi yang dibuat saat demo akan dihapus.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(c, false),
                        child: const Text('Batal')),
                    FilledButton(
                        onPressed: () => Navigator.pop(c, true),
                        child: const Text('Reset')),
                  ],
                ),
              );
              if (ya == true && context.mounted) {
                Navigator.pop(context);
                await s.resetDemo();
              }
            },
          ),
        ],
      ]),
    );
  }
}

class _DialogKonfirmasiPin extends StatefulWidget {
  const _DialogKonfirmasiPin();
  @override
  State<_DialogKonfirmasiPin> createState() => _DialogKonfirmasiPinState();
}

class _DialogKonfirmasiPinState extends State<_DialogKonfirmasiPin> {
  final _pin = TextEditingController();
  String? _galat;

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  void _cek() {
    final s = AppScope.of(context);
    if (s.verifikasiPinAktif(_pin.text.trim())) {
      Navigator.pop(context, true);
    } else {
      setState(() => _galat = 'PIN tidak cocok dengan sesi aktif perangkat ini');
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Konfirmasi PIN untuk keluar'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Masukkan PIN perangkat saat ini sebelum berpindah peran atau keluar.',
            style: TextStyle(fontSize: 13, color: Warna.redup),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _pin,
            autofocus: true,
            obscureText: true,
            maxLength: 8,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'PIN aktif',
              prefixIcon: Icon(Icons.lock_outline_rounded),
            ),
            onSubmitted: (_) => _cek(),
          ),
          if (_galat != null)
            Text(_galat!,
                style: const TextStyle(
                    color: Warna.aksen,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600)),
        ],
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal')),
        FilledButton(onPressed: _cek, child: const Text('Lanjut keluar')),
      ],
    );
  }
}

class _DialogUbahPinKantor extends StatefulWidget {
  const _DialogUbahPinKantor();
  @override
  State<_DialogUbahPinKantor> createState() => _DialogUbahPinKantorState();
}

class _DialogUbahPinKantorState extends State<_DialogUbahPinKantor> {
  final _lama = TextEditingController();
  final _baru = TextEditingController();
  bool _loading = false;
  String? _galat;

  @override
  void dispose() {
    _lama.dispose();
    _baru.dispose();
    super.dispose();
  }

  Future<void> _simpan() async {
    final s = AppScope.of(context);
    if (!s.verifikasiPinAktif(_lama.text.trim())) {
      setState(() => _galat = 'PIN lama tidak sesuai');
      return;
    }
    final baru = _baru.text.trim();
    if (!RegExp(r'^\d{4,8}$').hasMatch(baru)) {
      setState(() => _galat = 'PIN baru harus 4 sampai 8 digit angka');
      return;
    }
    setState(() {
      _loading = true;
      _galat = null;
    });
    try {
      await s.cloudApi.aturPinPerangkat(
        peran: Peran.manajer,
        pemilikId: idAkunManajer,
        pinBaru: baru,
        oleh: 'Manajer Koperasi',
        kecualiToken: s.tokenSesi,
      );
      await s.perbaruiPinLokalSetelahUbah(baru);
      if (mounted) {
        Navigator.pop(context);
        tampilkanPesan(context, 'PIN Admin Kantor berhasil diperbarui');
      }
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
    return AlertDialog(
      title: const Text('Ubah PIN Admin Kantor'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _lama,
            obscureText: true,
            maxLength: 8,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'PIN saat ini'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _baru,
            obscureText: true,
            maxLength: 8,
            keyboardType: TextInputType.number,
            decoration:
                const InputDecoration(labelText: 'PIN baru (4-8 digit)'),
          ),
          if (_galat != null) ...[
            const SizedBox(height: 8),
            Text(_galat!,
                style: const TextStyle(
                    color: Warna.aksen,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600)),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _loading ? null : () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _loading ? null : _simpan,
          child: const Text('Simpan PIN'),
        ),
      ],
    );
  }
}
