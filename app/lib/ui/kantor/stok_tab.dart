import 'package:flutter/material.dart';
import 'package:papua_core/papua_core.dart';

import '../../state/app_state.dart';
import '../umum/widgets.dart';
import 'kantor_home.dart';

enum _FilterStok { semua, pokok, setor, menipis }

/// Manajemen Stok Gudang Koperasi (Saldo Real-Time, Peringatan Stok Menipis,
/// Mutasi Masuk/Keluar/Penyesuaian, & Kartu Stok per Komoditas).
class StokTab extends StatefulWidget {
  const StokTab({super.key});

  @override
  State<StokTab> createState() => _StokTabState();
}

class _StokTabState extends State<StokTab> {
  _FilterStok _filter = _FilterStok.semua;
  String _cari = '';

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final adalahManajer = s.peran == Peran.manajer;
    final bolehTambahBarang =
        s.peran == Peran.manajer || s.peran == Peran.logistik;

    return Pemuat<List<RingkasanStok>>(
      muat: () => s.cloudApi.daftarStok(),
      builder: (context, list, ulang) {
        final menipisCount = list.where((e) => e.menipis || e.habis).length;
        final q = _cari.trim().toLowerCase();
        final tampil = list.where((e) {
          final cocokFilter = switch (_filter) {
            _FilterStok.semua => true,
            _FilterStok.pokok => e.barang.jenis == JenisBarang.pokok,
            _FilterStok.setor => e.barang.jenis == JenisBarang.setor,
            _FilterStok.menipis => e.menipis || e.habis,
          };
          if (!cocokFilter) return false;
          if (q.isEmpty) return true;
          return e.barang.nama.toLowerCase().contains(q) ||
              e.barang.id.toLowerCase().contains(q);
        }).toList();

        return ListView(padding: const EdgeInsets.all(16), children: [
          NokenPatternHeader(
            borderRadius: BorderRadius.circular(radiusKartu),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Stok Gudang Koperasi',
                    style: TextStyle(
                      color: Warna.emasMuda,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    menipisCount == 0
                        ? 'Semua ${list.length} komoditas aman'
                        : '$menipisCount komoditas menipis / habis',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Stok bertambah otomatis saat setor warga & berkurang saat kirim ke toko.',
                    style: TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Cari nama atau ID barang...',
                  ),
                  onChanged: (v) => setState(() => _cari = v),
                ),
              ),
              if (bolehTambahBarang) ...[
                const SizedBox(width: 10),
                FilledButton.icon(
                  onPressed: () async {
                    final ok = await _dialogTambahBarang(context, s);
                    if (ok) ulang();
                  },
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Barang Baru'),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              ChoiceChip(
                label: Text('Semua (${list.length})'),
                selected: _filter == _FilterStok.semua,
                onSelected: (_) => setState(() => _filter = _FilterStok.semua),
              ),
              ChoiceChip(
                label: const Text('Kebutuhan Pokok'),
                selected: _filter == _FilterStok.pokok,
                onSelected: (_) => setState(() => _filter = _FilterStok.pokok),
              ),
              ChoiceChip(
                label: const Text('Hasil Bumi'),
                selected: _filter == _FilterStok.setor,
                onSelected: (_) => setState(() => _filter = _FilterStok.setor),
              ),
              ChoiceChip(
                label: Text('Menipis ($menipisCount)'),
                selected: _filter == _FilterStok.menipis,
                onSelected: (_) =>
                    setState(() => _filter = _FilterStok.menipis),
              ),
            ],
          ),
          const Judul('Daftar Saldo Gudang'),
          if (tampil.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Column(
                children: [
                  const Text('Barang tidak ditemukan di daftar stok.',
                      style: TextStyle(color: Warna.redup)),
                  if (bolehTambahBarang && _cari.trim().isNotEmpty) ...[
                    const SizedBox(height: 10),
                    FilledButton.tonalIcon(
                      onPressed: () async {
                        final ok = await _dialogTambahBarang(
                          context,
                          s,
                          namaAwal: _cari.trim(),
                        );
                        if (ok) ulang();
                      },
                      icon: const Icon(Icons.add_circle_outline),
                      label: Text('Tambah "${_cari.trim()}" sebagai barang baru'),
                    ),
                  ],
                ],
              ),
            ),
          for (final item in tampil)
            _KartuStokBarang(
              item: item,
              adalahManajer: adalahManajer,
              onRefresh: ulang,
            ),
        ]);
      },
    );
  }
}

class _KartuStokBarang extends StatelessWidget {
  final RingkasanStok item;
  final bool adalahManajer;
  final VoidCallback onRefresh;

  const _KartuStokBarang({
    required this.item,
    required this.adalahManajer,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final b = item.barang;
    final warnaStatus = item.habis
        ? Warna.aksen
        : item.menipis
            ? Warna.emas
            : Warna.hijau;
    final labelStatus = item.habis
        ? 'Habis'
        : item.menipis
            ? 'Menipis'
            : 'Aman';

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                IkonBarang(b.id),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(b.nama,
                          style: const TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 15)),
                      Text(
                        '${b.jenis == JenisBarang.pokok ? 'Kebutuhan Pokok' : 'Hasil Bumi'}'
                        ' · Min. ${angka(b.stokMinimum)} ${b.satuan}',
                        style:
                            const TextStyle(fontSize: 12, color: Warna.redup),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${angka(item.saldo)} ${b.satuan}',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: warnaStatus,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Lencana(labelStatus, warna: warnaStatus),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                FilledButton.tonalIcon(
                  onPressed: () async {
                    final ok = await _dialogMutasi(
                      context,
                      s,
                      item,
                      JenisMutasiStok.masuk,
                    );
                    if (ok) onRefresh();
                  },
                  icon: const Icon(Icons.add_box_outlined, size: 16),
                  label: const Text('Stok Masuk',
                      style: TextStyle(fontSize: 12)),
                ),
                OutlinedButton.icon(
                  onPressed: () async {
                    final ok = await _dialogMutasi(
                      context,
                      s,
                      item,
                      JenisMutasiStok.penyesuaian,
                    );
                    if (ok) onRefresh();
                  },
                  icon: const Icon(Icons.tune_rounded, size: 16),
                  label: const Text('Penyesuaian',
                      style: TextStyle(fontSize: 12)),
                ),
                OutlinedButton.icon(
                  onPressed: () => _bukaKartuStok(context, s, item),
                  icon: const Icon(Icons.history_rounded, size: 16),
                  label: const Text('Kartu Stok',
                      style: TextStyle(fontSize: 12)),
                ),
                if (adalahManajer)
                  TextButton.icon(
                    onPressed: () async {
                      final ok = await _dialogBatasMin(context, s, item);
                      if (ok) onRefresh();
                    },
                    icon: const Icon(Icons.notifications_active_outlined,
                        size: 16),
                    label: const Text('Batas Min',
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

Future<bool> _dialogMutasi(
  BuildContext context,
  AppState s,
  RingkasanStok item,
  JenisMutasiStok awalJenis,
) async {
  var jenis = awalJenis;
  final qtyCtrl = TextEditingController(
      text: awalJenis == JenisMutasiStok.penyesuaian
          ? angka(item.saldo)
          : '');
  final ketCtrl = TextEditingController();
  String? err;

  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setD) => AlertDialog(
        title: Text('Mutasi Stok · ${item.barang.nama}'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Saldo saat ini: ${angka(item.saldo)} ${item.barang.satuan}',
                style: const TextStyle(fontSize: 12.5, color: Warna.redup),
              ),
              const SizedBox(height: 10),
              SegmentedButton<JenisMutasiStok>(
                segments: const [
                  ButtonSegment(
                      value: JenisMutasiStok.masuk, label: Text('Masuk')),
                  ButtonSegment(
                      value: JenisMutasiStok.keluar, label: Text('Keluar')),
                  ButtonSegment(
                      value: JenisMutasiStok.penyesuaian, label: Text('Opname')),
                ],
                selected: {jenis},
                onSelectionChanged: (sel) => setD(() => jenis = sel.first),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: qtyCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: jenis == JenisMutasiStok.penyesuaian
                      ? 'Saldo Fisik Baru (${item.barang.satuan})'
                      : 'Jumlah (${item.barang.satuan})',
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: ketCtrl,
                decoration: InputDecoration(
                  labelText: 'Keterangan',
                  hintText: jenis == JenisMutasiStok.masuk
                      ? 'Mis. Belanja dari supplier Jayapura'
                      : 'Mis. Koreksi timbangan / rusak',
                  errorText: err,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal')),
          FilledButton(
            onPressed: () async {
              final q =
                  double.tryParse(qtyCtrl.text.trim().replaceAll(',', '.'));
              final ket = ketCtrl.text.trim();
              if (q == null ||
                  (jenis == JenisMutasiStok.penyesuaian ? q < 0 : q <= 0)) {
                setD(() => err = 'Jumlah tidak valid');
                return;
              }
              if (ket.length < 3) {
                setD(() => err = 'Keterangan minimal 3 karakter');
                return;
              }
              try {
                await s.cloudApi.catatMutasiStok(
                  barangId: item.barang.id,
                  jenis: jenis,
                  qty: q,
                  keterangan: ket,
                  oleh: s.pemilikId ?? s.peran?.label ?? 'Kantor',
                );
                if (ctx.mounted) Navigator.pop(ctx, true);
              } catch (e) {
                setD(() => err = '$e');
              }
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    ),
  );
  qtyCtrl.dispose();
  ketCtrl.dispose();
  if (ok == true && context.mounted) {
    tampilkanPesan(context, 'Mutasi stok ${item.barang.nama} tersimpan');
  }
  return ok == true;
}

Future<bool> _dialogBatasMin(
  BuildContext context,
  AppState s,
  RingkasanStok item,
) async {
  final ctrl = TextEditingController(text: angka(item.barang.stokMinimum));
  String? err;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setD) => AlertDialog(
        title: Text('Batas Stok Minimum · ${item.barang.nama}'),
        content: TextField(
          controller: ctrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: 'Batas Peringatan (${item.barang.satuan})',
            errorText: err,
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal')),
          FilledButton(
            onPressed: () async {
              final v = double.tryParse(ctrl.text.trim().replaceAll(',', '.'));
              if (v == null || v < 0) {
                setD(() => err = 'Masukkan angka >= 0');
                return;
              }
              try {
                await s.cloudApi.aturStokMinimum(
                  barangId: item.barang.id,
                  stokMinimum: v,
                  oleh: s.pemilikId ?? 'Manajer',
                );
                if (ctx.mounted) Navigator.pop(ctx, true);
              } catch (e) {
                setD(() => err = '$e');
              }
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    ),
  );
  ctrl.dispose();
  return ok == true;
}

Future<bool> _dialogTambahBarang(
  BuildContext context,
  AppState s, {
  String namaAwal = '',
}) async {
  final idSugesti = namaAwal
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
  final idCtrl = TextEditingController(text: idSugesti);
  final namaCtrl = TextEditingController(text: namaAwal);
  final satuanCtrl = TextEditingController(text: 'kg');
  final kgCtrl = TextEditingController(text: '1');
  final hargaCtrl = TextEditingController();
  final minCtrl = TextEditingController(text: '10');
  final awalCtrl = TextEditingController(text: '0');
  var jenis = JenisBarang.pokok;
  String? err;

  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setD) => AlertDialog(
        title: const Text('Tambah Barang Baru'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: idCtrl,
                decoration: const InputDecoration(
                  labelText: 'ID Barang (unik)',
                  hintText: 'Mis. sagu atau beras_merah',
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: namaCtrl,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Nama Barang',
                  hintText: 'Mis. Sagu Basah',
                ),
              ),
              const SizedBox(height: 8),
              SegmentedButton<JenisBarang>(
                segments: const [
                  ButtonSegment(
                      value: JenisBarang.pokok, label: Text('Kebutuhan Pokok')),
                  ButtonSegment(
                      value: JenisBarang.setor, label: Text('Hasil Bumi')),
                ],
                selected: {jenis},
                onSelectionChanged: (sel) => setD(() => jenis = sel.first),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: satuanCtrl,
                      decoration: const InputDecoration(labelText: 'Satuan'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: kgCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration:
                          const InputDecoration(labelText: 'Berat (kg/satuan)'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: hargaCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Harga per Satuan (Rp)',
                  hintText: 'Mis. 25000',
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: awalCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration:
                          const InputDecoration(labelText: 'Stok Awal'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: minCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration:
                          const InputDecoration(labelText: 'Batas Min.'),
                    ),
                  ),
                ],
              ),
              if (err != null) ...[
                const SizedBox(height: 8),
                Text(err!,
                    style: const TextStyle(color: Warna.aksen, fontSize: 12)),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal')),
          FilledButton(
            onPressed: () async {
              final id = idCtrl.text.trim().toLowerCase();
              final nama = namaCtrl.text.trim();
              final sat = satuanCtrl.text.trim();
              final kg = double.tryParse(kgCtrl.text.trim().replaceAll(',', '.'));
              final harga = int.tryParse(hargaCtrl.text.trim());
              final stokAwal =
                  double.tryParse(awalCtrl.text.trim().replaceAll(',', '.')) ?? 0;
              final minStok =
                  double.tryParse(minCtrl.text.trim().replaceAll(',', '.')) ?? 0;
              if (id.length < 2 || nama.length < 2 || sat.isEmpty) {
                setD(() => err = 'ID, nama, dan satuan wajib diisi');
                return;
              }
              if (kg == null || kg <= 0 || harga == null || harga <= 0) {
                setD(() => err = 'Berat dan harga harus lebih dari 0');
                return;
              }
              try {
                final oleh = s.pemilikId ?? s.peran?.label ?? 'Kantor';
                await s.cloudApi.simpanBarang(
                  Barang(
                    id,
                    nama,
                    sat,
                    kg,
                    harga,
                    jenis,
                    stokMinimum: minStok < 0 ? 0 : minStok,
                  ),
                  oleh,
                );
                if (stokAwal > 0) {
                  await s.cloudApi.catatMutasiStok(
                    barangId: id,
                    jenis: JenisMutasiStok.masuk,
                    qty: stokAwal,
                    keterangan: 'Stok awal barang baru',
                    oleh: oleh,
                  );
                }
                await s.segarkanMasterLokal();
                if (ctx.mounted) Navigator.pop(ctx, true);
              } catch (e) {
                setD(() => err = '$e');
              }
            },
            child: const Text('Simpan Barang'),
          ),
        ],
      ),
    ),
  );
  idCtrl.dispose();
  namaCtrl.dispose();
  satuanCtrl.dispose();
  kgCtrl.dispose();
  hargaCtrl.dispose();
  minCtrl.dispose();
  awalCtrl.dispose();
  if (ok == true && context.mounted) {
    tampilkanPesan(context, 'Barang baru berhasil ditambahkan ke katalog & stok');
  }
  return ok == true;
}

void _bukaKartuStok(
  BuildContext context,
  AppState s,
  RingkasanStok item,
) {
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.9,
        builder: (_, scrollCtrl) => FutureBuilder<List<MutasiStok>>(
          future: s.cloudApi.riwayatStok(barangId: item.barang.id, batas: 80),
          builder: (context, snap) {
            if (!snap.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final mutasi = snap.data!;
            return ListView(
              controller: scrollCtrl,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
              children: [
                Text(
                  'Kartu Stok · ${item.barang.nama}',
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w800),
                ),
                Text(
                  'Saldo terkini: ${angka(item.saldo)} ${item.barang.satuan}',
                  style: const TextStyle(fontSize: 12.5, color: Warna.redup),
                ),
                const Divider(height: 18),
                if (mutasi.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Text('Belum ada riwayat mutasi stok.',
                        style: TextStyle(color: Warna.redup)),
                  ),
                for (final m in mutasi)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      switch (m.jenis) {
                        JenisMutasiStok.masuk => Icons.arrow_downward_rounded,
                        JenisMutasiStok.keluar => Icons.arrow_upward_rounded,
                        JenisMutasiStok.penyesuaian => Icons.tune_rounded,
                      },
                      color: switch (m.jenis) {
                        JenisMutasiStok.masuk => Warna.hijau,
                        JenisMutasiStok.keluar => Warna.aksen,
                        JenisMutasiStok.penyesuaian => Warna.utama,
                      },
                    ),
                    title: Text(m.keterangan,
                        style: const TextStyle(fontSize: 13)),
                    subtitle: Text(
                      '${tanggalJam(m.waktu)} · ${m.oleh}',
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    trailing: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '${m.jenis == JenisMutasiStok.masuk ? '+' : (m.jenis == JenisMutasiStok.keluar ? '-' : '=')}${angka(m.qty)}',
                          style: const TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 13),
                        ),
                        Text(
                          'Saldo ${angka(m.saldoSetelah)}',
                          style: const TextStyle(
                              fontSize: 11, color: Warna.redup),
                        ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    ),
  );
}
