import 'package:flutter/material.dart';
import 'package:papua_core/papua_core.dart';

import '../umum/widgets.dart';
import 'kantor_home.dart';

/// Ringkasan Kinerja 30 hari terakhir + form input mutu/stock opname berbasis data master server.
class MovTab extends StatelessWidget {
  final bool bolehEditMutu;
  const MovTab({super.key, this.bolehEditMutu = true});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Pemuat<(Dashboard, MasterData, List<RingkasanStok>)>(
      muat: () async => (
        await s.cloudApi.dashboard(),
        await s.cloudApi.master(),
        await s.cloudApi.daftarStok(),
      ),
      builder: (context, data, ulang) {
        final (d, master, stokList) = data;
        final menipis = stokList.where((e) => e.menipis || e.habis).toList();
        final tercapai = d.mov.where((i) => i.tercapai).length;
        final tarifZona = [
          for (final z in (master.tarif.perKg.keys.toList()..sort()))
            'Z$z: ${rupiah(master.tarif.perKg[z]!)}/kg',
        ].join(' · ');
        return ListView(padding: const EdgeInsets.all(16), children: [
          // Kartu ringkasan operasional koperasi bermotif Noken
          NokenPatternHeader(
            borderRadius: BorderRadius.circular(radiusKartu),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Ringkasan Operasional 30 Hari',
                          style: TextStyle(
                            color: Warna.emasMuda,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '$tercapai/${d.mov.length} Target Sehat',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${d.jumlahTransaksi} Transaksi Tercatat',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Periode ${tanggal(d.dari)} – ${tanggal(d.sampai)} · Tarif Aktif v${master.tarif.versi}',
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          // Grid 2x2 metrik operasional real-time
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(
                child: _Ringkas(
                  '${d.menungguBayar}',
                  'Menunggu Bayar',
                  rupiah(d.nilaiMenungguBayar),
                  ikon: Icons.payments_outlined,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _Ringkas(
                  '${d.kirimanBelumDikonfirmasi}',
                  'Kiriman Berjalan',
                  'Belum dipindai toko',
                  ikon: Icons.local_shipping_outlined,
                ),
              ),
            ]),
          ),
          const SizedBox(height: 10),
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(
                child: _Ringkas(
                  '${d.antreanHub}',
                  'Antrean Hub Distrik',
                  d.antreanHub == 0 ? 'Semua tersalur' : 'Menunggu sinyal',
                  ikon: Icons.hub_outlined,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _Ringkas(
                  '${master.kampungAktif.length}',
                  'Kampung Aktif',
                  '${master.agenAktif.length} agen · ${master.tokoAktif.length} toko',
                  ikon: Icons.public_rounded,
                ),
              ),
            ]),
          ),
          const SizedBox(height: 10),
          // Info tarif & katalog aktif
          Card(
            child: ListTile(
              leading: const CircleAvatar(
                backgroundColor: Warna.utamaMuda,
                foregroundColor: Warna.utama,
                child: Icon(Icons.price_change_outlined),
              ),
              title: Text(
                'Tarif Zona v${master.tarif.versi} · ${master.barangAktif.length} Komoditas Aktif',
                style:
                    const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
              ),
              subtitle: Text(
                'Biaya tetap ${rupiah(master.tarif.biayaTetap)} · $tarifZona',
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ),
          if (menipis.isNotEmpty) ...[
            const SizedBox(height: 8),
            Card(
              color: Warna.aksenMuda,
              child: ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Warna.aksen,
                  foregroundColor: Colors.white,
                  child: Icon(Icons.warning_amber_rounded, size: 20),
                ),
                title: Text(
                  '${menipis.length} Komoditas Stok Menipis / Habis',
                  style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5,
                      color: Warna.aksen),
                ),
                subtitle: Text(
                  menipis
                      .map((e) =>
                          '${e.barang.nama} (${angka(e.saldo)} ${e.barang.satuan})')
                      .join(' · '),
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ),
          ],
          const Judul('Kesehatan Layanan & Keuangan'),
          for (final i in d.mov) _KartuIndikator(i),
          const Judul('Efisiensi & Adopsi Lapangan'),
          for (final i in d.pendukung) _KartuIndikator(i),
          if (bolehEditMutu) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (_) => AppScope(
                    state: s,
                    child: _FormInput(
                      awal: d.input,
                      barangPokok: master.barang
                          .where((b) => b.jenis == JenisBarang.pokok)
                          .toList(),
                    ),
                  ),
                );
                if (ok == true) ulang();
              },
              icon: const Icon(Icons.edit_note),
              label: const Text('Catat Stock Opname & Biaya Bulanan'),
            ),
          ],
          const SizedBox(height: 8),
          const Text(
            'Selisih catatan gudang, adopsi sistem, dan biaya operasional dihitung dari input '
            'stock opname berkala. Ketepatan kiriman dan lama bayar dihitung otomatis dari log transaksi.',
            style: TextStyle(fontSize: 12, color: Warna.redup),
          ),
        ]);
      },
    );
  }
}

class _Ringkas extends StatelessWidget {
  final String angka;
  final String label;
  final String? sub;
  final IconData? ikon;
  const _Ringkas(this.angka, this.label, this.sub, {this.ikon});
  @override
  Widget build(BuildContext context) => Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(
              children: [
                Text(angka,
                    style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        color: Warna.honai)),
                const Spacer(),
                if (ikon != null) Icon(ikon, size: 20, color: Warna.utama),
              ],
            ),
            const SizedBox(height: 2),
            Text(label,
                style:
                    const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
            if (sub != null)
              Text(sub!,
                  style: const TextStyle(fontSize: 11.5, color: Warna.redup)),
          ]),
        ),
      );
}

class _KartuIndikator extends StatelessWidget {
  final Indikator i;
  const _KartuIndikator(this.i);

  String _f(double v) => i.satuan == '%'
      ? '${angka(v, desimal: 1)}%'
      : '${angka(v, desimal: 1)} ${i.satuan}';

  @override
  Widget build(BuildContext context) {
    final v = i.nilai;
    double? maju;
    if (v != null && i.baseline != i.targetMov) {
      maju = ((i.baseline - v) / (i.baseline - i.targetMov))
          .clamp(0, 1)
          .toDouble();
    }
    final warna = v == null
        ? Colors.grey
        : i.tercapai
            ? Warna.hijau
            : (maju ?? 0) >= 0.6
                ? Warna.emas
                : Warna.aksen;
    final tanda = i.makinKecilMakinBaik ? '≤' : '≥';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Text(i.nama,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w800)),
            ),
            Lencana(
                v == null
                    ? 'Belum ada data'
                    : i.tercapai
                        ? 'Sehat'
                        : 'Perlu perhatian',
                warna: warna),
          ]),
          const SizedBox(height: 6),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(v == null ? '-' : _f(v),
                style: TextStyle(
                    fontSize: 30, fontWeight: FontWeight.w800, color: warna)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                  'Standar koperasi $tanda${_f(i.targetMov)} · kondisi awal ${_f(i.baseline)}',
                  style: const TextStyle(fontSize: 12, color: Warna.redup)),
            ),
          ]),
          if (maju != null) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                  value: maju,
                  minHeight: 8,
                  color: warna,
                  backgroundColor: Colors.black12),
            ),
          ],
          const SizedBox(height: 6),
          Text(i.metode,
              style: const TextStyle(fontSize: 12, color: Warna.redup)),
        ]),
      ),
    );
  }
}

class _FormInput extends StatefulWidget {
  final InputMutu awal;
  final List<Barang> barangPokok;
  const _FormInput({required this.awal, required this.barangPokok});
  @override
  State<_FormInput> createState() => _FormInputState();
}

class _FormInputState extends State<_FormInput> {
  late final Map<String, TextEditingController> _gudang;
  late final TextEditingController _luar;
  late final TextEditingController _biaya;
  late final TextEditingController _awal;

  @override
  void initState() {
    super.initState();
    _gudang = {
      for (final b in widget.barangPokok)
        b.id: TextEditingController(
          text: () {
            final v = widget.awal.gudangKeluar[b.id] ?? 0;
            return angka(v, desimal: v % 1 == 0 ? 0 : 1);
          }(),
        ),
    };
    _luar = TextEditingController(text: '${widget.awal.transaksiDiLuarSistem}');
    _biaya = TextEditingController(text: '${widget.awal.biayaOperasional}');
    _awal = TextEditingController(text: '${widget.awal.biayaPerTransaksiAwal}');
  }

  @override
  void dispose() {
    for (final c in _gudang.values) {
      c.dispose();
    }
    _luar.dispose();
    _biaya.dispose();
    _awal.dispose();
    super.dispose();
  }

  double _d(TextEditingController c) =>
      double.tryParse(c.text.trim().replaceAll(',', '.')) ?? 0;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    Widget f(TextEditingController c, String label) => Padding(
          padding: const EdgeInsets.only(top: 10),
          child: TextField(
            controller: c,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: label),
          ),
        );
    return AlertDialog(
      title: const Text('Data pengukuran 30 hari'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Align(
              alignment: Alignment.centerLeft,
              child: Text('Catatan keluar gudang (stock opname)',
                  style: TextStyle(fontWeight: FontWeight.bold))),
          for (final b in widget.barangPokok)
            f(_gudang[b.id]!, '${b.nama} (${b.satuan})'),
          const SizedBox(height: 8),
          f(_luar, 'Transaksi di luar sistem (sampel buku agen)'),
          f(_biaya, 'Biaya operasional distribusi (Rp)'),
          f(_awal, 'Biaya per transaksi kondisi awal (Rp, > 0)'),
        ]),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal')),
        FilledButton(
          onPressed: () async {
            final biayaAwal = _d(_awal).round();
            if (biayaAwal <= 0) {
              tampilkanPesan(
                  context, 'Biaya per transaksi awal harus lebih dari 0',
                  galat: true);
              return;
            }
            try {
              await s.cloudApi.simpanInput(
                InputMutu(
                  gudangKeluar: {
                    for (final e in _gudang.entries) e.key: _d(e.value)
                  },
                  transaksiDiLuarSistem: _d(_luar).round(),
                  biayaOperasional: _d(_biaya).round(),
                  biayaPerTransaksiAwal: biayaAwal,
                ),
                'Petugas mutu',
              );
              if (context.mounted) Navigator.pop(context, true);
            } catch (e) {
              if (context.mounted) tampilkanPesan(context, '$e', galat: true);
            }
          },
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}
