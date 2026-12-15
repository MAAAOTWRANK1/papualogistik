import 'package:flutter/material.dart';
import 'package:papua_core/papua_core.dart';

import '../umum/widgets.dart';
import 'bayar_tab.dart';

/// Tab Inspeksi Timbangan & Mutu untuk Petugas Mutu (`MUTU01`) dan Manajer (`MGR01`).
/// Menampilkan berat/qty timbangan per transaksi, foto bukti timbangan, GPS,
/// serta tombol "Tandai Temuan" untuk mencatat dugaan kecurangan ke Audit Trail.
class MutuTab extends StatefulWidget {
  const MutuTab({super.key});
  @override
  State<MutuTab> createState() => _MutuTabState();
}

class _MutuTabState extends State<MutuTab> {
  int _rev = 0;
  String _filter = 'semua'; // semua | foto | setor | kirim

  void _ulang() => setState(() => _rev++);

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final api = s.cloudApi;
    return FutureBuilder<(List<Transaksi>, MasterData)>(
      key: ValueKey('mutu-$_rev'),
      future: () async {
        final txs = await api.daftarTransaksiMutu(batas: 120);
        final m = await api.master();
        return (txs, m);
      }(),
      builder: (context, snap) {
        if (!snap.hasData) {
          return snap.hasError
              ? Center(child: Text('Gagal memuat: ${snap.error}'))
              : const Center(child: CircularProgressIndicator());
        }
        final (semua, master) = snap.data!;
        final daftar = semua.where((t) {
          final adaFoto = (t.fotoId != null && t.fotoId!.isNotEmpty) ||
              (t.fotoBase64 != null && t.fotoBase64!.isNotEmpty);
          return switch (_filter) {
            'foto' => adaFoto,
            'setor' => t.jenis == JenisTransaksi.setor,
            'kirim' => t.jenis == JenisTransaksi.kirim,
            _ => true,
          };
        }).toList();

        return RefreshIndicator(
          onRefresh: () async => _ulang(),
          child: ListView(
            padding: const EdgeInsets.all(14),
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ChoiceChip(
                    label: Text('Semua (${semua.length})'),
                    selected: _filter == 'semua',
                    onSelected: (_) => setState(() => _filter = 'semua'),
                  ),
                  ChoiceChip(
                    label: const Text('Ada Foto'),
                    selected: _filter == 'foto',
                    onSelected: (_) => setState(() => _filter = 'foto'),
                  ),
                  ChoiceChip(
                    label: const Text('Setor Warga'),
                    selected: _filter == 'setor',
                    onSelected: (_) => setState(() => _filter = 'setor'),
                  ),
                  ChoiceChip(
                    label: const Text('Kirim Toko'),
                    selected: _filter == 'kirim',
                    onSelected: (_) => setState(() => _filter = 'kirim'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (daftar.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(
                    child: Text('Tidak ada transaksi pada filter ini.',
                        style: TextStyle(color: Warna.redup)),
                  ),
                )
              else
                for (final t in daftar)
                  _KartuInspeksiMutu(
                    t: t,
                    master: master,
                    onRefresh: _ulang,
                  ),
            ],
          ),
        );
      },
    );
  }
}

class _KartuInspeksiMutu extends StatelessWidget {
  final Transaksi t;
  final MasterData master;
  final VoidCallback onRefresh;
  const _KartuInspeksiMutu({
    required this.t,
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
    final isSetor = t.jenis == JenisTransaksi.setor;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Lencana(
                  isSetor ? 'SETOR' : 'KIRIM',
                  warna: isSetor ? Warna.utama : Warna.emas,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isSetor
                        ? 'Warga ${t.wargaId ?? '-'}'
                        : 'Toko ${t.tokoId ?? '-'}',
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 13.5),
                  ),
                ),
                Text(
                  rupiah(t.total),
                  style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5,
                      color: Warna.utama),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${t.id} · ${tanggalJam(t.dibuat)} · $kampung · Agen: $agen',
              style: const TextStyle(fontSize: 11.5, color: Warna.redup),
            ),
            const Divider(height: 14),
            for (final item in t.items)
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Row(
                  children: [
                    const Icon(Icons.scale_outlined,
                        size: 15, color: Warna.utama),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${master.barangById[item.barangId]?.nama ?? item.barangId}: '
                        '${angka(item.qty)} ${master.barangById[item.barangId]?.satuan ?? ''}',
                        style: const TextStyle(
                            fontSize: 12.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                    Text(rupiah(item.nilai),
                        style: const TextStyle(fontSize: 12)),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (adaFoto)
                  FilledButton.tonalIcon(
                    onPressed: () => tampilkanDialogFotoBukti(
                      context,
                      judul: 'Foto Timbangan · ${t.id}',
                      fotoId: t.fotoId,
                      fotoBase64: t.fotoBase64,
                      gps: t.gps,
                      keterangan: '$kampung · Agen: $agen · ${tanggalJam(t.dibuat)}',
                    ),
                    icon: const Icon(Icons.photo_camera_back_outlined, size: 16),
                    label: const Text('Cek Foto Timbangan',
                        style: TextStyle(fontSize: 12)),
                  )
                else
                  const Chip(
                    visualDensity: VisualDensity.compact,
                    avatar: Icon(Icons.no_photography_outlined,
                        size: 15, color: Warna.redup),
                    label: Text('Tanpa Foto', style: TextStyle(fontSize: 11)),
                  ),
                if (t.gps != null)
                  ActionChip(
                    visualDensity: VisualDensity.compact,
                    avatar: const Icon(Icons.location_on,
                        size: 15, color: Warna.utama),
                    label: Text(
                      '${t.gps!.lat.toStringAsFixed(4)}, ${t.gps!.lng.toStringAsFixed(4)}',
                      style: const TextStyle(fontSize: 11),
                    ),
                    onPressed: () => salinTautanGps(context, t.gps!),
                  ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Warna.aksen,
                    side: const BorderSide(color: Warna.aksen),
                  ),
                  onPressed: () async {
                    final alasan = await _dialogTemuanMutu(context, t.id);
                    if (alasan == null) return;
                    try {
                      await s.cloudApi.laporTemuanMutu(
                        t.id,
                        alasan,
                        s.pemilikId ?? 'MUTU01',
                      );
                      onRefresh();
                      if (context.mounted) {
                        tampilkanPesan(
                            context, 'Temuan dicatat ke Audit Trail');
                      }
                    } catch (e) {
                      if (context.mounted) {
                        tampilkanPesan(context, '$e', galat: true);
                      }
                    }
                  },
                  icon: const Icon(Icons.flag_outlined, size: 16),
                  label: const Text('Tandai Temuan',
                      style: TextStyle(fontSize: 12)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

Future<String?> _dialogTemuanMutu(BuildContext context, String txId) async {
  final ctrl = TextEditingController();
  final hasil = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Catat Temuan Mutu · $txId'),
      content: TextField(
        controller: ctrl,
        maxLines: 2,
        autofocus: true,
        decoration: const InputDecoration(
          labelText: 'Keterangan temuan (min. 3 karakter)',
          hintText: 'Contoh: Timbangan di foto 8 kg, tertulis 12 kg',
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
          child: const Text('Simpan Temuan'),
        ),
      ],
    ),
  );
  ctrl.dispose();
  return hasil;
}
