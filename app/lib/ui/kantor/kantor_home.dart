import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../umum/menu_pengaturan.dart';
import '../umum/widgets.dart';
import 'audit_tab.dart';
import 'bayar_tab.dart';
import 'kirim_tab.dart';
import 'laporan_pdf.dart';
import 'mov_tab.dart';
import 'tarif_tab.dart';

/// Dashboard kantor koperasi (logistik, keuangan, mutu, pengurus, master data & PIN).
class KantorHome extends StatefulWidget {
  const KantorHome({super.key});
  @override
  State<KantorHome> createState() => _KantorHomeState();
}

class _KantorHomeState extends State<KantorHome> {
  int _i = 0;
  bool _bukaMaster = false;

  static const _tab = [
    (Icons.insights, 'MOV'),
    (Icons.payments, 'Bayar'),
    (Icons.local_shipping, 'Kirim'),
    (Icons.fact_check, 'Audit'),
    (Icons.tune_rounded, 'Master'),
  ];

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

  @override
  Widget build(BuildContext context) {
    final lebar = MediaQuery.sizeOf(context).width >= 840;
    final isi = switch (_i) {
      0 => const MovTab(),
      1 => const BayarTab(),
      2 => const KirimTab(),
      3 => const AuditTab(),
      _ => TarifTab(awalMaster: _bukaMaster),
    };
    return Scaffold(
      appBar: AppBar(
        title: const Text('Kantor Koperasi'),
        actions: [
          IconButton(
            tooltip: 'Cetak / Bagikan Laporan Rekap PDF',
            icon: const Icon(Icons.picture_as_pdf_rounded),
            onPressed: () => cetakAtauBagikanLaporanPdf(context),
          ),
          IconButton(
            tooltip: 'Impor Paket Estafet (.plg)',
            icon: const Icon(Icons.file_open_rounded),
            onPressed: _imporEstafetKantor,
          ),
          IconButton(
            tooltip: 'Master Data & PIN Perangkat',
            icon: const Icon(Icons.storage_rounded),
            onPressed: () => setState(() {
              _i = 4;
              _bukaMaster = true;
            }),
          ),
          const Center(child: ServerStatusBadge(terang: true)),
          const SizedBox(width: 4),
          const TombolPengaturan(terang: true),
        ],
      ),
      body: Column(children: [
        Expanded(
          child: lebar
              ? Row(children: [
                  NavigationRail(
                    selectedIndex: _i,
                    labelType: NavigationRailLabelType.all,
                    onDestinationSelected: (i) => setState(() {
                      _i = i;
                      if (i != 4) _bukaMaster = false;
                    }),
                    destinations: [
                      for (final (ikon, label) in _tab)
                        NavigationRailDestination(
                            icon: Icon(ikon), label: Text(label)),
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
              selectedIndex: _i,
              onDestinationSelected: (i) => setState(() {
                _i = i;
                if (i != 4) _bukaMaster = false;
              }),
              destinations: [
                for (final (ikon, label) in _tab)
                  NavigationDestination(icon: Icon(ikon), label: label),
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
    final k = '${s.mode.name}|${s.url}|${s.offsetHari}|${s.tokenSesi ?? ''}';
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
