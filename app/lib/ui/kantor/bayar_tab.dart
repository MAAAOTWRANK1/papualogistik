import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:papua_core/papua_core.dart';

import '../umum/widgets.dart';
import 'kantor_home.dart';

/// Keuangan: batch pembayaran harian ke warga dengan rincian barang, GPS, & foto bukti.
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

    return Pemuat<(List<BatchPembayaran>, Dashboard, MasterData)>(
      muat: () async => (
        await api.daftarBatch(),
        await api.dashboard(),
        await api.master(),
      ),
      builder: (context, data, ulang) {
        final (batch, d, master) = data;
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
                    Text(
                      'Menunggu: ${rupiah(d.nilaiMenungguBayar)} · Sudah dibayar (30 hr): ${rupiah(d.totalSudahDibayar)}',
                      style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
                          onPressed: () => aksi(
                              () => api.buatBatch('Staf keuangan'),
                              'Batch hari ini dibuat',
                              ulang),
                          icon: const Icon(Icons.playlist_add),
                          label: const Text('Buat batch hari ini'),
                        ),
                        FilledButton.tonalIcon(
                          onPressed: () async {
                            try {
                              final csv =
                                  await api.eksporCsv(JenisLaporan.pembayaran);
                              await Clipboard.setData(ClipboardData(text: csv));
                              if (context.mounted) {
                                tampilkanPesan(context,
                                    'CSV Pembayaran disalin ke papan klip');
                              }
                            } catch (e) {
                              if (context.mounted) {
                                tampilkanPesan(context, '$e', galat: true);
                              }
                            }
                          },
                          icon: const Icon(Icons.download_rounded, size: 18),
                          label: const Text('Salin CSV'),
                        ),
                      ],
                    ),
                  ]),
            ),
          ),
          const SizedBox(height: 10),
          const Text(
              'Alur: staf keuangan membuat batch, kepala keuangan memeriksa rincian barang/GPS/foto lalu menyetujui, kemudian ditandai dibayar.',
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
                    StatusBatch.ditolak => Icons.cancel_rounded,
                  },
                  color: switch (b.status) {
                    StatusBatch.dibayar => Warna.hijau,
                    StatusBatch.ditolak => Warna.aksen,
                    _ => Warna.utama,
                  },
                ),
                title: Text('${b.id} · ${rupiah(b.total)}'),
                subtitle: Text('${b.transaksiIds.length} transaksi · ${b.status.name}'
                    '${b.penyetuju == null ? '' : ' oleh ${b.penyetuju}'}'
                    '${b.dibayar == null ? '' : ' · ${tanggal(b.dibayar!)}'}'
                    '${b.alasanTolak == null ? '' : '\nAlasan ditolak: ${b.alasanTolak}'}'),
                children: [
                  if (b.status == StatusBatch.ditolak && b.alasanTolak != null)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.fromLTRB(12, 6, 12, 4),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Warna.aksen.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'Batch ditolak: ${b.alasanTolak}. Transaksi telah dilepas dan dapat masuk batch pengganti.',
                        style: const TextStyle(
                            fontSize: 12,
                            color: Warna.aksen,
                            fontWeight: FontWeight.w600),
                      ),
                    ),
                  if (b.status != StatusBatch.dibayar &&
                      b.status != StatusBatch.ditolak)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                      child: Wrap(spacing: 10, runSpacing: 8, children: [
                        if (b.status == StatusBatch.menunggu)
                          FilledButton.icon(
                            onPressed: () => aksi(
                                () => api.setujuiBatch(b.id, 'Kepala keuangan'),
                                'Batch disetujui',
                                ulang),
                            icon: const Icon(Icons.verified_outlined, size: 18),
                            label: const Text('Setujui'),
                          ),
                        if (b.status == StatusBatch.menunggu)
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Warna.aksen,
                              side: const BorderSide(color: Warna.aksen),
                            ),
                            onPressed: () async {
                              final alasan = await _dialogAlasanTolak(
                                  context, b.id);
                              if (alasan == null) return;
                              await aksi(
                                () => api.tolakBatch(
                                    b.id, alasan, 'Kepala keuangan'),
                                'Batch ditolak & transaksi dilepas',
                                ulang,
                              );
                            },
                            icon: const Icon(Icons.cancel_outlined, size: 18),
                            label: const Text('Tolak'),
                          ),
                        if (b.status == StatusBatch.disetujui)
                          FilledButton.icon(
                            onPressed: () => aksi(
                                () => api.bayarBatch(b.id, 'Staf keuangan'),
                                'Batch ditandai dibayar',
                                ulang),
                            icon: const Icon(Icons.payments_outlined, size: 18),
                            label: const Text('Tandai dibayar'),
                          ),
                      ]),
                    ),
                  _RincianBatch(b.id, master),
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
  final MasterData master;
  const _RincianBatch(this.id, this.master);

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return FutureBuilder<List<Transaksi>>(
      future: s.cloudApi.transaksiBatch(id),
      builder: (context, snap) {
        if (!snap.hasData) return const LinearProgressIndicator();
        final list = snap.data!;
        if (list.isEmpty) {
          return const Padding(
            padding: EdgeInsets.all(12),
            child: Text('Tidak ada transaksi dalam batch ini.',
                style: TextStyle(fontSize: 12, color: Warna.redup)),
          );
        }
        return Column(
          children: [
            for (final t in list) _KartuVerifikasiTransaksi(t: t, master: master),
          ],
        );
      },
    );
  }
}

class _KartuVerifikasiTransaksi extends StatelessWidget {
  final Transaksi t;
  final MasterData master;
  const _KartuVerifikasiTransaksi({required this.t, required this.master});

  @override
  Widget build(BuildContext context) {
    final kampung = master.kampungById[t.kampungId]?.nama ?? t.kampungId;
    final agen = master.agenById[t.agenId]?.nama ?? t.agenId;
    final adaFoto = (t.fotoId != null && t.fotoId!.isNotEmpty) ||
        (t.fotoBase64 != null && t.fotoBase64!.isNotEmpty);

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Warna.latar,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.black12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  t.wargaId ?? t.id,
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 13),
                ),
              ),
              Text(
                rupiah(t.total),
                style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                    color: Warna.utama),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            '${tanggalJam(t.dibuat)} · $kampung · Agen: $agen',
            style: const TextStyle(fontSize: 11, color: Warna.redup),
          ),
          Text(
            'ID: ${t.id}',
            style: const TextStyle(fontSize: 11, color: Warna.redup),
          ),
          const Divider(height: 14),
          // Rincian barang
          for (final item in t.items)
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${master.barangById[item.barangId]?.nama ?? item.barangId} '
                      '(${angka(item.qty)} ${master.barangById[item.barangId]?.satuan ?? ''})',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  Text(
                    rupiah(item.nilai),
                    style: const TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Row(
              children: [
                Text(
                  'Potongan ongkos angkut (Tarif v${t.tarifVersi})',
                  style: const TextStyle(fontSize: 11, color: Warna.redup),
                ),
                const Spacer(),
                Text(
                  '-${rupiah(t.tarif)}',
                  style: const TextStyle(fontSize: 11, color: Warna.redup),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          // Status GPS & Foto Bukti
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (t.gps != null)
                ActionChip(
                  visualDensity: VisualDensity.compact,
                  avatar: const Icon(Icons.location_on,
                      size: 15, color: Warna.utama),
                  label: Text(
                    'GPS: ${t.gps!.lat.toStringAsFixed(5)}, ${t.gps!.lng.toStringAsFixed(5)}'
                    '${t.gps!.akurasi == null ? '' : ' (±${t.gps!.akurasi!.round()}m)'}',
                    style: const TextStyle(fontSize: 11),
                  ),
                  tooltip: 'Ketuk untuk salin tautan Google Maps',
                  onPressed: () => salinTautanGps(context, t.gps!),
                )
              else
                const Chip(
                  visualDensity: VisualDensity.compact,
                  avatar: Icon(Icons.location_off,
                      size: 15, color: Warna.redup),
                  label: Text('Tanpa GPS', style: TextStyle(fontSize: 11)),
                ),
              if (adaFoto)
                OutlinedButton.icon(
                  onPressed: () => tampilkanDialogFotoBukti(
                    context,
                    judul: 'Foto Bukti · ${t.id}',
                    fotoId: t.fotoId,
                    fotoBase64: t.fotoBase64,
                    gps: t.gps,
                    keterangan: '$kampung · Agen: $agen · ${tanggalJam(t.dibuat)}',
                  ),
                  icon: const Icon(Icons.photo_camera_back_outlined, size: 16),
                  label: const Text('Lihat Foto Bukti',
                      style: TextStyle(fontSize: 12)),
                )
              else
                const Chip(
                  visualDensity: VisualDensity.compact,
                  avatar: Icon(Icons.no_photography_outlined,
                      size: 15, color: Warna.redup),
                  label: Text('Tanpa Foto', style: TextStyle(fontSize: 11)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Dialog reusable untuk melihat foto bukti lapangan & koordinat GPS dari server/lokal.
Future<void> tampilkanDialogFotoBukti(
  BuildContext context, {
  required String judul,
  String? fotoId,
  String? fotoBase64,
  KoordinatGps? gps,
  String? keterangan,
}) async {
  final s = AppScope.of(context);
  Future<Uint8List?> muatBytes() async {
    if (fotoBase64 != null && fotoBase64.isNotEmpty) {
      return Uint8List.fromList(base64Decode(fotoBase64));
    }
    if (fotoId != null && fotoId.isNotEmpty) {
      final bytes = await s.cloudApi.ambilMedia(fotoId);
      return bytes == null ? null : Uint8List.fromList(bytes);
    }
    return null;
  }

  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(judul, style: const TextStyle(fontSize: 15)),
      content: SizedBox(
        width: 340,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (keterangan != null) ...[
                Text(keterangan,
                    style: const TextStyle(fontSize: 12, color: Warna.redup)),
                const SizedBox(height: 8),
              ],
              FutureBuilder<Uint8List?>(
                future: muatBytes(),
                builder: (context, snap) {
                  if (snap.connectionState != ConnectionState.done) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: 32),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  if (snap.hasError) {
                    return Text('Gagal memuat foto: ${snap.error}',
                        style: const TextStyle(color: Warna.aksen));
                  }
                  final bytes = snap.data;
                  if (bytes == null || bytes.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Text(
                        'Berkas foto bukti tidak ditemukan di server.',
                        style: TextStyle(color: Warna.redup),
                      ),
                    );
                  }
                  return ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.memory(bytes, fit: BoxFit.contain),
                  );
                },
              ),
              if (gps != null) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Icon(Icons.location_on,
                        size: 16, color: Warna.utama),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'GPS: ${gps.lat.toStringAsFixed(6)}, ${gps.lng.toStringAsFixed(6)}'
                        '${gps.akurasi == null ? '' : ' (akurasi ±${gps.akurasi!.round()} m)'}',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        if (gps != null)
          TextButton.icon(
            onPressed: () => salinTautanGps(context, gps),
            icon: const Icon(Icons.map_outlined, size: 17),
            label: const Text('Salin Maps'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Tutup'),
        ),
      ],
    ),
  );
}

/// Menyalin tautan Google Maps dari koordinat GPS ke papan klip.
Future<void> salinTautanGps(BuildContext context, KoordinatGps gps) async {
  final url =
      'https://maps.google.com/?q=${gps.lat.toStringAsFixed(6)},${gps.lng.toStringAsFixed(6)}';
  await Clipboard.setData(ClipboardData(text: url));
  if (context.mounted) {
    tampilkanPesan(context, 'Tautan Google Maps disalin: $url');
  }
}

Future<String?> _dialogAlasanTolak(BuildContext context, String batchId) async {
  final ctrl = TextEditingController();
  String? err;
  final hasil = await showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setD) => AlertDialog(
        title: Text('Tolak Batch $batchId'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Transaksi di dalam batch akan dilepas kembali agar dapat diperiksa atau masuk batch pengganti.',
              style: TextStyle(fontSize: 12.5, color: Warna.redup),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              autofocus: true,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: 'Alasan penolakan',
                hintText: 'Mis. Foto bukti buram atau berat tidak cocok',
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
            style: FilledButton.styleFrom(backgroundColor: Warna.aksen),
            onPressed: () {
              final alasan = ctrl.text.trim();
              if (alasan.length < 3) {
                setD(() => err = 'Alasan penolakan minimal 3 karakter');
                return;
              }
              Navigator.pop(ctx, alasan);
            },
            child: const Text('Tolak Batch'),
          ),
        ],
      ),
    ),
  );
  ctrl.dispose();
  return hasil;
}
