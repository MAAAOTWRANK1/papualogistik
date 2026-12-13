import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:papua_core/papua_core.dart';

import '../umum/widgets.dart';
import 'konfirmasi_screen.dart';

/// Memindai QR pada label kiriman. Bila kamera tidak tersedia (mis. di
/// peramban/emulator), kode bisa diketik atau dipilih dari daftar.
class PindaiScreen extends StatefulWidget {
  const PindaiScreen({super.key});
  @override
  State<PindaiScreen> createState() => _PindaiScreenState();
}

class _PindaiScreenState extends State<PindaiScreen> {
  final _kode = TextEditingController();
  bool _selesai = false;
  bool _kamera = true;

  @override
  void dispose() {
    _kode.dispose();
    super.dispose();
  }

  /// Format QR: `PLG|kirim|ID-KIRIMAN|ID-TOKO`.
  void _proses(String raw) {
    if (_selesai) return;
    final s = AppScope.of(context);
    final teks = raw.trim();
    String id;
    String? toko;
    if (teks.startsWith('PLG|')) {
      final p = teks.split('|');
      if (p.length < 4 || p[1] != 'kirim') {
        tampilkanPesan(context, 'QR ini bukan label kiriman ke toko',
            galat: true);
        return;
      }
      id = p[2];
      toko = p[3];
    } else {
      id = teks;
    }
    if (toko != null && toko != s.pemilikId) {
      tampilkanPesan(
          context, 'Kiriman ini untuk toko $toko, bukan toko ini',
          galat: true);
      return;
    }
    if (s.konfirmasiToko.containsKey(id)) {
      tampilkanPesan(context, 'Kiriman ini sudah dikonfirmasi', galat: true);
      return;
    }
    final kiriman = s.transaksi.where((t) => t.id == id).firstOrNull;
    if (kiriman == null && toko == null) {
      tampilkanPesan(
          context, 'Kode tidak dikenal. Pindai QR atau sinkron dulu.',
          galat: true);
      return;
    }
    _selesai = true;
    Navigator.pushReplacement(
        context,
        MaterialPageRoute<void>(
            builder: (_) =>
                KonfirmasiScreen(kirimanId: id, kiriman: kiriman)));
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final konf = s.konfirmasiToko;
    final menunggu = s.transaksi
        .where(
            (t) => t.jenis == JenisTransaksi.kirim && !konf.containsKey(t.id))
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Pindai QR kiriman')),
      body: ListView(children: [
        if (_kamera)
          SizedBox(
            height: 300,
            child: MobileScanner(
              onDetect: (c) {
                final v = c.barcodes.firstOrNull?.rawValue;
                if (v != null) _proses(v);
              },
              errorBuilder: (context, e) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) setState(() => _kamera = false);
                });
                return const SizedBox.shrink();
              },
            ),
          )
        else
          const Card(
            margin: EdgeInsets.all(16),
            child: ListTile(
              leading: Icon(Icons.no_photography),
              title: Text('Kamera tidak tersedia'),
              subtitle:
                  Text('Ketik kode di bawah atau pilih dari daftar kiriman.'),
            ),
          ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: _kode,
                decoration:
                    const InputDecoration(labelText: 'Kode di bawah QR'),
                onSubmitted: _proses,
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
                onPressed: () => _proses(_kode.text), child: const Text('Cek')),
          ]),
        ),
        if (menunggu.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Text('Kiriman yang diketahui HP ini',
                style: TextStyle(fontWeight: FontWeight.w800)),
          ),
          for (final t in menunggu)
            ListTile(
              leading: const Icon(Icons.qr_code_2),
              title: Text(t.id),
              subtitle: Text(tanggalJam(t.dibuat)),
              onTap: () => _proses(t.kodeQr),
            ),
        ],
      ]),
    );
  }
}
