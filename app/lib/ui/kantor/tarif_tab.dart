import 'package:flutter/material.dart';
import 'package:papua_core/papua_core.dart';

import '../umum/widgets.dart';
import 'kantor_home.dart';
import 'master_tab.dart';

enum _ModeTarifMaster { tarif, master }

/// Pengurus: formula tarif transparan, laporan harga agregat, serta
/// manajemen master data (kampung, barang, agen, toko, dan PIN perangkat).
class TarifTab extends StatefulWidget {
  final bool awalMaster;
  const TarifTab({super.key, this.awalMaster = false});

  @override
  State<TarifTab> createState() => _TarifTabState();
}

class _TarifTabState extends State<TarifTab> {
  late _ModeTarifMaster _mode =
      widget.awalMaster ? _ModeTarifMaster.master : _ModeTarifMaster.tarif;

  @override
  void didUpdateWidget(covariant TarifTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.awalMaster != oldWidget.awalMaster) {
      _mode =
          widget.awalMaster ? _ModeTarifMaster.master : _ModeTarifMaster.tarif;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: SizedBox(
            width: double.infinity,
            child: SegmentedButton<_ModeTarifMaster>(
              segments: const [
                ButtonSegment(
                  value: _ModeTarifMaster.tarif,
                  label: Text('Tarif & Harga'),
                  icon: Icon(Icons.price_change_rounded),
                ),
                ButtonSegment(
                  value: _ModeTarifMaster.master,
                  label: Text('Master & PIN'),
                  icon: Icon(Icons.storage_rounded),
                ),
              ],
              selected: {_mode},
              onSelectionChanged: (v) => setState(() => _mode = v.first),
            ),
          ),
        ),
        Expanded(
          child: _mode == _ModeTarifMaster.master
              ? const MasterTab()
              : _KontenTarif(
                  onBukaMaster: () =>
                      setState(() => _mode = _ModeTarifMaster.master),
                ),
        ),
      ],
    );
  }
}

class _KontenTarif extends StatelessWidget {
  final VoidCallback onBukaMaster;
  const _KontenTarif({required this.onBukaMaster});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Pemuat<(MasterData, List<HargaAgregat>)>(
      muat: () async =>
          (await s.cloudApi.master(), await s.cloudApi.laporanHarga()),
      builder: (context, data, ulang) {
        final (m, harga) = data;
        final t = m.tarif;
        return ListView(padding: const EdgeInsets.all(16), children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Tarif angkut versi ${t.versi}',
                        style: const TextStyle(
                            fontSize: 20, fontWeight: FontWeight.w800)),
                    Text(
                        'Berlaku sejak ${tanggal(t.berlakuMulai)}, ditetapkan ${t.dibuatOleh}'),
                    const NokenDivider(),
                    const Text(
                        'tarif = biaya tetap + (berat dibulatkan ke atas) x tarif per kg zona'),
                    const SizedBox(height: 8),
                    Table(
                      columnWidths: const {
                        0: FlexColumnWidth(2),
                        1: FlexColumnWidth(1)
                      },
                      children: [
                        TableRow(children: [
                          const Text('Biaya tetap'),
                          Text(rupiah(t.biayaTetap), textAlign: TextAlign.right)
                        ]),
                        for (final e in t.perKg.entries)
                          TableRow(children: [
                            Text(
                                'Zona ${e.key}: ${m.kampung.where((k) => k.zona == e.key).map((k) => k.nama).join(', ')}'),
                            Text('${rupiah(e.value)}/kg',
                                textAlign: TextAlign.right),
                          ]),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      OutlinedButton.icon(
                        onPressed: () async {
                          final ok = await showDialog<bool>(
                              context: context,
                              builder: (_) =>
                                  AppScope(state: s, child: _FormTarif(t)));
                          if (ok == true) {
                            await s.segarkanMasterLokal();
                            ulang();
                          }
                        },
                        icon: const Icon(Icons.edit),
                        label: const Text('Tetapkan tarif baru'),
                      ),
                      FilledButton.icon(
                        onPressed: onBukaMaster,
                        icon: const Icon(Icons.storage_rounded),
                        label: const Text('Kelola Master & PIN'),
                      ),
                    ]),
                    const SizedBox(height: 8),
                    const Text(
                        'Tarif dan master baru turun ke HP agen/toko pada sinkron berikutnya. Transaksi lama tetap memakai versi tarifnya.',
                        style: TextStyle(fontSize: 12, color: Warna.redup)),
                  ]),
            ),
          ),
          const Judul('Harga setor per kampung (agregat 30 hari)'),
          const Text(
              'Hanya data agregat. Kelompok dengan kurang dari 3 warga tidak ditampilkan agar harga perorangan tidak bisa ditebak.',
              style: TextStyle(fontSize: 12, color: Warna.redup)),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columns: const [
                DataColumn(label: Text('Kampung')),
                DataColumn(label: Text('Barang')),
                DataColumn(label: Text('Volume'), numeric: true),
                DataColumn(label: Text('Harga rata-rata'), numeric: true),
                DataColumn(label: Text('Warga'), numeric: true),
              ],
              rows: [
                for (final h in harga)
                  DataRow(cells: [
                    DataCell(
                        Text(m.kampungById[h.kampungId]?.nama ?? h.kampungId)),
                    DataCell(
                        Text(m.barangById[h.barangId]?.nama ?? h.barangId)),
                    DataCell(Text(
                        '${angka(h.volume)} ${m.barangById[h.barangId]?.satuan ?? ''}')),
                    DataCell(Text(rupiah(h.hargaRata))),
                    DataCell(Text('${h.jumlahWarga}')),
                  ]),
              ],
            ),
          ),
        ]);
      },
    );
  }
}

class _FormTarif extends StatefulWidget {
  final TarifVersi awal;
  const _FormTarif(this.awal);
  @override
  State<_FormTarif> createState() => _FormTarifState();
}

class _FormTarifState extends State<_FormTarif> {
  late final _tetap = TextEditingController(text: '${widget.awal.biayaTetap}');
  late final _zona = {
    for (final e in widget.awal.perKg.entries)
      e.key: TextEditingController(text: '${e.value}')
  };

  @override
  void dispose() {
    _tetap.dispose();
    for (final c in _zona.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    int n(TextEditingController c) =>
        int.tryParse(c.text.replaceAll('.', '').trim()) ?? -1;
    return AlertDialog(
      title: const Text('Tarif baru'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(
            controller: _tetap,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Biaya tetap (Rp)')),
        const SizedBox(height: 8),
        for (final e in _zona.entries) ...[
          TextField(
              controller: e.value,
              keyboardType: TextInputType.number,
              decoration:
                  InputDecoration(labelText: 'Zona ${e.key} per kg (Rp)')),
          const SizedBox(height: 8),
        ],
        const Text(
            'Perubahan tarif adalah keputusan pengurus koperasi dan tercatat di audit trail.',
            style: TextStyle(fontSize: 12)),
      ]),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal')),
        FilledButton(
          onPressed: () async {
            try {
              await s.cloudApi.tetapkanTarif(
                biayaTetap: n(_tetap),
                perKg: {for (final e in _zona.entries) e.key: n(e.value)},
                oleh: 'Pengurus',
              );
              if (context.mounted) Navigator.pop(context, true);
            } catch (e) {
              if (context.mounted) tampilkanPesan(context, '$e', galat: true);
            }
          },
          child: const Text('Tetapkan'),
        ),
      ],
    );
  }
}
