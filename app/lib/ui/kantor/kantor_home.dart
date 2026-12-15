import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:papua_core/papua_core.dart';

import '../umum/menu_pengaturan.dart';
import '../umum/widgets.dart';
import 'audit_tab.dart';
import 'bayar_tab.dart';
import 'kirim_tab.dart';
import 'laporan_pdf.dart';
import 'mov_tab.dart';
import 'mutu_tab.dart';
import 'stok_tab.dart';
import 'tarif_tab.dart';

class _TabKantor {
  final IconData ikon;
  final String label;
  final Widget Function() builder;
  const _TabKantor(this.ikon, this.label, this.builder);
}

/// Dashboard kantor koperasi dengan pemisahan wewenang (RBAC / Separation of Duties):
/// * `keuangan` : Pembayaran & Kinerja (read-only) + Ekspor CSV Keuangan
/// * `logistik` : Kiriman & Kinerja (read-only) + Impor Estafet `.plg`
/// * `mutu`     : Kinerja (Stock Opname / Mutu), Audit Trail, & Kiriman
/// * `manajer`  : Akses penuh (Kinerja, Bayar, Kirim, Audit, Tarif/Master/PIN, PDF, Backup)
class KantorHome extends StatefulWidget {
  const KantorHome({super.key});
  @override
  State<KantorHome> createState() => _KantorHomeState();
}

class _KantorHomeState extends State<KantorHome> {
  int _i = 0;
  bool _bukaMaster = false;

  Future<void> _imporEstafetKantor() async {
    final s = AppScope.of(context);
    try {
      final files = await FilePicker.pickFiles(type: FileType.any);
      if (files.isEmpty) return;
      final isi = utf8.decode(await files.first.readAsBytes());
      if (isi.trim().isEmpty) return;
      final res = await s.imporPaketEstafet(isi);
      if (mounted) {
        tampilkanPesan(
          context,
          'Estafet diimpor: ${res.diterima.length} diterima, ${res.duplikat.length} duplikat.',
          galat: res.ditolak.isNotEmpty,
        );
      }
    } catch (e) {
      if (mounted) {
        tampilkanPesan(context, 'Gagal impor paket .plg: $e', galat: true);
      }
    }
  }

  Future<void> _eksporCsvKeuangan() async {
    final s = AppScope.of(context);
    try {
      final csv = await s.cloudApi.eksporCsv(JenisLaporan.pembayaran);
      await Clipboard.setData(ClipboardData(text: csv));
      if (mounted) {
        tampilkanPesan(
          context,
          'CSV Pembayaran (${csv.length} karakter) disalin ke papan klip.',
        );
      }
    } catch (e) {
      if (mounted) {
        tampilkanPesan(context, 'Gagal ekspor CSV: $e', galat: true);
      }
    }
  }

  List<_TabKantor> _daftarTab(Peran peran) => switch (peran) {
        Peran.keuangan => [
            _TabKantor(Icons.payments, 'Bayar', () => const BayarTab()),
            _TabKantor(Icons.insights, 'Kinerja',
                () => const MovTab(bolehEditMutu: false)),
          ],
        Peran.logistik => [
            _TabKantor(Icons.local_shipping, 'Kirim', () => const KirimTab()),
            _TabKantor(Icons.inventory_2, 'Stok', () => const StokTab()),
            _TabKantor(Icons.insights, 'Kinerja',
                () => const MovTab(bolehEditMutu: false)),
          ],
        Peran.mutu => [
            _TabKantor(Icons.insights, 'Kinerja',
                () => const MovTab(bolehEditMutu: true)),
            _TabKantor(Icons.scale_outlined, 'Inspeksi', () => const MutuTab()),
            _TabKantor(Icons.inventory_2, 'Stok', () => const StokTab()),
            _TabKantor(Icons.fact_check, 'Audit', () => const AuditTab()),
            _TabKantor(Icons.local_shipping, 'Kirim', () => const KirimTab()),
          ],
        _ => [
            _TabKantor(Icons.insights, 'Kinerja',
                () => const MovTab(bolehEditMutu: true)),
            _TabKantor(Icons.payments, 'Bayar', () => const BayarTab()),
            _TabKantor(Icons.scale_outlined, 'Inspeksi', () => const MutuTab()),
            _TabKantor(Icons.local_shipping, 'Kirim', () => const KirimTab()),
            _TabKantor(Icons.inventory_2, 'Stok', () => const StokTab()),
            _TabKantor(Icons.fact_check, 'Audit', () => const AuditTab()),
            _TabKantor(Icons.tune_rounded, 'Master',
                () => TarifTab(awalMaster: _bukaMaster)),
          ],
      };

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final peran = s.peran ?? Peran.manajer;
    final tabs = _daftarTab(peran);
    final idx = _i.clamp(0, tabs.length - 1);
    final lebar = MediaQuery.sizeOf(context).width >= 840;
    final isi = tabs[idx].builder();

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(peran.label,
                style:
                    const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            if (s.pemilikId != null)
              Text(
                s.pemilikId!,
                style: const TextStyle(fontSize: 11.5, color: Colors.white70),
              ),
          ],
        ),
        actions: [
          if (peran == Peran.manajer)
            IconButton(
              tooltip: 'Cetak / Bagikan Laporan Rekap PDF',
              icon: const Icon(Icons.picture_as_pdf_rounded),
              onPressed: () => cetakAtauBagikanLaporanPdf(context),
            ),
          if (peran == Peran.keuangan)
            IconButton(
              tooltip: 'Salin Ekspor CSV Keuangan',
              icon: const Icon(Icons.download_rounded),
              onPressed: _eksporCsvKeuangan,
            ),
          if (peran == Peran.manajer || peran == Peran.logistik)
            IconButton(
              tooltip: 'Impor Paket Estafet (.plg)',
              icon: const Icon(Icons.file_open_rounded),
              onPressed: _imporEstafetKantor,
            ),
          if (peran == Peran.manajer)
            IconButton(
              tooltip: 'Master Data & PIN Perangkat',
              icon: const Icon(Icons.storage_rounded),
              onPressed: () => setState(() {
                _i = tabs.length - 1;
                _bukaMaster = true;
              }),
            ),
          const Center(child: ServerStatusBadge(terang: true)),
          const TombolPengaturan(terang: true),
        ],
      ),
      body: Column(children: [
        Expanded(
          child: lebar
              ? Row(children: [
                  NavigationRail(
                    selectedIndex: idx,
                    labelType: NavigationRailLabelType.all,
                    onDestinationSelected: (i) => setState(() {
                      _i = i;
                      if (i != tabs.length - 1) _bukaMaster = false;
                    }),
                    destinations: [
                      for (final t in tabs)
                        NavigationRailDestination(
                            icon: Icon(t.ikon), label: Text(t.label)),
                    ],
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(child: isi),
                ])
              : isi,
        ),
      ]),
      bottomNavigationBar: lebar
          ? null
          : NavigationBar(
              selectedIndex: idx,
              onDestinationSelected: (i) => setState(() {
                _i = i;
                if (i != tabs.length - 1) _bukaMaster = false;
              }),
              destinations: [
                for (final t in tabs)
                  NavigationDestination(icon: Icon(t.ikon), label: t.label),
              ],
            ),
    );
  }
}

/// Memuat data dari cloud/server lokal dengan auto-refresh bila pengaturan
/// (URL server / hari simulasi / sesi token) berubah.
class Pemuat<T> extends StatefulWidget {
  final Future<T> Function() muat;
  final Widget Function(BuildContext, T, VoidCallback muatUlang) builder;
  const Pemuat({super.key, required this.muat, required this.builder});

  @override
  State<Pemuat<T>> createState() => _PemuatState<T>();
}

class _PemuatState<T> extends State<Pemuat<T>> {
  Future<T>? _f;
  String? _kunciSegar;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final s = AppScope.of(context);
    final k =
        '${s.mode.name}|${s.url}|${s.offsetHari}|${s.tokenSesi ?? ''}|${s.peran?.name ?? ''}';
    if (_f == null || _kunciSegar != k) {
      _kunciSegar = k;
      _f = widget.muat();
    }
  }

  void _ulang() {
    if (mounted) setState(() => _f = widget.muat());
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
        future: _f,
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.cloud_off_rounded,
                      size: 48, color: Warna.aksen),
                  const SizedBox(height: 8),
                  Text('${snap.error}', textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  FilledButton(
                      onPressed: _ulang, child: const Text('Coba lagi')),
                ]),
              ),
            );
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          return RefreshIndicator(
            onRefresh: () async => _ulang(),
            child: widget.builder(context, snap.data as T, _ulang),
          );
        },
      );
}

class Judul extends StatelessWidget {
  final String teks;
  const Judul(this.teks, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
        child: Text(teks,
            style: const TextStyle(
                fontSize: 16, fontWeight: FontWeight.w800, color: Warna.tinta)),
      );
}
