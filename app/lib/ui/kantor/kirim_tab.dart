import 'package:flutter/material.dart';
import 'package:papua_core/papua_core.dart';

import '../umum/widgets.dart';
import 'bayar_tab.dart';
import 'kantor_home.dart';

enum _FilterKiriman { semua, belumDipindai, bermasalah }

/// Logistik: ketepatan kirim dari konfirmasi QR toko kampung, lengkap dengan
/// filter status, inspeksi rincian barang, koordinat GPS, & foto bukti kirim/terima.
class KirimTab extends StatefulWidget {
  const KirimTab({super.key});

  @override
  State<KirimTab> createState() => _KirimTabState();
}

class _KirimTabState extends State<KirimTab> {
  _FilterKiriman _filter = _FilterKiriman.semua;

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
        final tampil = list.where((k) => switch (_filter) {
              _FilterKiriman.semua => true,
              _FilterKiriman.belumDipindai => k.konfirmasi == null,
              _FilterKiriman.bermasalah =>
                k.konfirmasi != null && !k.memenuhiStandar,
            }).toList();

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
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              ChoiceChip(
                label: Text('Semua (${list.length})'),
                selected: _filter == _FilterKiriman.semua,
                onSelected: (_) =>
                    setState(() => _filter = _FilterKiriman.semua),
              ),
              ChoiceChip(
                label: Text(
                    'Belum Dipindai (${list.length - dikonfirmasi.length})'),
                selected: _filter == _FilterKiriman.belumDipindai,
                onSelected: (_) =>
                    setState(() => _filter = _FilterKiriman.belumDipindai),
              ),
              ChoiceChip(
                label: Text('Bermasalah ($gagal)'),
                selected: _filter == _FilterKiriman.bermasalah,
                onSelected: (_) =>
                    setState(() => _filter = _FilterKiriman.bermasalah),
              ),
            ],
          ),
          const Judul('Daftar kiriman'),
          if (tampil.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Text('Tidak ada kiriman pada filter ini.',
                  style: TextStyle(color: Warna.redup)),
            ),
          for (final k in tampil.take(80))
            Card(
              clipBehavior: Clip.antiAlias,
              child: ExpansionTile(
                shape: const Border(),
                leading: IkonBarang(k.kiriman.items.first.barangId),
                title: Text(m.tokoById[k.kiriman.tokoId]?.nama ??
                    k.kiriman.tokoId ??
                    ''),
                subtitle: Text('${tanggalJam(k.kiriman.dibuat)} · ${k.kiriman.id}\n'
                    '${k.konfirmasi == null ? 'Belum dipindai toko' : 'Diterima setelah ${angka(k.lamaHari!, desimal: 1)} hari'
                        '${k.konfirmasi!.alasan.isEmpty ? '' : ' · ${k.konfirmasi!.alasan.join(', ')}'}'}'),
                trailing: k.konfirmasi == null
                    ? const Icon(Icons.schedule, color: Warna.redup)
                    : Icon(k.memenuhiStandar ? Icons.check_circle : Icons.report,
                        color:
                            k.memenuhiStandar ? Warna.hijau : Warna.aksen),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final item in k.kiriman.items)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 3),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${m.barangById[item.barangId]?.nama ?? item.barangId} '
                                    '(${angka(item.qty)} ${m.barangById[item.barangId]?.satuan ?? ''})',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                                Text(rupiah(item.nilai),
                                    style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600)),
                              ],
                            ),
                          ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            if (k.kiriman.gps != null)
                              ActionChip(
                                visualDensity: VisualDensity.compact,
                                avatar: const Icon(Icons.location_on,
                                    size: 15, color: Warna.utama),
                                label: Text(
                                  'GPS Kirim: ${k.kiriman.gps!.lat.toStringAsFixed(5)}, ${k.kiriman.gps!.lng.toStringAsFixed(5)}',
                                  style: const TextStyle(fontSize: 11),
                                ),
                                tooltip: 'Salin tautan Google Maps',
                                onPressed: () =>
                                    salinTautanGps(context, k.kiriman.gps!),
                              ),
                            if (k.konfirmasi?.gps != null)
                              ActionChip(
                                visualDensity: VisualDensity.compact,
                                avatar: const Icon(Icons.pin_drop,
                                    size: 15, color: Warna.hijau),
                                label: Text(
                                  'GPS Terima: ${k.konfirmasi!.gps!.lat.toStringAsFixed(5)}, ${k.konfirmasi!.gps!.lng.toStringAsFixed(5)}',
                                  style: const TextStyle(fontSize: 11),
                                ),
                                tooltip: 'Salin tautan Google Maps',
                                onPressed: () => salinTautanGps(
                                    context, k.konfirmasi!.gps!),
                              ),
                            if ((k.kiriman.fotoId?.isNotEmpty ?? false) ||
                                (k.kiriman.fotoBase64?.isNotEmpty ?? false))
                              OutlinedButton.icon(
                                onPressed: () => tampilkanDialogFotoBukti(
                                  context,
                                  judul: 'Foto Kirim · ${k.kiriman.id}',
                                  fotoId: k.kiriman.fotoId,
                                  fotoBase64: k.kiriman.fotoBase64,
                                  gps: k.kiriman.gps,
                                ),
                                icon: const Icon(
                                    Icons.photo_camera_back_outlined,
                                    size: 16),
                                label: const Text('Foto Kirim',
                                    style: TextStyle(fontSize: 12)),
                              ),
                            if ((k.konfirmasi?.fotoId?.isNotEmpty ?? false) ||
                                (k.konfirmasi?.fotoBase64?.isNotEmpty ?? false))
                              OutlinedButton.icon(
                                onPressed: () => tampilkanDialogFotoBukti(
                                  context,
                                  judul: 'Foto Terima · ${k.kiriman.id}',
                                  fotoId: k.konfirmasi!.fotoId,
                                  fotoBase64: k.konfirmasi!.fotoBase64,
                                  gps: k.konfirmasi!.gps,
                                ),
                                icon: const Icon(Icons.fact_check_outlined,
                                    size: 16),
                                label: const Text('Foto Terima Toko',
                                    style: TextStyle(fontSize: 12)),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ]);
      },
    );
  }
}
