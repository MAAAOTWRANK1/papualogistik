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
                title: Text('${b.id} · ${rupiah(b.total)}',
                    style: const TextStyle(fontWeight: FontWeight.w800)),
                subtitle: Text('${b.transaksiIds.length} transaksi · ${b.status.name}'
                    '${b.status == StatusBatch.menunggu ? _ringkasStatusTx(b) : ''}'
                    '${b.status == StatusBatch.dibayar ? ' (${b.metodeBayar == MetodeBayar.rekening ? 'Transfer Rekening' : 'Tunai via Agen'})' : ''}'
                    '${b.referensiBayar == null ? '' : ' · Ref: ${b.referensiBayar}'}'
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
                            onPressed: () async {
                              final pilih =
                                  await _dialogPilihMetodeBayar(context, b);
                              if (pilih == null) return;
                              try {
                                final hasil = await api.bayarBatch(
                                  b.id,
                                  'Staf keuangan',
                                  metode: pilih.$1,
                                  referensi: pilih.$2,
                                );
                                ulang();
                                if (context.mounted) {
                                  tampilkanPesan(
                                    context,
                                    pilih.$1 == MetodeBayar.tunai
                                        ? 'Batch dibayar via Tunai Agen · Kode klaim warga dibuat'
                                        : 'Batch ditandai dibayar via Transfer Rekening',
                                  );
                                  if (pilih.$1 == MetodeBayar.tunai &&
                                      hasil.kodeKlaimWarga.isNotEmpty) {
                                    await _dialogKodeKlaimWarga(
                                        context, hasil);
                                  }
                                }
                              } catch (e) {
                                if (context.mounted) {
                                  tampilkanPesan(context, '$e', galat: true);
                                }
                              }
                            },
                            icon: const Icon(Icons.payments_outlined, size: 18),
                            label: const Text('Tandai dibayar'),
                          ),
                      ]),
                    ),
                  _RincianBatch(b, master, ulang),
                ],
              ),
            ),
        ]);
      },
    );
  }
}

class _RincianBatch extends StatelessWidget {
  final BatchPembayaran batch;
  final MasterData master;
  final VoidCallback onRefresh;
  const _RincianBatch(this.batch, this.master, this.onRefresh);

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final cekTunai = batch.status == StatusBatch.dibayar &&
        batch.metodeBayar == MetodeBayar.tunai;
    return FutureBuilder<
        (
          List<Transaksi>,
          List<PenerimaanWargaBatch>,
          List<PenyerahanTunai>,
        )>(
      future: () async {
        final txs = await s.cloudApi.transaksiBatch(batch.id);
        final penerima = await s.cloudApi.penerimaBatch(batch.id);
        final tunai = cekTunai
            ? await s.cloudApi.daftarSerahTunai(batchId: batch.id)
            : const <PenyerahanTunai>[];
        return (txs, penerima, tunai);
      }(),
      builder: (context, snap) {
        if (!snap.hasData) return const LinearProgressIndicator();
        final (list, penerimaList, tunaiList) = snap.data!;
        if (list.isEmpty) {
          return const Padding(
            padding: EdgeInsets.all(12),
            child: Text('Tidak ada transaksi dalam batch ini.',
                style: TextStyle(fontSize: 12, color: Warna.redup)),
          );
        }
        final namaWargaById = {
          for (final p in penerimaList) p.wargaId: p.namaWarga,
        };
        final totalNetWarga =
            penerimaList.fold<int>(0, (sum, p) => sum + p.totalDiterima);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (penerimaList.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
                child: Row(
                  children: [
                    const Icon(Icons.groups_rounded,
                        size: 18, color: Warna.utama),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Penerimaan Bersih per Warga (${penerimaList.length} warga)',
                        style: const TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 13),
                      ),
                    ),
                    Text(
                      rupiah(totalNetWarga),
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                        color: Warna.hijau,
                      ),
                    ),
                  ],
                ),
              ),
              for (final p in penerimaList)
                _KartuPenerimaanWarga(p: p, batch: batch),
              const Divider(height: 16),
            ],
            if (tunaiList.isNotEmpty) ...[
              const Padding(
                padding: EdgeInsets.fromLTRB(12, 4, 12, 4),
                child: Text(
                  'Status Penyerahan Tunai ke Warga (Anti-Fraud)',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                ),
              ),
              for (final st in tunaiList)
                _KartuStatusSerahTunai(st: st, onRefresh: onRefresh),
              const Divider(height: 16),
            ],
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
              child: Text(
                'Verifikasi Transaksi (${list.length} item)',
                style:
                    const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
              ),
            ),
            for (final t in list)
              _KartuVerifikasiTransaksi(
                batch: batch,
                t: t,
                namaWarga:
                    t.wargaId == null ? null : namaWargaById[t.wargaId!],
                master: master,
                onRefresh: onRefresh,
              ),
          ],
        );
      },
    );
  }
}

class _KartuPenerimaanWarga extends StatelessWidget {
  final PenerimaanWargaBatch p;
  final BatchPembayaran batch;
  const _KartuPenerimaanWarga({required this.p, required this.batch});

  @override
  Widget build(BuildContext context) {
    final jalur = batch.status == StatusBatch.dibayar
        ? (batch.metodeBayar == MetodeBayar.rekening
            ? 'Transfer Rekening'
            : 'Tunai via Agen')
        : 'Siap Dicairkan';
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 3, 12, 4),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Warna.hijau.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Warna.hijau.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 16,
            backgroundColor: Warna.utama.withValues(alpha: 0.12),
            child: Text(
              p.namaWarga.isEmpty ? '?' : p.namaWarga[0].toUpperCase(),
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                color: Warna.utama,
                fontSize: 13,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${p.namaWarga} (${p.wargaId})',
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 12.5),
                ),
                Text(
                  '${p.kampung} · ${p.jumlahTransaksi} setor · '
                  'Bruto ${rupiah(p.nilaiBruto)} · Ongkos -${rupiah(p.potonganTarif)}',
                  style: const TextStyle(fontSize: 11, color: Warna.redup),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                rupiah(p.totalDiterima),
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13.5,
                  color: Warna.hijau,
                ),
              ),
              Text(
                jalur,
                style: const TextStyle(fontSize: 10.5, color: Warna.redup),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _KartuStatusSerahTunai extends StatelessWidget {
  final PenyerahanTunai st;
  final VoidCallback onRefresh;
  const _KartuStatusSerahTunai({required this.st, required this.onRefresh});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final (label, warna, ikon) = switch (st.status) {
      StatusSerahTunai.menungguAgen => (
          'Menunggu Agen (${st.agenId})',
          Warna.emas,
          Icons.hourglass_top_rounded
        ),
      StatusSerahTunai.diserahkan => st.terverifikasiKode
          ? ('Diterima · Terverifikasi Kode Warga', Warna.hijau, Icons.verified_rounded)
          : ('Diterima Tanpa Kode (Perlu Audit)', Warna.emas, Icons.fact_check_outlined),
      StatusSerahTunai.sengketa => (
          'Sengketa / Dilaporkan',
          Warna.aksen,
          Icons.report_problem_rounded
        ),
    };

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: warna.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: warna.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(ikon, size: 18, color: warna),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${st.namaWarga} · ${rupiah(st.nominal)}',
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 13),
                ),
              ),
              Lencana(label, warna: warna),
            ],
          ),
          if (st.catatan != null && st.catatan!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(st.catatan!,
                style: const TextStyle(fontSize: 11.5, color: Warna.redup)),
          ],
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              if (st.gps != null)
                ActionChip(
                  visualDensity: VisualDensity.compact,
                  avatar: const Icon(Icons.location_on,
                      size: 14, color: Warna.utama),
                  label: Text(
                    'GPS Serah: ${st.gps!.lat.toStringAsFixed(4)}, ${st.gps!.lng.toStringAsFixed(4)}',
                    style: const TextStyle(fontSize: 11),
                  ),
                  onPressed: () => salinTautanGps(context, st.gps!),
                ),
              if (st.fotoId != null && st.fotoId!.isNotEmpty)
                OutlinedButton.icon(
                  onPressed: () => tampilkanDialogFotoBukti(
                    context,
                    judul: 'Foto Serah Tunai · ${st.namaWarga}',
                    fotoId: st.fotoId,
                    gps: st.gps,
                    keterangan:
                        'Nominal: ${rupiah(st.nominal)} · Agen ${st.agenId}',
                  ),
                  icon: const Icon(Icons.photo_camera_back_outlined, size: 15),
                  label: const Text('Foto Serah Terima',
                      style: TextStyle(fontSize: 11.5)),
                ),
              if (st.status != StatusSerahTunai.sengketa)
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: Warna.aksen),
                  onPressed: () async {
                    final alasan = await _dialogAlasanSengketa(context, st);
                    if (alasan == null) return;
                    try {
                      await s.cloudApi.laporSengketaTunai(
                        st.id,
                        alasan,
                        s.pemilikId ?? 'Keuangan',
                      );
                      onRefresh();
                      if (context.mounted) {
                        tampilkanPesan(context,
                            'Status sengketa dicatat ke Audit Trail');
                      }
                    } catch (e) {
                      if (context.mounted) {
                        tampilkanPesan(context, '$e', galat: true);
                      }
                    }
                  },
                  icon: const Icon(Icons.flag_outlined, size: 15),
                  label: const Text('Tandai Sengketa',
                      style: TextStyle(fontSize: 11.5)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _KartuVerifikasiTransaksi extends StatelessWidget {
  final BatchPembayaran batch;
  final Transaksi t;
  final String? namaWarga;
  final MasterData master;
  final VoidCallback onRefresh;
  const _KartuVerifikasiTransaksi({
    required this.batch,
    required this.t,
    this.namaWarga,
    required this.master,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final kampung = master.kampungById[t.kampungId]?.nama ?? t.kampungId;
    final agen = master.agenById[t.agenId]?.nama ?? t.agenId;
    final adaFoto = (t.fotoId != null && t.fotoId!.isNotEmpty) ||
        (t.fotoBase64 != null && t.fotoBase64!.isNotEmpty);
    final statusTx = batch.statusUntukTx(t.id);
    final alasanTolakTx = batch.alasanTolakTx[t.id];
    final (labelTx, warnaTx) = switch (statusTx) {
      StatusTxBatch.disetujui => ('Disetujui', Warna.hijau),
      StatusTxBatch.ditolak => ('Ditolak', Warna.aksen),
      StatusTxBatch.menunggu => ('Menunggu', Warna.emas),
    };
    final oleh = s.pemilikId ?? 'Keuangan';

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: statusTx == StatusTxBatch.ditolak
            ? Warna.aksen.withValues(alpha: 0.05)
            : Warna.latar,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: statusTx == StatusTxBatch.ditolak
              ? Warna.aksen.withValues(alpha: 0.45)
              : statusTx == StatusTxBatch.disetujui
                  ? Warna.hijau.withValues(alpha: 0.4)
                  : Colors.black12,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  namaWarga == null
                      ? (t.wargaId ?? t.id)
                      : '$namaWarga (${t.wargaId})',
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 13),
                ),
              ),
              const SizedBox(width: 6),
              Lencana(labelTx, warna: warnaTx),
              const SizedBox(width: 8),
              Text(
                rupiah(t.total),
                style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                    decoration: statusTx == StatusTxBatch.ditolak
                        ? TextDecoration.lineThrough
                        : null,
                    color: statusTx == StatusTxBatch.ditolak
                        ? Warna.aksen
                        : Warna.utama),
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
          if (statusTx == StatusTxBatch.ditolak &&
              alasanTolakTx != null &&
              alasanTolakTx.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Warna.aksen.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'Alasan ditolak: $alasanTolakTx. Gunakan "Ganti" untuk menukar dengan transaksi lain atau mengeluarkannya.',
                style: const TextStyle(
                  fontSize: 11.5,
                  color: Warna.aksen,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
          if (batch.status == StatusBatch.menunggu) ...[
            const Divider(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (statusTx != StatusTxBatch.disetujui)
                  FilledButton.tonalIcon(
                    onPressed: () async {
                      try {
                        await s.cloudApi.putuskanTransaksiBatch(
                          batch.id,
                          t.id,
                          setujui: true,
                          oleh: oleh,
                        );
                        onRefresh();
                        if (context.mounted) {
                          tampilkanPesan(
                              context, 'Transaksi ${t.id} disetujui');
                        }
                      } catch (e) {
                        if (context.mounted) {
                          tampilkanPesan(context, '$e', galat: true);
                        }
                      }
                    },
                    icon: const Icon(Icons.check_rounded, size: 16),
                    label: const Text('Setujui', style: TextStyle(fontSize: 12)),
                  ),
                if (statusTx != StatusTxBatch.ditolak)
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Warna.aksen,
                      side: const BorderSide(color: Warna.aksen),
                    ),
                    onPressed: () async {
                      final alasan =
                          await _dialogAlasanTolakTx(context, t.id);
                      if (alasan == null) return;
                      try {
                        await s.cloudApi.putuskanTransaksiBatch(
                          batch.id,
                          t.id,
                          setujui: false,
                          alasan: alasan,
                          oleh: oleh,
                        );
                        onRefresh();
                        if (context.mounted) {
                          tampilkanPesan(context, 'Transaksi ${t.id} ditolak');
                        }
                      } catch (e) {
                        if (context.mounted) {
                          tampilkanPesan(context, '$e', galat: true);
                        }
                      }
                    },
                    icon: const Icon(Icons.close_rounded, size: 16),
                    label: const Text('Tolak', style: TextStyle(fontSize: 12)),
                  ),
                OutlinedButton.icon(
                  onPressed: () async {
                    final pilihan = await _dialogGantiTransaksiBatch(
                      context,
                      batch: batch,
                      transaksiLama: t,
                      master: master,
                    );
                    if (pilihan == null) return;
                    try {
                      await s.cloudApi.gantiTransaksiBatch(
                        batch.id,
                        t.id,
                        transaksiBaruId: pilihan.isEmpty ? null : pilihan,
                        oleh: oleh,
                      );
                      onRefresh();
                      if (context.mounted) {
                        tampilkanPesan(
                          context,
                          pilihan.isEmpty
                              ? 'Transaksi ${t.id} dikeluarkan dari batch'
                              : 'Transaksi ${t.id} diganti dengan $pilihan',
                        );
                      }
                    } catch (e) {
                      if (context.mounted) {
                        tampilkanPesan(context, '$e', galat: true);
                      }
                    }
                  },
                  icon: const Icon(Icons.swap_horiz_rounded, size: 16),
                  label: const Text('Ganti / Keluarkan',
                      style: TextStyle(fontSize: 12)),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

Future<String?> _dialogAlasanTolakTx(
    BuildContext context, String txId) async {
  final ctrl = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Tolak Transaksi $txId'),
      content: TextField(
        controller: ctrl,
        maxLines: 2,
        autofocus: true,
        decoration: const InputDecoration(
          labelText: 'Alasan penolakan (min. 3 karakter)',
          hintText: 'Contoh: Foto timbangan buram atau selisih berat',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Batal'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Warna.aksen),
          onPressed: () {
            final t = ctrl.text.trim();
            if (t.length < 3) return;
            Navigator.pop(ctx, t);
          },
          child: const Text('Tolak Transaksi'),
        ),
      ],
    ),
  );
}

/// Mengembalikan `''` jika dikeluarkan dari batch, atau `txBaruId` jika ditukar, atau `null` jika batal.
Future<String?> _dialogGantiTransaksiBatch(
  BuildContext context, {
  required BatchPembayaran batch,
  required Transaksi transaksiLama,
  required MasterData master,
}) async {
  final s = AppScope.of(context);
  final kandidat = await s.cloudApi.kandidatBatch();
  if (!context.mounted) return null;
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Ganti Transaksi ${transaksiLama.id}'),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Pilih transaksi setor valid pengganti (nominal saat ini ${rupiah(transaksiLama.total)}), '
                'atau keluarkan transaksi ini dari batch.',
                style: const TextStyle(fontSize: 12.5, color: Warna.redup),
              ),
              const SizedBox(height: 12),
              if (kandidat.isEmpty)
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Warna.emas.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    'Belum ada transaksi setor lain yang menunggu batch.',
                    style: TextStyle(fontSize: 12),
                  ),
                )
              else
                for (final k in kandidat)
                  Card(
                    margin: const EdgeInsets.only(bottom: 6),
                    child: ListTile(
                      dense: true,
                      title: Text(
                        '${k.wargaId ?? k.id} · ${rupiah(k.total)}',
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 13),
                      ),
                      subtitle: Text(
                        '${k.id} · ${master.kampungById[k.kampungId]?.nama ?? k.kampungId} · '
                        '${tanggalJam(k.dibuat)}',
                        style: const TextStyle(fontSize: 11),
                      ),
                      trailing: const Icon(Icons.swap_horiz_rounded,
                          color: Warna.utama),
                      onTap: () => Navigator.pop(ctx, k.id),
                    ),
                  ),
              if (batch.transaksiIds.length > 1) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Warna.aksen,
                    side: const BorderSide(color: Warna.aksen),
                  ),
                  onPressed: () => Navigator.pop(ctx, ''),
                  icon: const Icon(Icons.remove_circle_outline, size: 18),
                  label: const Text('Keluarkan Saja dari Batch Ini'),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Batal'),
        ),
      ],
    ),
  );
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

Future<(MetodeBayar, String?)?> _dialogPilihMetodeBayar(
  BuildContext context,
  BatchPembayaran b,
) async {
  var metode = MetodeBayar.tunai;
  final refCtrl = TextEditingController();
  String? err;
  final hasil = await showDialog<(MetodeBayar, String?)>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setD) => AlertDialog(
        title: Text('Pilih Metode Pencairan · ${b.id}'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Total dibayarkan: ${rupiah(b.total)} (${b.transaksiIds.length} transaksi)',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              SegmentedButton<MetodeBayar>(
                segments: const [
                  ButtonSegment(
                    value: MetodeBayar.tunai,
                    label: Text('Tunai via Agen'),
                    icon: Icon(Icons.payments_outlined, size: 17),
                  ),
                  ButtonSegment(
                    value: MetodeBayar.rekening,
                    label: Text('Transfer Rekening'),
                    icon: Icon(Icons.account_balance_outlined, size: 17),
                  ),
                ],
                selected: {metode},
                onSelectionChanged: (sel) => setD(() {
                  metode = sel.first;
                  err = null;
                }),
              ),
              const SizedBox(height: 10),
              Text(
                metode == MetodeBayar.tunai
                    ? 'Sistem otomatis membuat tugas serah tunai di HP Agen + kode klaim 6-digit unik untuk warga (anti-agen bohong).'
                    : 'Dana ditransfer langsung ke rekening bank warga. Masukkan nomor rekening / bukti transfer.',
                style: const TextStyle(fontSize: 12, color: Warna.redup),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: refCtrl,
                decoration: InputDecoration(
                  labelText: metode == MetodeBayar.rekening
                      ? 'No. Rekening / Referensi Transfer (Wajib)'
                      : 'Catatan Kas Keluar Agen (Opsional)',
                  hintText: metode == MetodeBayar.rekening
                      ? 'Mis. BRI 0123-xx / Ref TRF-20261215'
                      : 'Mis. Diserahkan kas ke AG01',
                  errorText: err,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () {
              final r = refCtrl.text.trim();
              if (metode == MetodeBayar.rekening && r.length < 3) {
                setD(() => err = 'Referensi transfer wajib diisi');
                return;
              }
              Navigator.pop(ctx, (metode, r.isEmpty ? null : r));
            },
            child: const Text('Konfirmasi Bayar'),
          ),
        ],
      ),
    ),
  );
  refCtrl.dispose();
  return hasil;
}

Future<void> _dialogKodeKlaimWarga(
  BuildContext context,
  BatchPembayaran b,
) async {
  final daftarTeks = [
    for (final e in b.kodeKlaimWarga.entries)
      'Warga ${e.key}: Kode Klaim ${e.value}',
  ].join('\n');
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Kode Klaim Tunai Warga (Anti-Fraud)'),
      content: SizedBox(
        width: 340,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Kirimkan kode 6-digit berikut langsung ke masing-masing warga (via SMS atau voucher cetak). '
                'Agen tidak dapat melihat kode ini dan wajib memintanya dari warga saat menyerahkan uang tunai.',
                style: TextStyle(fontSize: 12.5, color: Warna.redup),
              ),
              const SizedBox(height: 12),
              for (final e in b.kodeKlaimWarga.entries)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Warna.latar,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.black12),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(e.key,
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 13)),
                      ),
                      SelectableText(
                        e.value,
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 18,
                          letterSpacing: 2,
                          color: Warna.utama,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: daftarTeks));
            if (context.mounted) {
              tampilkanPesan(context, 'Daftar kode klaim disalin');
            }
          },
          icon: const Icon(Icons.copy_rounded, size: 17),
          label: const Text('Salin Semua'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Selesai'),
        ),
      ],
    ),
  );
}

Future<String?> _dialogAlasanSengketa(
  BuildContext context,
  PenyerahanTunai st,
) async {
  final ctrl = TextEditingController();
  String? err;
  final hasil = await showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setD) => AlertDialog(
        title: Text('Tandai Sengketa · ${st.namaWarga}'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLines: 2,
          decoration: InputDecoration(
            labelText: 'Keterangan laporan warga / selisih',
            hintText: 'Mis. Warga melapor belum menerima uang Rp ${st.nominal}',
            errorText: err,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Warna.aksen),
            onPressed: () {
              final ket = ctrl.text.trim();
              if (ket.length < 3) {
                setD(() => err = 'Alasan minimal 3 karakter');
                return;
              }
              Navigator.pop(ctx, ket);
            },
            child: const Text('Catat Sengketa'),
          ),
        ],
      ),
    ),
  );
  ctrl.dispose();
  return hasil;
}

String _ringkasStatusTx(BatchPembayaran b) {
  var setuju = 0;
  var tolak = 0;
  for (final tid in b.transaksiIds) {
    final st = b.statusUntukTx(tid);
    if (st == StatusTxBatch.disetujui) setuju++;
    if (st == StatusTxBatch.ditolak) tolak++;
  }
  if (setuju == 0 && tolak == 0) return '';
  final bagian = <String>[];
  if (setuju > 0) bagian.add('$setuju disetujui');
  if (tolak > 0) bagian.add('$tolak ditolak');
  return ' (${bagian.join(', ')})';
}
