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
    return Pemuat<(Dashboard, MasterData)>(
      muat: () async =>
          (await s.cloudApi.dashboard(), await s.cloudApi.master()),
      builder: (context, data, ulang) {
        final (d, master) = data;
        final tercapai = d.mov.where((i) => i.tercapai).length;
        return ListView(padding: const EdgeInsets.all(16), children: [
          // Kartu ringkasan Kantor memakai NokenPatternHeader
          NokenPatternHeader(
            borderRadius: BorderRadius.circular(radiusKartu),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$tercapai dari ${d.mov.length} indikator Kinerja tercapai',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Periode ${tanggal(d.dari)} – ${tanggal(d.sampai)} · ${d.jumlahTransaksi} transaksi tercatat',
                    style: const TextStyle(
                      color: Warna.emasMuda,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(
                child: _Ringkas('${d.menungguBayar}', 'menunggu bayar',
                    rupiah(d.nilaiMenungguBayar)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _Ringkas('${d.kirimanBelumDikonfirmasi}',
                    'kiriman belum dikonfirmasi', null),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _Ringkas('${d.antreanHub}', 'tertahan di hub', null),
              ),
            ]),
          ),
          const Judul('Indikator Kinerja'),
          for (final i in d.mov) _KartuIndikator(i),
          const Judul('Indikator pendukung'),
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
              label: const Text('Isi data stock opname, buku agen, dan biaya'),
            ),
          ],
          const SizedBox(height: 8),
          const Text(
            'Selisih catatan, tercatat di sistem, dan biaya per transaksi memakai input '
            'petugas mutu, koordinator adopsi, dan keuangan. Indikator lain dihitung '
            'langsung dari log sistem.',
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
  const _Ringkas(this.angka, this.label, this.sub);
  @override
  Widget build(BuildContext context) => Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(angka,
                style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    color: Warna.honai)),
            Text(label,
                style:
                    const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
            if (sub != null)
              Text(sub!, style: Theme.of(context).textTheme.bodySmall),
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
                    ? 'belum ada data'
                    : i.tercapai
                        ? 'Tercapai'
                        : 'Belum tercapai',
                warna: warna),
          ]),
          const SizedBox(height: 6),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(v == null ? '-' : _f(v),
                style: TextStyle(
                    fontSize: 32, fontWeight: FontWeight.w800, color: warna)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                  'awal ${_f(i.baseline)} · target pilot ${_f(i.targetPilot)} · target MOV $tanda${_f(i.targetMov)}',
                  style: const TextStyle(fontSize: 12)),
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
