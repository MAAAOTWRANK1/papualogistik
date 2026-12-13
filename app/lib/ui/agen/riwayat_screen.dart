import 'package:flutter/material.dart';
import 'package:papua_core/papua_core.dart';

import '../umum/widgets.dart';
import 'struk_screen.dart';

class RiwayatScreen extends StatelessWidget {
  const RiwayatScreen({super.key});

  Future<void> _batal(BuildContext context, Transaksi t) async {
    final s = AppScope.of(context);
    final c = TextEditingController();
    try {
      final alasan = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Batalkan transaksi?'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(s.belumTerkirim(t.id)
                ? 'Transaksi belum terkirim, jadi akan dihapus dari HP.'
                : 'Transaksi sudah tersinkron. Data lama tidak dihapus; pembatalan dicatat sebagai catatan baru di audit trail.'),
            const SizedBox(height: 8),
            TextField(
                controller: c,
                decoration: const InputDecoration(labelText: 'Alasan')),
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Tidak')),
            FilledButton(
                onPressed: () => Navigator.pop(
                    ctx, c.text.trim().isEmpty ? 'Salah catat' : c.text.trim()),
                child: const Text('Batalkan')),
          ],
        ),
      );
      if (alasan != null) await s.batalkan(t, alasan);
    } finally {
      c.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final m = s.master!;
    final list = s.transaksi;
    final nama = {for (final w in s.warga) w.id: w.nama};
    return Scaffold(
      appBar: AppBar(title: const Text('Riwayat 30 Hari')),
      body: list.isEmpty
          ? const Center(child: Text('Belum ada transaksi'))
          : ListView.separated(
              itemCount: list.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (_, i) {
                final t = list[i];
                final setor = t.jenis == JenisTransaksi.setor;
                final kg = hitungTotalKg(t, m);
                final status = s.belumTerkirim(t.id)
                    ? const LencanaAntre()
                    : t.status == StatusTransaksi.dibatalkan
                        ? const Lencana('Batal', warna: Warna.aksen)
                        : setor
                            ? Lencana(
                                t.dibayar != null ? 'Dibayar' : 'Menunggu bayar',
                                warna: t.dibayar != null
                                    ? Warna.hijau
                                    : Warna.redup)
                            : const Lencana('Terkirim', warna: Warna.hijau);
                return ListTile(
                  leading: IkonBarang(t.items.first.barangId),
                  title: Text(setor
                      ? (nama[t.wargaId] ?? t.wargaId ?? '')
                      : (m.tokoById[t.tokoId]?.nama ?? t.tokoId ?? '')),
                  subtitle: Text(
                      '${t.id}\n${tanggalJam(t.dibuat)} · ${angka(kg, desimal: kg % 1 == 0 ? 0 : 1)} kg · ${rupiah(t.total)}'),
                  isThreeLine: true,
                  trailing: status,
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                          builder: (_) => StrukScreen(transaksi: t))),
                  onLongPress:
                      t.status == StatusTransaksi.dibatalkan || t.batchId != null
                          ? null
                          : () => _batal(context, t),
                );
              },
            ),
    );
  }
}
