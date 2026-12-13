import 'package:flutter/material.dart';
import 'package:papua_core/papua_core.dart';

import '../umum/widgets.dart';
import 'kantor_home.dart';

/// Keuangan: batch pembayaran harian ke warga.
class BayarTab extends StatelessWidget {
  const BayarTab({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final api = s.cloudApi;
    Future<void> aksi(
        Future<Object?> Function() f, String ok, VoidCallback ulang) async {
      try {
        await f();
        if (context.mounted) tampilkanPesan(context, ok);
        ulang();
      } catch (e) {
        if (context.mounted) tampilkanPesan(context, '$e', galat: true);
      }
    }

    return Pemuat<(List<BatchPembayaran>, Dashboard)>(
      muat: () async => (await api.daftarBatch(), await api.dashboard()),
      builder: (context, data, ulang) {
        final (batch, d) = data;
        return ListView(padding: const EdgeInsets.all(16), children: [
          NokenPatternHeader(
            borderRadius: BorderRadius.circular(radiusKartu),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${d.menungguBayar} transaksi menunggu bayar',
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w800)),
                    Text('Total ${rupiah(d.nilaiMenungguBayar)}',
                        style: const TextStyle(color: Colors.white70)),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: () => aksi(
                          () => api.buatBatch('Staf keuangan'),
                          'Batch hari ini dibuat',
                          ulang),
                      icon: const Icon(Icons.playlist_add),
                      label: const Text('Buat batch hari ini'),
                    ),
                  ]),
            ),
          ),
          const SizedBox(height: 10),
          const Text(
              'Alur: staf keuangan membuat batch, kepala keuangan menyetujui, lalu ditandai dibayar. '
              'Satu batch per hari, hanya transaksi yang sudah tervalidasi server.',
              style: TextStyle(fontSize: 12, color: Warna.redup)),
          const Judul('Batch'),
          if (batch.isEmpty) const Text('Belum ada batch.'),
          for (final b in batch)
            Card(
              clipBehavior: Clip.antiAlias,
              child: ExpansionTile(
                shape: const Border(),
                leading: Icon(
                  switch (b.status) {
                    StatusBatch.menunggu => Icons.hourglass_top,
                    StatusBatch.disetujui => Icons.verified,
                    StatusBatch.dibayar => Icons.check_circle,
                  },
                  color: b.status == StatusBatch.dibayar
                      ? Warna.hijau
                      : Warna.utama,
                ),
                title: Text('${b.id} · ${rupiah(b.total)}'),
                subtitle: Text('${b.transaksiIds.length} transaksi · ${b.status.name}'
                    '${b.penyetuju == null ? '' : ' oleh ${b.penyetuju}'}'
                    '${b.dibayar == null ? '' : ' · ${tanggal(b.dibayar!)}'}'),
                children: [
                  if (b.status != StatusBatch.dibayar)
                    Padding(
                      padding: const EdgeInsets.all(10),
                      child: Row(children: [
                        if (b.status == StatusBatch.menunggu)
                          FilledButton(
                            onPressed: () => aksi(
                                () => api.setujuiBatch(b.id, 'Kepala keuangan'),
                                'Batch disetujui',
                                ulang),
                            child: const Text('Setujui'),
                          ),
                        if (b.status == StatusBatch.disetujui)
                          FilledButton(
                            onPressed: () => aksi(
                                () => api.bayarBatch(b.id, 'Staf keuangan'),
                                'Batch ditandai dibayar',
                                ulang),
                            child: const Text('Tandai dibayar'),
                          ),
                      ]),
                    ),
                  _RincianBatch(b.id),
                ],
              ),
            ),
        ]);
      },
    );
  }
}

class _RincianBatch extends StatelessWidget {
  final String id;
  const _RincianBatch(this.id);
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return FutureBuilder<List<Transaksi>>(
      future: s.cloudApi.transaksiBatch(id),
      builder: (context, snap) {
        if (!snap.hasData) return const LinearProgressIndicator();
        final perWarga = <String, (int, int)>{};
        for (final t in snap.data!) {
          final w = t.wargaId ?? '-';
          final (n, total) = perWarga[w] ?? (0, 0);
          perWarga[w] = (n + 1, total + t.total);
        }
        return Column(children: [
          for (final e in perWarga.entries)
            ListTile(
              dense: true,
              title: Text(e.key),
              subtitle: Text('${e.value.$1} transaksi'),
              trailing: Text(rupiah(e.value.$2),
                  style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
        ]);
      },
    );
  }
}
