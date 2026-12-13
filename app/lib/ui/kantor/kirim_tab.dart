import 'package:flutter/material.dart';
import 'package:papua_core/papua_core.dart';

import '../umum/widgets.dart';
import 'kantor_home.dart';

/// Logistik: ketepatan kirim dari konfirmasi QR toko kampung.
class KirimTab extends StatelessWidget {
  const KirimTab({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Pemuat<(List<StatusKiriman>, MasterData)>(
      muat: () async =>
          (await s.cloudApi.daftarKiriman(), await s.cloudApi.master()),
      builder: (context, data, _) {
        final (list, m) = data;
        final dikonfirmasi = list.where((k) => k.konfirmasi != null).toList();
        final gagal = dikonfirmasi.where((k) => !k.memenuhiStandar).length;
        return ListView(padding: const EdgeInsets.all(16), children: [
          Text(
              dikonfirmasi.isEmpty
                  ? 'Belum ada konfirmasi toko'
                  : '${angka(100 * gagal / dikonfirmasi.length, desimal: 1)}% kiriman tidak memenuhi standar',
              style:
                  const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          Text(
              '${list.length} kiriman, ${dikonfirmasi.length} sudah dipindai toko, '
              '${list.length - dikonfirmasi.length} belum. Terlambat bila diterima lebih dari $batasHariKirim hari.'),
          const Judul('Kiriman terbaru'),
          for (final k in list.take(80))
            Card(
              child: ListTile(
                leading: IkonBarang(k.kiriman.items.first.barangId),
                title: Text(m.tokoById[k.kiriman.tokoId]?.nama ??
                    k.kiriman.tokoId ??
                    ''),
                subtitle: Text('${tanggalJam(k.kiriman.dibuat)} · ${k.kiriman.id}\n'
                    '${k.konfirmasi == null ? 'Belum dipindai toko' : 'Diterima setelah ${angka(k.lamaHari!, desimal: 1)} hari'
                        '${k.konfirmasi!.alasan.isEmpty ? '' : ' · ${k.konfirmasi!.alasan.join(', ')}'}'}'),
                isThreeLine: true,
                trailing: k.konfirmasi == null
                    ? const Icon(Icons.schedule, color: Warna.redup)
                    : Icon(k.memenuhiStandar ? Icons.check_circle : Icons.report,
                        color:
                            k.memenuhiStandar ? Warna.hijau : Warna.aksen),
              ),
            ),
        ]);
      },
    );
  }
}
