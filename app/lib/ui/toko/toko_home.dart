import 'package:flutter/material.dart';
import 'package:papua_core/papua_core.dart';

import '../umum/menu_pengaturan.dart';
import '../umum/sinkron_screen.dart';
import '../umum/widgets.dart';
import 'konfirmasi_screen.dart';
import 'pindai_screen.dart';

/// Peran toko kampung: konfirmasi penerimaan barang dengan memindai QR.
class TokoHome extends StatelessWidget {
  const TokoHome({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final m = s.master;
    final toko = m?.tokoById[s.pemilikId];
    final konf = s.konfirmasiToko;
    final kiriman =
        s.transaksi.where((t) => t.jenis == JenisTransaksi.kirim).toList();
    final belum = kiriman.where((t) => !konf.containsKey(t.id)).toList();
    final sudah = kiriman.where((t) => konf.containsKey(t.id)).toList();

    Widget kartu(Transaksi t) {
      final k = konf[t.id];
      final kg = m == null ? 0.0 : hitungTotalKg(t, m);
      final kp = m?.kampungById[t.kampungId];
      return Card(
        child: InkWell(
          onTap: k != null
              ? null
              : () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                      builder: (_) =>
                          KonfirmasiScreen(kirimanId: t.id, kiriman: t))),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  IkonBarang(t.items.first.barangId),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.id,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: Warna.tinta,
                          ),
                        ),
                        Text(
                          kp == null
                              ? t.kampungId
                              : '${kp.nama} · Distrik ${kp.distrik}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: Warna.honai,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (k == null)
                    const Lencana('Terima', warna: Warna.emas)
                  else if (k.sesuaiStandar)
                    const Lencana('Sesuai', warna: Warna.hijau)
                  else
                    const Lencana('Tidak sesuai', warna: Warna.aksen),
                ]),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(
                    child: Text(
                      t.items
                          .map((i) =>
                              '${angka(i.qty)} ${m?.barangById[i.barangId]?.nama ?? i.barangId}')
                          .join(', '),
                      style: const TextStyle(fontSize: 13.5, color: Warna.tinta),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${angka(kg, desimal: kg % 1 == 0 ? 0 : 1)} kg',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: Warna.tinta,
                    ),
                  ),
                ]),
                const SizedBox(height: 2),
                Text(
                  'Dikirim ${tanggalJam(t.dibuat)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
      );
    }

    final kpToko = m?.kampungById[toko?.kampungId];
    final lokasi = kpToko == null
        ? 'Perangkat ${s.perangkatId}'
        : 'Kampung ${kpToko.nama} · Distrik ${kpToko.distrik}';
    return Scaffold(
      body: ListView(padding: EdgeInsets.zero, children: [
        KepalaBeranda(
          sapaan: 'Toko Kampung · ${s.pemilikId}',
          nama: toko?.nama ?? 'Toko ${s.pemilikId}',
          keterangan: lokasi,
          aksi: const TombolPengaturan(terang: true),
          angka: [
            ('${belum.length}', 'dalam\nperjalanan'),
            ('${sudah.length}', 'sudah\nditerima'),
            ('${s.outbox.length}', 'antre\ndi HP'),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const PeringatanOffline(),
            TombolBesar(
              utama: true,
              ikon: Icons.qr_code_scanner_rounded,
              label: 'Barang Datang (Pindai QR)',
              keterangan: 'Pindai QR pada label kiriman, bisa tanpa sinyal',
              onTap: () => Navigator.push(context,
                  MaterialPageRoute<void>(builder: (_) => const PindaiScreen())),
            ),
            const SizedBox(height: 12),
            TombolBesar(
              ikon: Icons.sync_rounded,
              label: 'Sinkron ke Server Laptop',
              keterangan: s.outbox.isEmpty
                  ? 'Ambil daftar kiriman terbaru'
                  : 'Kirim ${s.outbox.length} konfirmasi ke server',
              warna: s.outbox.isEmpty ? Warna.hijau : Warna.emas,
              lencana: s.outbox.isEmpty ? null : '${s.outbox.length}',
              onTap: () => Navigator.push(context,
                  MaterialPageRoute<void>(builder: (_) => const SinkronScreen())),
            ),
            Seksi('Dalam Perjalanan',
                kanan: Lencana('${belum.length}', warna: Warna.honai)),
            if (belum.isEmpty)
              Kotak(
                child: Text(
                    'Tidak ada kiriman. Tekan Sinkron untuk melihat kiriman terbaru.',
                    style: Theme.of(context).textTheme.bodySmall),
              ),
            ...belum.map(kartu),
            Seksi('Sudah Diterima',
                kanan: Lencana('${sudah.length}', warna: Warna.hijau)),
            ...sudah.take(20).map(kartu),
          ]),
        ),
      ]),
    );
  }
}
