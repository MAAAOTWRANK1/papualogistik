import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:papua_core/papua_core.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../umum/widgets.dart';

/// Menghasilkan dokumen PDF Laporan Rekap Pengurus Koperasi PapuaLogistik Digital
/// (Kop Koperasi Pegunungan Tengah, periode laporan, ringkasan berat kg per
/// distrik/kampung, total nilai setor warga, status batch pembayaran, & tanda tangan).
Future<Uint8List> buatLaporanRekapPdf({
  required Dashboard dashboard,
  required MasterData master,
  required List<BatchPembayaran> batch,
  required List<HargaAgregat> harga,
  required DateTime dicetakPada,
}) async {
  final doc = pw.Document(
    title: 'Laporan Rekap Koperasi PapuaLogistik Digital',
    author: 'Koperasi PapuaLogistik Digital',
  );

  // Agregasi berat (kg) & nilai setor per distrik/kampung
  final rekapKampung = <String, ({String distrik, String nama, double kg, int nilai})>{};
  for (final h in harga) {
    final k = master.kampungById[h.kampungId];
    final b = master.barangById[h.barangId];
    final beratKg = h.volume * (b?.kgPerSatuan ?? 1.0);
    final lama = rekapKampung[h.kampungId];
    rekapKampung[h.kampungId] = (
      distrik: k?.distrik ?? '-',
      nama: k?.nama ?? h.kampungId,
      kg: (lama?.kg ?? 0) + beratKg,
      nilai: (lama?.nilai ?? 0) + h.nilai,
    );
  }
  final barisKampung = rekapKampung.values.toList()
    ..sort((a, b) => a.distrik.compareTo(b.distrik));
  final totalKg = barisKampung.fold<double>(0, (s, e) => s + e.kg);
  final totalNilaiSetor = barisKampung.fold<int>(0, (s, e) => s + e.nilai);

  final totalBatchDibayar =
      batch.where((b) => b.status == StatusBatch.dibayar).fold<int>(0, (s, b) => s + b.total);
  final totalBatchMenunggu =
      batch.where((b) => b.status != StatusBatch.dibayar).fold<int>(0, (s, b) => s + b.total);

  final hijauHonai = PdfColor.fromHex('#1B4332');
  final emasPapua = PdfColor.fromHex('#C99700');
  final abuMuda = PdfColor.fromHex('#F3F4F6');

  final awalPeriode = dicetakPada.subtract(const Duration(days: 30));

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(28),
      build: (ctx) => [
        // Kop Koperasi PapuaLogistik (Nuansa Pegunungan Tengah)
        pw.Container(
          padding: const pw.EdgeInsets.all(14),
          decoration: pw.BoxDecoration(
            color: hijauHonai,
            borderRadius: pw.BorderRadius.circular(8),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                'KOPERASI PAPUALOGISTIK DIGITAL',
                style: pw.TextStyle(
                  color: PdfColors.white,
                  fontSize: 16,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: 2),
              pw.Text(
                'Sistem Distribusi Hasil Bumi & Kebutuhan Pokok - Wilayah Pegunungan Tengah Papua',
                style: const pw.TextStyle(color: PdfColors.white, fontSize: 9.5),
              ),
            ],
          ),
        ),
        pw.Container(height: 3, color: emasPapua),
        pw.SizedBox(height: 12),

        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              'LAPORAN REKAP OPERASIONAL & KEUANGAN',
              style: pw.TextStyle(fontSize: 12.5, fontWeight: pw.FontWeight.bold),
            ),
            pw.Text(
              'Periode: ${tanggal(awalPeriode)} s.d. ${tanggal(dicetakPada)}',
              style: const pw.TextStyle(fontSize: 9.5),
            ),
          ],
        ),
        pw.Text(
          'Dicetak pada: ${tanggalJam(dicetakPada)}',
          style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700),
        ),
        pw.SizedBox(height: 14),

        // Ringkasan Eksekutif
        pw.Container(
          padding: const pw.EdgeInsets.all(10),
          decoration: pw.BoxDecoration(
            color: abuMuda,
            borderRadius: pw.BorderRadius.circular(6),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              _kotakAngka('Total Berat (Agregat)', '${angka(totalKg)} kg'),
              _kotakAngka('Total Nilai Setor Warga', rupiah(totalNilaiSetor)),
              _kotakAngka('Batch Dibayar', rupiah(totalBatchDibayar)),
              _kotakAngka('Batch Belum Bayar', rupiah(totalBatchMenunggu)),
            ],
          ),
        ),
        pw.SizedBox(height: 16),

        // Tabel 1: Ringkasan Berat & Nilai Setor per Distrik/Kampung
        pw.Text(
          '1. Ringkasan Distribusi per Distrik / Kampung (30 Hari Terakhir)',
          style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 6),
        if (barisKampung.isEmpty)
          pw.Text(
            'Belum ada agregat setor warga (>= 3 warga per kelompok) pada periode ini.',
            style: const pw.TextStyle(fontSize: 9.5, color: PdfColors.grey700),
          )
        else
          pw.TableHelper.fromTextArray(
            headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              fontSize: 9.5,
              color: PdfColors.white,
            ),
            headerDecoration: pw.BoxDecoration(color: hijauHonai),
            cellStyle: const pw.TextStyle(fontSize: 9),
            cellPadding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            headers: const ['Distrik', 'Kampung', 'Total Berat (kg)', 'Total Nilai Setor'],
            data: [
              for (final b in barisKampung)
                [b.distrik, b.nama, '${angka(b.kg)} kg', rupiah(b.nilai)],
              ['TOTAL', '', '${angka(totalKg)} kg', rupiah(totalNilaiSetor)],
            ],
          ),
        pw.SizedBox(height: 16),

        // Tabel 2: Status Batch Pembayaran
        pw.Text(
          '2. Status Batch Pembayaran Harian',
          style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 6),
        if (batch.isEmpty)
          pw.Text(
            'Belum ada batch pembayaran yang dibuat.',
            style: const pw.TextStyle(fontSize: 9.5, color: PdfColors.grey700),
          )
        else
          pw.TableHelper.fromTextArray(
            headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              fontSize: 9.5,
              color: PdfColors.white,
            ),
            headerDecoration: pw.BoxDecoration(color: hijauHonai),
            cellStyle: const pw.TextStyle(fontSize: 9),
            cellPadding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            headers: const ['ID Batch', 'Tanggal', 'Jml Tx', 'Total Nilai', 'Status'],
            data: [
              for (final b in batch.take(20))
                [
                  b.id,
                  tanggal(b.tanggal),
                  '${b.transaksiIds.length}',
                  rupiah(b.total),
                  switch (b.status) {
                    StatusBatch.menunggu => 'Menunggu Persetujuan',
                    StatusBatch.disetujui => 'Disetujui',
                    StatusBatch.dibayar => 'Sudah Dibayar',
                    StatusBatch.ditolak => 'Ditolak',
                  },
                ],
            ],
          ),
        pw.SizedBox(height: 16),

        // Tabel 3: Ringkasan Indikator MOV
        pw.Text(
          '3. Ringkasan Indikator Mutu (MOV)',
          style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 6),
        pw.TableHelper.fromTextArray(
          headerStyle: pw.TextStyle(
            fontWeight: pw.FontWeight.bold,
            fontSize: 9.5,
            color: PdfColors.white,
          ),
          headerDecoration: pw.BoxDecoration(color: hijauHonai),
          cellStyle: const pw.TextStyle(fontSize: 9),
          cellPadding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          headers: const ['Kode', 'Indikator', 'Target', 'Capaian'],
          data: [
            for (final m in dashboard.mov)
              [
                m.kode,
                m.nama,
                '${angka(m.targetMov)} ${m.satuan}',
                m.nilai == null ? '-' : '${angka(m.nilai!)} ${m.satuan}',
              ],
          ],
        ),
        pw.SizedBox(height: 28),

        // Tanda Tangan Pengurus Koperasi
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            _kolomTtd('Mengetahui,\nKetua Koperasi PapuaLogistik'),
            _kolomTtd('Wamena, ${tanggal(dicetakPada)}\nBendahara / Koordinator Logistik'),
          ],
        ),
      ],
    ),
  );

  return doc.save();
}

pw.Widget _kotakAngka(String label, String nilai) => pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(label,
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
        pw.SizedBox(height: 2),
        pw.Text(nilai,
            style: pw.TextStyle(fontSize: 10.5, fontWeight: pw.FontWeight.bold)),
      ],
    );

pw.Widget _kolomTtd(String jabatan) => pw.SizedBox(
      width: 210,
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.Text(jabatan,
              textAlign: pw.TextAlign.center,
              style: const pw.TextStyle(fontSize: 9.5)),
          pw.SizedBox(height: 46),
          pw.Container(height: 0.8, width: 150, color: PdfColors.black),
          pw.SizedBox(height: 3),
          pw.Text('( ........................................ )',
              style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700)),
        ],
      ),
    );

/// Mengambil data terbaru dari server/cloud, membuat PDF rekap, dan membuka
/// dialog Cetak / Bagikan PDF bawaan Android / Desktop.
Future<void> cetakAtauBagikanLaporanPdf(BuildContext context) async {
  final s = AppScope.of(context);
  try {
    final results = await Future.wait([
      s.cloudApi.dashboard(),
      s.cloudApi.master(),
      s.cloudApi.daftarBatch(),
      s.cloudApi.laporanHarga(),
    ]);
    final bytes = await buatLaporanRekapPdf(
      dashboard: results[0] as Dashboard,
      master: results[1] as MasterData,
      batch: results[2] as List<BatchPembayaran>,
      harga: results[3] as List<HargaAgregat>,
      dicetakPada: s.now,
    );
    await Printing.layoutPdf(
      name: 'Rekap_PapuaLogistik_${tanggal(s.now).replaceAll(' ', '_')}.pdf',
      onLayout: (_) async => bytes,
    );
  } catch (e) {
    if (context.mounted) {
      tampilkanPesan(context, 'Gagal membuat laporan PDF: $e', galat: true);
    }
  }
}
