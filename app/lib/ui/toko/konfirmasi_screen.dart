import 'package:flutter/material.dart';
import 'package:papua_core/papua_core.dart';

import '../umum/bukti_lapangan.dart';
import '../umum/widgets.dart';

/// Toko menandai barang sesuai standar atau tidak. Sumber indikator
/// "pengiriman tidak memenuhi standar".
class KonfirmasiScreen extends StatefulWidget {
  final String kirimanId;
  final Transaksi? kiriman;
  const KonfirmasiScreen({super.key, required this.kirimanId, this.kiriman});

  @override
  State<KonfirmasiScreen> createState() => _KonfirmasiScreenState();
}

class _KonfirmasiScreenState extends State<KonfirmasiScreen> {
  final _alasan = <String>{};
  bool? _sesuai;
  String? _fotoBase64;
  KoordinatGps? _gps;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final m = s.master;
    final t = widget.kiriman;
    return Scaffold(
      appBar: AppBar(title: const Text('Terima barang')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(widget.kirimanId,
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 16)),
              if (t == null)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text(
                      'Rincian belum ada di HP (belum sinkron). Konfirmasi tetap dicatat dan dicocokkan di server.'),
                )
              else ...[
                Text('Dikirim ${tanggalJam(t.dibuat)} oleh agen ${t.agenId}'),
                const SizedBox(height: 8),
                for (final i in t.items)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: IkonBarang(i.barangId),
                    title: Text(m?.barangById[i.barangId]?.nama ?? i.barangId),
                    trailing: Text(
                        '${angka(i.qty)} ${m?.barangById[i.barangId]?.satuan ?? ''}',
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w800)),
                  ),
              ],
            ]),
          ),
        ),
        const SizedBox(height: 12),
        const Text('Apakah barang sesuai?',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: _Pilihan(
              ikon: Icons.thumb_up,
              label: 'Sesuai',
              warna: Warna.hijau,
              aktif: _sesuai == true,
              onTap: () => setState(() => _sesuai = true),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _Pilihan(
              ikon: Icons.thumb_down,
              label: 'Tidak sesuai',
              warna: Warna.aksen,
              aktif: _sesuai == false,
              onTap: () => setState(() => _sesuai = false),
            ),
          ),
        ]),
        if (_sesuai == false) ...[
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final a in alasanTidakStandar)
              FilterChip(
                label: Text(a),
                selected: _alasan.contains(a),
                onSelected: (v) =>
                    setState(() => v ? _alasan.add(a) : _alasan.remove(a)),
              ),
          ]),
        ],
        const SizedBox(height: 12),
        KartuBuktiLapangan(
          fotoBase64: _fotoBase64,
          gps: _gps,
          onFotoChanged: (v) => setState(() => _fotoBase64 = v),
          onGpsChanged: (v) => setState(() => _gps = v),
        ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: _sesuai == null || (_sesuai == false && _alasan.isEmpty)
              ? null
              : () async {
                  await s.konfirmasi(
                    kirimanId: widget.kirimanId,
                    sesuai: _sesuai!,
                    alasan: _alasan.toList(),
                    gps: _gps,
                    fotoBase64: _fotoBase64,
                  );
                  if (!context.mounted) return;
                  tampilkanPesan(
                      context, 'Penerimaan dicatat. Kirim saat sinkron.');
                  Navigator.pop(context);
                },
          child: const Text('Simpan'),
        ),
      ]),
    );
  }
}

class _Pilihan extends StatelessWidget {
  final IconData ikon;
  final String label;
  final Color warna;
  final bool aktif;
  final VoidCallback onTap;
  const _Pilihan({
    required this.ikon,
    required this.label,
    required this.warna,
    required this.aktif,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Material(
        color: aktif ? warna : warna.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 22),
            child: Column(children: [
              Icon(ikon, size: 40, color: aktif ? Colors.white : warna),
              const SizedBox(height: 6),
              Text(label,
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: aktif ? Colors.white : warna)),
            ]),
          ),
        ),
      );
}
