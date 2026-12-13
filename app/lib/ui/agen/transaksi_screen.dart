import 'dart:async';

import 'package:flutter/material.dart';
import 'package:papua_core/papua_core.dart';

import '../umum/bukti_lapangan.dart';
import '../umum/widgets.dart';
import 'struk_screen.dart';

/// Pencatatan transaksi offline dengan antarmuka bergambar.
/// Menonjolkan berat total (kg), distrik/kampung tujuan, dan tarif otomatis.
class TransaksiScreen extends StatefulWidget {
  final JenisTransaksi jenis;
  final Warga? warga;
  const TransaksiScreen({super.key, required this.jenis, this.warga});

  @override
  State<TransaksiScreen> createState() => _TransaksiScreenState();
}

class _TransaksiScreenState extends State<TransaksiScreen> {
  final _qty = <String, double>{};
  final _jam = Stopwatch()..start();
  String? _tokoId;
  bool _menyimpan = false;
  String? _fotoBase64;
  KoordinatGps? _gps;

  void _ubah(String id, double d) => setState(() {
        final v = (_qty[id] ?? 0) + d;
        if (v <= 0) {
          _qty.remove(id);
        } else {
          _qty[id] = v;
        }
      });

  Future<void> _ketik(Barang b) async {
    final c = TextEditingController(
        text: _qty[b.id] == null ? '' : angka(_qty[b.id]!, desimal: 1));
    try {
      final v = await showDialog<double>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('${b.nama} (${b.satuan})'),
          content: TextField(
            controller: c,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Jumlah'),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Batal')),
            FilledButton(
                onPressed: () => Navigator.pop(
                    ctx, double.tryParse(c.text.replaceAll(',', '.')) ?? 0),
                child: const Text('OK')),
          ],
        ),
      );
      if (v == null || !mounted) return;
      setState(() => v <= 0 ? _qty.remove(b.id) : _qty[b.id] = v);
    } finally {
      c.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final m = s.master!;
    final setor = widget.jenis == JenisTransaksi.setor;
    final agen = m.agenById[s.pemilikId];
    final tokoSaya = m.tokoAktif
        .where((t) =>
            (agen == null || agen.kampungIds.contains(t.kampungId)) &&
            (m.kampungById[t.kampungId]?.aktif ?? false))
        .toList();
    if (!setor) {
      if (_tokoId != null && !tokoSaya.any((t) => t.id == _tokoId)) {
        _tokoId = null;
      }
      _tokoId ??= tokoSaya.isEmpty ? null : tokoSaya.first.id;
    }
    final kampungId =
        setor ? widget.warga!.kampungId : m.tokoById[_tokoId]?.kampungId;
    final kampung = kampungId == null ? null : m.kampungById[kampungId];
    final barang = m.barangAktif
        .where(
            (b) => b.jenis == (setor ? JenisBarang.setor : JenisBarang.pokok))
        .toList();
    final items = [
      for (final e in _qty.entries)
        ItemTransaksi(e.key, e.value, m.barangById[e.key]!.harga)
    ];
    final tarif = kampungId == null ? null : s.hitungTarif(items, kampungId);
    final nilai = items.fold<int>(0, (a, i) => a + i.nilai);
    final total = tarif == null
        ? 0
        : (setor ? nilai - tarif.total : nilai + tarif.total);

    return Scaffold(
      appBar: AppBar(
        title: Text(setor ? 'Setor: ${widget.warga!.nama}' : 'Kirim ke Toko'),
        actions: [
          Center(
            child: Padding(
              padding: const EdgeInsets.only(right: 16),
              child: _PengukurWaktu(jam: _jam),
            ),
          ),
        ],
      ),
      body: Column(children: [
        const PitaStatus(),
        if (!setor)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: DropdownButtonFormField<String>(
              initialValue: _tokoId,
              decoration: const InputDecoration(
                  labelText: 'Toko tujuan', border: OutlineInputBorder()),
              items: [
                for (final t in tokoSaya)
                  DropdownMenuItem(
                      value: t.id,
                      child: Text(
                          '${t.nama} · ${m.kampungById[t.kampungId]?.nama}')),
              ],
              onChanged: (v) => setState(() => _tokoId = v),
            ),
          ),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.all(12),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 220,
                mainAxisExtent: 192,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10),
            itemCount: barang.length,
            itemBuilder: (_, i) {
              final b = barang[i];
              final q = _qty[b.id] ?? 0;
              final pilih = q > 0;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                decoration: BoxDecoration(
                  color: pilih ? Warna.utamaMuda : Warna.permukaan,
                  borderRadius: BorderRadius.circular(radiusKartu),
                  border: Border.all(
                      color: pilih ? Warna.honai : Warna.garis,
                      width: pilih ? 2 : 1),
                ),
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(radiusKartu),
                    onTap: () => _ubah(b.id, 1),
                    onLongPress: () => _ketik(b),
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Column(children: [
                        const SizedBox(height: 4),
                        IkonBarang(b.id, size: 52),
                        const SizedBox(height: 8),
                        Text(b.nama,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontWeight: FontWeight.w800, fontSize: 15)),
                        Text('${rupiah(b.harga)}/${b.satuan}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall),
                        const Spacer(),
                        Container(
                          decoration: BoxDecoration(
                            color: pilih ? Warna.permukaan : Warna.latar,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  color: Warna.honai,
                                  onPressed:
                                      pilih ? () => _ubah(b.id, -1) : null,
                                  icon: const Icon(Icons.remove_rounded),
                                ),
                                GestureDetector(
                                  onTap: () => _ketik(b),
                                  child: Text(
                                      angka(q, desimal: q % 1 == 0 ? 0 : 1),
                                      style: const TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.w800)),
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  color: Warna.honai,
                                  onPressed: () => _ubah(b.id, 1),
                                  icon: const Icon(Icons.add_rounded),
                                ),
                              ]),
                        ),
                      ]),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: Warna.permukaan,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: const Border(top: BorderSide(color: Warna.garis)),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withValues(alpha: 0.08),
                  blurRadius: 18,
                  offset: const Offset(0, -4)),
            ],
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Sorotan Distrik/Kampung & Berat Total (kg)
                    if (kampung != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(children: [
                          Expanded(
                            child: Text(
                              '${kampung.nama} · Distrik ${kampung.distrik} (Zona ${kampung.zona})',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 13.5,
                                color: Warna.honai,
                              ),
                            ),
                          ),
                          Lencana(
                            '${angka(tarif?.beratKg ?? 0, desimal: (tarif?.beratKg ?? 0) % 1 == 0 ? 0 : 1)} kg',
                            warna: Warna.honai,
                          ),
                        ]),
                      ),
                    Row(children: [
                      const Expanded(child: Text('Nilai barang')),
                      Text(rupiah(nilai),
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                    ]),
                    Row(children: [
                      Expanded(
                          child: Text(setor
                              ? 'Tarif angkut (dipotong)'
                              : 'Tarif angkut (ditagih)')),
                      Text(rupiah(tarif?.total ?? 0),
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                    ]),
                    if (tarif != null && items.isNotEmpty)
                      Text(tarif.penjelasan,
                          style:
                              const TextStyle(fontSize: 12, color: Warna.redup)),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Divider(),
                    ),
                    Row(children: [
                      Expanded(
                        child: Text(
                            setor ? 'Dibayar ke warga' : 'Tagihan toko',
                            style: const TextStyle(
                                fontWeight: FontWeight.w800, fontSize: 16)),
                      ),
                      Text(rupiah(total),
                          style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 22,
                              color: Warna.honai)),
                    ]),
                    if (setor) ...[
                      const SizedBox(height: 8),
                      KartuBuktiLapangan(
                        fotoBase64: _fotoBase64,
                        gps: _gps,
                        onFotoChanged: (v) => setState(() => _fotoBase64 = v),
                        onGpsChanged: (v) => setState(() => _gps = v),
                      ),
                    ],
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: items.isEmpty ||
                              kampungId == null ||
                              _menyimpan ||
                              (setor && total < 0)
                          ? null
                          : () async {
                              setState(() => _menyimpan = true);
                              try {
                                final t = await s.catatTransaksi(
                                  jenis: widget.jenis,
                                  kampungId: kampungId,
                                  wargaId: widget.warga?.id,
                                  tokoId: setor ? null : _tokoId,
                                  items: items,
                                  gps: _gps,
                                  fotoBase64: _fotoBase64,
                                );
                                if (!context.mounted) return;
                                Navigator.pushReplacement(
                                    context,
                                    MaterialPageRoute<void>(
                                        builder: (_) => StrukScreen(
                                            transaksi: t,
                                            durasi: _jam.elapsed,
                                            baru: true)));
                              } catch (e) {
                                if (context.mounted) {
                                  tampilkanPesan(context, 'Gagal menyimpan: $e',
                                      galat: true);
                                }
                              } finally {
                                if (mounted) {
                                  setState(() => _menyimpan = false);
                                }
                              }
                            },
                      icon: const Icon(Icons.print_rounded),
                      label: const Text('Simpan dan Cetak'),
                    ),
                  ]),
            ),
          ),
        ),
      ]),
    );
  }
}

/// Widget timer terisolasi agar grid barang tidak ikut rebuild setiap detik.
class _PengukurWaktu extends StatefulWidget {
  final Stopwatch jam;
  const _PengukurWaktu({required this.jam});

  @override
  State<_PengukurWaktu> createState() => _PengukurWaktuState();
}

class _PengukurWaktuState extends State<_PengukurWaktu> {
  late final Timer _detik;

  @override
  void initState() {
    super.initState();
    _detik = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _detik.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dtk = widget.jam.elapsed.inSeconds;
    final waktu = '${dtk ~/ 60}:${(dtk % 60).toString().padLeft(2, '0')}';
    final lewat = dtk > 180;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: lewat
            ? Warna.aksen
            : Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.timer_outlined, size: 16, color: Colors.white),
        const SizedBox(width: 4),
        Text(
          waktu,
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            color: Colors.white,
            fontSize: 13.5,
          ),
        ),
      ]),
    );
  }
}
