import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:papua_core/papua_core.dart';

import '../../state/app_state.dart';
import '../umum/widgets.dart';
import 'kantor_home.dart';

enum _KategoriMaster { kampung, barang, agen, toko, staf, data }

/// Manajemen Master Data (termasuk status aktif/non-aktif), PIN Perangkat,
/// Ekspor Laporan CSV, serta Backup & Restore Database langsung dari layar Kantor.
class MasterTab extends StatefulWidget {
  const MasterTab({super.key});

  @override
  State<MasterTab> createState() => _MasterTabState();
}

class _MasterTabState extends State<MasterTab> {
  _KategoriMaster _kategori = _KategoriMaster.kampung;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Pemuat<(MasterData, StatusAuth)>(
      muat: () async => (
        await s.cloudApi.master(),
        await s.cloudApi.statusAuth(),
      ),
      builder: (context, data, ulang) {
        final (m, auth) = data;

        Future<void> muatSemua() async {
          await s.segarkanMasterLokal();
          ulang();
        }

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            NokenPatternHeader(
              borderRadius: BorderRadius.circular(radiusKartu),
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Manajemen Master, PIN & Data',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${m.kampungAktif.length}/${m.kampung.length} kampung · '
                      '${m.barangAktif.length}/${m.barang.length} barang · '
                      '${m.agenAktif.length}/${m.agen.length} agen · '
                      '${m.tokoAktif.length}/${m.toko.length} toko aktif',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.88),
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SegmentedButton<_KategoriMaster>(
                segments: const [
                  ButtonSegment(
                    value: _KategoriMaster.kampung,
                    label: Text('Kampung'),
                    icon: Icon(Icons.location_on_rounded),
                  ),
                  ButtonSegment(
                    value: _KategoriMaster.barang,
                    label: Text('Barang'),
                    icon: Icon(Icons.inventory_2_rounded),
                  ),
                  ButtonSegment(
                    value: _KategoriMaster.agen,
                    label: Text('Agen'),
                    icon: Icon(Icons.badge_rounded),
                  ),
                  ButtonSegment(
                    value: _KategoriMaster.toko,
                    label: Text('Toko'),
                    icon: Icon(Icons.storefront_rounded),
                  ),
                  ButtonSegment(
                    value: _KategoriMaster.staf,
                    label: Text('Staf Kantor'),
                    icon: Icon(Icons.admin_panel_settings_rounded),
                  ),
                  ButtonSegment(
                    value: _KategoriMaster.data,
                    label: Text('Ekspor & Backup'),
                    icon: Icon(Icons.cloud_download_rounded),
                  ),
                ],
                selected: {_kategori},
                onSelectionChanged: (v) => setState(() => _kategori = v.first),
              ),
            ),
            const SizedBox(height: 14),
            switch (_kategori) {
              _KategoriMaster.kampung =>
                _buildKampung(context, s, m, muatSemua),
              _KategoriMaster.barang => _buildBarang(context, s, m, muatSemua),
              _KategoriMaster.agen =>
                _buildAgen(context, s, m, auth, muatSemua),
              _KategoriMaster.toko =>
                _buildToko(context, s, m, auth, muatSemua),
              _KategoriMaster.staf => _buildStafKantor(context, s, auth, muatSemua),
              _KategoriMaster.data => _buildDataBackup(context, s, muatSemua),
            },
          ],
        );
      },
    );
  }

  Widget _buildKampung(
    BuildContext context,
    AppState s,
    MasterData m,
    Future<void> Function() ulang,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          onPressed: () async {
            final ok = await showDialog<bool>(
              context: context,
              builder: (_) => AppScope(state: s, child: const _FormKampung()),
            );
            if (ok == true) await ulang();
          },
          icon: const Icon(Icons.add_location_alt_rounded),
          label: const Text('Tambah Kampung / Zona'),
        ),
        const SizedBox(height: 10),
        for (final k in m.kampung)
          Opacity(
            opacity: k.aktif ? 1.0 : 0.62,
            child: Card(
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor:
                      k.aktif ? Warna.utamaMuda : Warna.garis,
                  foregroundColor: k.aktif ? Warna.utama : Warna.redup,
                  child: Text('Z${k.zona}',
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
                title: Row(children: [
                  Expanded(child: Text('${k.nama} (${k.id})')),
                  if (!k.aktif) const Lencana('Non-Aktif', warna: Warna.aksen),
                ]),
                subtitle: Text('Distrik ${k.distrik} · Zona tarif ${k.zona}'),
                trailing: const Icon(Icons.edit_rounded, color: Warna.utama),
                onTap: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (_) =>
                        AppScope(state: s, child: _FormKampung(awal: k)),
                  );
                  if (ok == true) await ulang();
                },
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildBarang(
    BuildContext context,
    AppState s,
    MasterData m,
    Future<void> Function() ulang,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          onPressed: () async {
            final ok = await showDialog<bool>(
              context: context,
              builder: (_) => AppScope(state: s, child: const _FormBarang()),
            );
            if (ok == true) await ulang();
          },
          icon: const Icon(Icons.add_box_rounded),
          label: const Text('Tambah Barang & Harga'),
        ),
        const SizedBox(height: 10),
        for (final b in m.barang)
          Opacity(
            opacity: b.aktif ? 1.0 : 0.62,
            child: Card(
              child: ListTile(
                leading: IkonBarang(b.id),
                title: Row(children: [
                  Expanded(child: Text('${b.nama} (${b.id})')),
                  if (!b.aktif) const Lencana('Non-Aktif', warna: Warna.aksen),
                ]),
                subtitle: Text(
                  '${b.jenis == JenisBarang.setor ? 'Hasil bumi (setor)' : 'Kebutuhan pokok (kirim)'} · '
                  '${angka(b.kgPerSatuan)} kg/${b.satuan}',
                ),
                trailing: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(rupiah(b.harga),
                        style: const TextStyle(
                            fontWeight: FontWeight.w800, color: Warna.utama)),
                    Text('/${b.satuan}',
                        style:
                            const TextStyle(fontSize: 11, color: Warna.redup)),
                  ],
                ),
                onTap: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (_) =>
                        AppScope(state: s, child: _FormBarang(awal: b)),
                  );
                  if (ok == true) await ulang();
                },
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildAgen(
    BuildContext context,
    AppState s,
    MasterData m,
    StatusAuth auth,
    Future<void> Function() ulang,
  ) {
    Future<void> ubahStatus(Agen a) async {
      final nonaktif = a.aktif;
      final ya = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(nonaktif ? 'Nonaktifkan ${a.nama}?' : 'Aktifkan ${a.nama}?'),
          content: Text(
            nonaktif
                ? 'Sesi HP agen ${a.id} akan segera dicabut dan tidak bisa login/sinkron. '
                    'Semua riwayat transaksi sebelumnya tetap aman.'
                : 'Agen ${a.id} akan kembali diizinkan login dan mencatat transaksi.',
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Batal')),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(nonaktif ? 'Nonaktifkan' : 'Aktifkan'),
            ),
          ],
        ),
      );
      if (ya != true) return;
      try {
        await s.cloudApi
            .simpanAgen(a.copyWith(aktif: !a.aktif), 'Admin Kantor');
        if (context.mounted) {
          tampilkanPesan(
            context,
            nonaktif
                ? 'Agen ${a.id} dinonaktifkan & sesi dicabut'
                : 'Agen ${a.id} diaktifkan kembali',
          );
        }
        await ulang();
      } catch (e) {
        if (context.mounted) tampilkanPesan(context, '$e', galat: true);
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          onPressed: m.kampung.isEmpty
              ? null
              : () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (_) =>
                        AppScope(state: s, child: _FormAgen(kampung: m.kampung)),
                  );
                  if (ok == true) await ulang();
                },
          icon: const Icon(Icons.person_add_alt_1_rounded),
          label: const Text('Tambah Agen Distribusi'),
        ),
        const SizedBox(height: 10),
        for (final a in m.agen)
          Opacity(
            opacity: a.aktif ? 1.0 : 0.68,
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: a.aktif ? Warna.utamaMuda : Warna.garis,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(Icons.badge_rounded,
                            color: a.aktif ? Warna.utama : Warna.redup),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${a.nama} (${a.id})',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 15.5)),
                            Text(
                              'Wilayah: ${a.kampungIds.map((id) => m.kampungById[id]?.nama ?? id).join(', ')}',
                              style: const TextStyle(
                                  fontSize: 13, color: Warna.redup),
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          if (!a.aktif)
                            const Lencana('Non-Aktif', warna: Warna.aksen)
                          else
                            Lencana(
                              auth.punyaPin(Peran.agen, a.id)
                                  ? 'PIN Aktif'
                                  : 'Belum ada PIN',
                              warna: auth.punyaPin(Peran.agen, a.id)
                                  ? Warna.hijau
                                  : Warna.kuning,
                            ),
                        ],
                      ),
                    ]),
                    const SizedBox(height: 12),
                    Row(children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final ok = await showDialog<bool>(
                              context: context,
                              builder: (_) => AppScope(
                                state: s,
                                child: _FormAgen(kampung: m.kampung, awal: a),
                              ),
                            );
                            if (ok == true) await ulang();
                          },
                          icon: const Icon(Icons.edit_rounded, size: 18),
                          label: const Text('Ubah'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => ubahStatus(a),
                          icon: Icon(
                            a.aktif
                                ? Icons.block_rounded
                                : Icons.check_circle_outline_rounded,
                            size: 18,
                            color: a.aktif ? Warna.aksen : Warna.hijau,
                          ),
                          label: Text(a.aktif ? 'Nonaktif' : 'Aktifkan'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () async {
                            final ok = await showDialog<bool>(
                              context: context,
                              builder: (_) => AppScope(
                                state: s,
                                child: _DialogAturPin(
                                  peran: Peran.agen,
                                  pemilikId: a.id,
                                  nama: a.nama,
                                ),
                              ),
                            );
                            if (ok == true) await ulang();
                          },
                          icon: const Icon(Icons.pin_rounded, size: 18),
                          label: const Text('PIN'),
                        ),
                      ),
                    ]),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildToko(
    BuildContext context,
    AppState s,
    MasterData m,
    StatusAuth auth,
    Future<void> Function() ulang,
  ) {
    Future<void> ubahStatus(Toko t) async {
      final nonaktif = t.aktif;
      final ya = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(nonaktif ? 'Nonaktifkan ${t.nama}?' : 'Aktifkan ${t.nama}?'),
          content: Text(
            nonaktif
                ? 'Sesi HP toko ${t.id} akan segera dicabut dan toko disembunyikan dari pilihan kiriman baru. '
                    'Riwayat kiriman lama tetap aman.'
                : 'Toko ${t.id} akan kembali aktif menerima kiriman.',
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Batal')),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(nonaktif ? 'Nonaktifkan' : 'Aktifkan'),
            ),
          ],
        ),
      );
      if (ya != true) return;
      try {
        await s.cloudApi
            .simpanToko(t.copyWith(aktif: !t.aktif), 'Admin Kantor');
        if (context.mounted) {
          tampilkanPesan(
            context,
            nonaktif
                ? 'Toko ${t.id} dinonaktifkan & sesi dicabut'
                : 'Toko ${t.id} diaktifkan kembali',
          );
        }
        await ulang();
      } catch (e) {
        if (context.mounted) tampilkanPesan(context, '$e', galat: true);
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          onPressed: m.kampung.isEmpty
              ? null
              : () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (_) =>
                        AppScope(state: s, child: _FormToko(kampung: m.kampung)),
                  );
                  if (ok == true) await ulang();
                },
          icon: const Icon(Icons.add_business_rounded),
          label: const Text('Tambah Toko Kampung'),
        ),
        const SizedBox(height: 10),
        for (final t in m.toko)
          Opacity(
            opacity: t.aktif ? 1.0 : 0.68,
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: t.aktif ? Warna.hijauMuda : Warna.garis,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(Icons.storefront_rounded,
                            color: t.aktif ? Warna.hijau : Warna.redup),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${t.nama} (${t.id})',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 15.5)),
                            Text(
                              'Kampung: ${m.kampungById[t.kampungId]?.nama ?? t.kampungId}',
                              style: const TextStyle(
                                  fontSize: 13, color: Warna.redup),
                            ),
                          ],
                        ),
                      ),
                      if (!t.aktif)
                        const Lencana('Non-Aktif', warna: Warna.aksen)
                      else
                        Lencana(
                          auth.punyaPin(Peran.toko, t.id)
                              ? 'PIN Aktif'
                              : 'Belum ada PIN',
                          warna: auth.punyaPin(Peran.toko, t.id)
                              ? Warna.hijau
                              : Warna.kuning,
                        ),
                    ]),
                    const SizedBox(height: 12),
                    Row(children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final ok = await showDialog<bool>(
                              context: context,
                              builder: (_) => AppScope(
                                state: s,
                                child: _FormToko(kampung: m.kampung, awal: t),
                              ),
                            );
                            if (ok == true) await ulang();
                          },
                          icon: const Icon(Icons.edit_rounded, size: 18),
                          label: const Text('Ubah'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => ubahStatus(t),
                          icon: Icon(
                            t.aktif
                                ? Icons.block_rounded
                                : Icons.check_circle_outline_rounded,
                            size: 18,
                            color: t.aktif ? Warna.aksen : Warna.hijau,
                          ),
                          label: Text(t.aktif ? 'Nonaktif' : 'Aktifkan'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () async {
                            final ok = await showDialog<bool>(
                              context: context,
                              builder: (_) => AppScope(
                                state: s,
                                child: _DialogAturPin(
                                  peran: Peran.toko,
                                  pemilikId: t.id,
                                  nama: t.nama,
                                ),
                              ),
                            );
                            if (ok == true) await ulang();
                          },
                          icon: const Icon(Icons.pin_rounded, size: 18),
                          label: const Text('PIN'),
                        ),
                      ),
                    ]),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildStafKantor(
    BuildContext context,
    AppState s,
    StatusAuth auth,
    Future<void> Function() ulang,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.only(bottom: 10),
          child: Text(
            'Kelola PIN untuk 4 peran operasional kantor (Separation of Duties). '
            'Mengganti PIN otomatis mencabut sesi perangkat lama akun terkait.',
            style: TextStyle(fontSize: 12.5, color: Warna.redup),
          ),
        ),
        for (final (peran, id, ket) in daftarAkunKantorDefault)
          Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: Warna.utamaMuda,
                foregroundColor: Warna.utama,
                child: Icon(
                  switch (peran) {
                    Peran.keuangan => Icons.payments_rounded,
                    Peran.logistik => Icons.local_shipping_rounded,
                    Peran.mutu => Icons.fact_check_rounded,
                    _ => Icons.admin_panel_settings_rounded,
                  },
                  size: 20,
                ),
              ),
              title: Text('$id · ${peran.label}',
                  style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(ket, style: const TextStyle(fontSize: 12)),
                  const SizedBox(height: 4),
                  Lencana(
                    auth.punyaPin(peran, id) ? 'PIN Aktif' : 'PIN Belum Diatur',
                    warna: auth.punyaPin(peran, id) ? Warna.hijau : Warna.kuning,
                  ),
                ],
              ),
              trailing: FilledButton.icon(
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (_) => AppScope(
                      state: s,
                      child: _DialogAturPin(
                        peran: peran,
                        pemilikId: id,
                        nama: '${peran.label} ($id)',
                      ),
                    ),
                  );
                  if (ok == true) await ulang();
                },
                icon: const Icon(Icons.pin_rounded, size: 17),
                label: const Text('Atur PIN'),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildDataBackup(
    BuildContext context,
    AppState s,
    Future<void> Function() ulang,
  ) {
    Future<void> ekspor(JenisLaporan jenis, String judul) async {
      try {
        final csv = await s.cloudApi.eksporCsv(jenis);
        if (!context.mounted) return;
        await showDialog<void>(
          context: context,
          builder: (_) => _DialogPratinjauCsv(judul: judul, csv: csv),
        );
      } catch (e) {
        if (context.mounted) tampilkanPesan(context, '$e', galat: true);
      }
    }

    Future<void> buatBackup() async {
      try {
        final snap = await s.cloudApi.buatBackup('Admin Kantor');
        if (!context.mounted) return;
        await showDialog<void>(
          context: context,
          builder: (_) => _DialogBackupJson(snapshot: snap),
        );
      } catch (e) {
        if (context.mounted) tampilkanPesan(context, '$e', galat: true);
      }
    }

    Future<void> pulihkan() async {
      final ok = await showDialog<bool>(
        context: context,
        builder: (_) => AppScope(state: s, child: const _DialogRestoreBackup()),
      );
      if (ok == true) await ulang();
    }

    Widget itemEkspor(
      IconData ikon,
      String judul,
      String sub,
      JenisLaporan jenis,
    ) =>
        ListTile(
          leading: CircleAvatar(
            backgroundColor: Warna.utamaMuda,
            foregroundColor: Warna.honai,
            child: Icon(ikon, size: 20),
          ),
          title: Text(judul, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(sub),
          trailing: const Icon(Icons.file_download_outlined, color: Warna.honai),
          onTap: () => ekspor(jenis, judul),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Seksi('Ekspor Laporan Operasional (CSV)'),
        Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: Column(children: [
            itemEkspor(
              Icons.receipt_long_rounded,
              'Laporan Transaksi (Setor & Kirim)',
              'Lengkap dengan berat kg, tarif, dan status bayar',
              JenisLaporan.transaksi,
            ),
            const Divider(indent: 68),
            itemEkspor(
              Icons.payments_rounded,
              'Laporan Batch Pembayaran Warga',
              'Rekap persetujuan dan pencairan harian',
              JenisLaporan.pembayaran,
            ),
            const Divider(indent: 68),
            itemEkspor(
              Icons.insights_rounded,
              'Laporan Indikator MOV & Pendukung',
              'Baseline, target pilot, target MOV, dan capaian',
              JenisLaporan.mov,
            ),
            const Divider(indent: 68),
            itemEkspor(
              Icons.history_edu_rounded,
              'Laporan Audit Trail (hingga 1.000 baris)',
              'Catatan sinkron, PIN, perubahan tarif & master',
              JenisLaporan.audit,
            ),
          ]),
        ),
        const Seksi('Backup & Pemulihan Server (cloud.json)'),
        Kotak(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Snapshot JSON dilindungi checksum SHA-256 dan tidak menyimpan token sesi aktif. '
                'Sebelum pemulihan, server otomatis membuat salinan cadangan pra-restore di disk laptop.',
                style: TextStyle(fontSize: 13, color: Warna.redup),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: buatBackup,
                icon: const Icon(Icons.backup_rounded),
                label: const Text('Buat & Salin Backup JSON'),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: pulihkan,
                icon: const Icon(Icons.restore_rounded, color: Warna.aksen),
                label: const Text('Pulihkan Database dari Backup JSON'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ============================================================ DIALOG CSV & BACKUP

class _DialogPratinjauCsv extends StatelessWidget {
  final String judul;
  final String csv;
  const _DialogPratinjauCsv({required this.judul, required this.csv});

  @override
  Widget build(BuildContext context) {
    final baris = csv.trim().split('\n');
    final pratinjau = baris.take(12).join('\n');
    final jumlahData = baris.length <= 1 ? 0 : baris.length - 1;
    return AlertDialog(
      title: Text(judul),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Kotak(
                warna: Warna.hijauMuda,
                garis: Warna.hijau,
                padding: const EdgeInsets.all(10),
                child: Text(
                  '$jumlahData baris data siap disalin (format CSV aman untuk Excel/LibreOffice).',
                  style: const TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Warna.latar,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Warna.garis),
                ),
                child: SelectableText(
                  pratinjau,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Tutup'),
        ),
        FilledButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: csv));
            if (context.mounted) {
              Navigator.pop(context);
              tampilkanPesan(context, 'CSV ($jumlahData baris) disalin ke clipboard');
            }
          },
          icon: const Icon(Icons.copy_rounded),
          label: const Text('Salin CSV'),
        ),
      ],
    );
  }
}

class _DialogBackupJson extends StatelessWidget {
  final BackupSnapshot snapshot;
  const _DialogBackupJson({required this.snapshot});

  @override
  Widget build(BuildContext context) {
    final r = snapshot.ringkasan;
    final teks = jsonEncode(snapshot.toJson());
    return AlertDialog(
      title: const Text('Backup Database Siap'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Kotak(
              warna: Warna.hijauMuda,
              garis: Warna.hijau,
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Dibuat: ${tanggalJam(snapshot.dibuatPada)}',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${r.kampung} kampung · ${r.barang} barang · ${r.agen} agen · ${r.toko} toko\n'
                    '${r.warga} warga · ${r.transaksi} transaksi · ${r.batch} batch bayar',
                    style: const TextStyle(fontSize: 12.5),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'SHA-256: ${snapshot.checksumSha256.substring(0, 16)}...',
                    style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11.5,
                        color: Warna.hijau),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Ukuran: ${(teks.length / 1024).toStringAsFixed(1)} KB. '
              'Salin lalu simpan ke file .json di penyimpanan aman atau Google Drive/flashdisk.',
              style: const TextStyle(fontSize: 12.5, color: Warna.redup),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Tutup'),
        ),
        FilledButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: teks));
            if (context.mounted) {
              Navigator.pop(context);
              tampilkanPesan(context, 'Backup JSON disalin ke clipboard');
            }
          },
          icon: const Icon(Icons.copy_rounded),
          label: const Text('Salin Backup JSON'),
        ),
      ],
    );
  }
}

class _DialogRestoreBackup extends StatefulWidget {
  const _DialogRestoreBackup();
  @override
  State<_DialogRestoreBackup> createState() => _DialogRestoreBackupState();
}

class _DialogRestoreBackupState extends State<_DialogRestoreBackup> {
  final _isi = TextEditingController();
  bool _loading = false;
  String? _galat;

  @override
  void dispose() {
    _isi.dispose();
    super.dispose();
  }

  Future<void> _tempelClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data?.text != null && mounted) {
      setState(() {
        _isi.text = data!.text!;
        _galat = null;
      });
    }
  }

  Future<void> _pulihkan() async {
    final s = AppScope.of(context);
    final mentah = _isi.text.trim();
    if (mentah.isEmpty) {
      setState(() => _galat = 'Tempel teks JSON backup terlebih dahulu');
      return;
    }
    BackupSnapshot snap;
    try {
      final decoded = jsonDecode(mentah);
      if (decoded is! Map) {
        throw const FormatException('JSON backup harus berupa objek');
      }
      snap = BackupSnapshot.fromJson(decoded.cast<String, Object?>());
      if (!snap.checksumValid) {
        throw const FormatException(
            'Checksum SHA-256 tidak cocok (berkas rusak atau diubah)');
      }
    } catch (e) {
      setState(() => _galat = 'Berkas backup tidak valid: $e');
      return;
    }

    setState(() {
      _loading = true;
      _galat = null;
    });
    try {
      final r = await s.cloudApi.pulihkanBackup(
        snap,
        'Admin Kantor',
        pertahankanTokenSesi: s.tokenSesi,
      );
      if (mounted) {
        tampilkanPesan(
          context,
          'Database dipulihkan (${r.transaksi} transaksi, ${r.warga} warga)',
        );
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _galat = '$e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Pulihkan Database'),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Kotak(
                warna: Warna.kuningMuda,
                garis: Warna.kuning,
                padding: EdgeInsets.all(10),
                child: Text(
                  'Perhatian: data server saat ini akan diganti dengan isi snapshot. '
                  'Server otomatis menyimpan cadangan pra-restore sebelum menimpa.',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _loading ? null : _tempelClipboard,
                icon: const Icon(Icons.paste_rounded),
                label: const Text('Tempel dari Clipboard'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _isi,
                maxLines: 6,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 11.5),
                decoration: const InputDecoration(
                  labelText: 'JSON Backup Snapshot',
                  hintText: '{"versiSkema":1,"checksumSha256":"...","data":{...}}',
                ),
              ),
              if (_galat != null) ...[
                const SizedBox(height: 8),
                Text(
                  _galat!,
                  style: const TextStyle(
                      color: Warna.aksen,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _loading ? null : () => Navigator.pop(context, false),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _loading ? null : _pulihkan,
          child: Text(_loading ? 'Memulihkan...' : 'Pulihkan Sekarang'),
        ),
      ],
    );
  }
}

// ============================================================ FORM KAMPUNG

class _FormKampung extends StatefulWidget {
  final Kampung? awal;
  const _FormKampung({this.awal});
  @override
  State<_FormKampung> createState() => _FormKampungState();
}

class _FormKampungState extends State<_FormKampung> {
  late final _id = TextEditingController(text: widget.awal?.id ?? '');
  late final _nama = TextEditingController(text: widget.awal?.nama ?? '');
  late final _distrik = TextEditingController(text: widget.awal?.distrik ?? '');
  late int _zona = widget.awal?.zona ?? 1;
  late bool _aktif = widget.awal?.aktif ?? true;
  bool _loading = false;

  @override
  void dispose() {
    _id.dispose();
    _nama.dispose();
    _distrik.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final edit = widget.awal != null;
    return AlertDialog(
      title: Text(edit ? 'Ubah Kampung' : 'Tambah Kampung'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: _id,
            enabled: !edit,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
                labelText: 'ID Kampung', hintText: 'Mis. K07'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _nama,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Nama Kampung'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _distrik,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Distrik'),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<int>(
            initialValue: _zona,
            decoration: const InputDecoration(labelText: 'Zona Tarif (1-3)'),
            items: const [
              DropdownMenuItem(value: 1, child: Text('Zona 1 (dekat hub)')),
              DropdownMenuItem(value: 2, child: Text('Zona 2 (menengah)')),
              DropdownMenuItem(value: 3, child: Text('Zona 3 (terjauh)')),
            ],
            onChanged: (v) => setState(() => _zona = v ?? 1),
          ),
          if (edit) ...[
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Kampung aktif'),
              subtitle: const Text('Nonaktifkan jika rute sedang ditutup'),
              value: _aktif,
              onChanged: (v) => setState(() => _aktif = v),
            ),
          ],
        ]),
      ),
      actions: [
        TextButton(
          onPressed: _loading ? null : () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _loading
              ? null
              : () async {
                  setState(() => _loading = true);
                  try {
                    await s.cloudApi.simpanKampung(
                      Kampung(
                        _id.text.trim(),
                        _nama.text.trim(),
                        _distrik.text.trim(),
                        _zona,
                        aktif: _aktif,
                      ),
                      'Admin Kantor',
                    );
                    if (context.mounted) {
                      tampilkanPesan(context, 'Data kampung tersimpan');
                      Navigator.pop(context, true);
                    }
                  } catch (e) {
                    if (context.mounted) {
                      setState(() => _loading = false);
                      tampilkanPesan(context, '$e', galat: true);
                    }
                  }
                },
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}

// ============================================================ FORM BARANG

class _FormBarang extends StatefulWidget {
  final Barang? awal;
  const _FormBarang({this.awal});
  @override
  State<_FormBarang> createState() => _FormBarangState();
}

class _FormBarangState extends State<_FormBarang> {
  late final _id = TextEditingController(text: widget.awal?.id ?? '');
  late final _nama = TextEditingController(text: widget.awal?.nama ?? '');
  late final _satuan = TextEditingController(text: widget.awal?.satuan ?? 'kg');
  late final _kg =
      TextEditingController(text: '${widget.awal?.kgPerSatuan ?? 1}');
  late final _harga =
      TextEditingController(text: '${widget.awal?.harga ?? ''}');
  late JenisBarang _jenis = widget.awal?.jenis ?? JenisBarang.setor;
  late bool _aktif = widget.awal?.aktif ?? true;
  bool _loading = false;

  @override
  void dispose() {
    _id.dispose();
    _nama.dispose();
    _satuan.dispose();
    _kg.dispose();
    _harga.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final edit = widget.awal != null;
    return AlertDialog(
      title: Text(edit ? 'Ubah Barang & Harga' : 'Tambah Barang'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: _id,
            enabled: !edit,
            decoration: const InputDecoration(
                labelText: 'ID Barang', hintText: 'Mis. madu'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _nama,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Nama Barang'),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<JenisBarang>(
            initialValue: _jenis,
            decoration: const InputDecoration(labelText: 'Kategori'),
            items: const [
              DropdownMenuItem(
                  value: JenisBarang.setor,
                  child: Text('Setor (Hasil Bumi Warga)')),
              DropdownMenuItem(
                  value: JenisBarang.pokok,
                  child: Text('Pokok (Kirim ke Toko)')),
            ],
            onChanged: (v) => setState(() => _jenis = v ?? JenisBarang.setor),
          ),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _satuan,
                decoration: const InputDecoration(labelText: 'Satuan'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _kg,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Berat (kg)'),
              ),
            ),
          ]),
          const SizedBox(height: 10),
          TextField(
            controller: _harga,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Harga per satuan (Rp)'),
          ),
          if (edit) ...[
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Barang aktif'),
              subtitle: const Text(
                  'Barang non-aktif disembunyikan dari form transaksi baru'),
              value: _aktif,
              onChanged: (v) => setState(() => _aktif = v),
            ),
          ],
        ]),
      ),
      actions: [
        TextButton(
          onPressed: _loading ? null : () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _loading
              ? null
              : () async {
                  final kg =
                      double.tryParse(_kg.text.replaceAll(',', '.').trim()) ??
                          -1;
                  final harga =
                      int.tryParse(_harga.text.replaceAll('.', '').trim()) ??
                          -1;
                  setState(() => _loading = true);
                  try {
                    await s.cloudApi.simpanBarang(
                      Barang(
                        _id.text.trim(),
                        _nama.text.trim(),
                        _satuan.text.trim(),
                        kg,
                        harga,
                        _jenis,
                        aktif: _aktif,
                      ),
                      'Admin Kantor',
                    );
                    if (context.mounted) {
                      tampilkanPesan(context, 'Data barang tersimpan');
                      Navigator.pop(context, true);
                    }
                  } catch (e) {
                    if (context.mounted) {
                      setState(() => _loading = false);
                      tampilkanPesan(context, '$e', galat: true);
                    }
                  }
                },
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}

// ============================================================ FORM AGEN

class _FormAgen extends StatefulWidget {
  final List<Kampung> kampung;
  final Agen? awal;
  const _FormAgen({required this.kampung, this.awal});
  @override
  State<_FormAgen> createState() => _FormAgenState();
}

class _FormAgenState extends State<_FormAgen> {
  late final _id = TextEditingController(text: widget.awal?.id ?? '');
  late final _nama = TextEditingController(text: widget.awal?.nama ?? '');
  final _pinAwal = TextEditingController();
  late final Set<String> _wilayah = {
    ...(widget.awal?.kampungIds ?? [widget.kampung.first.id]),
  };
  late bool _aktif = widget.awal?.aktif ?? true;
  bool _loading = false;

  @override
  void dispose() {
    _id.dispose();
    _nama.dispose();
    _pinAwal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final edit = widget.awal != null;
    return AlertDialog(
      title: Text(edit ? 'Ubah Agen' : 'Tambah Agen Distribusi'),
      content: SingleChildScrollView(
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _id,
                enabled: !edit,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                    labelText: 'ID Agen', hintText: 'Mis. AG04'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _nama,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Nama Agen'),
              ),
              if (!edit) ...[
                const SizedBox(height: 10),
                TextField(
                  controller: _pinAwal,
                  obscureText: true,
                  maxLength: 8,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'PIN Perangkat Awal (opsional, 4-8 digit)',
                    helperText: 'Bisa juga diatur nanti lewat tombol PIN',
                  ),
                ),
              ],
              const SizedBox(height: 10),
              const Text('Kampung Dampingan:',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final k in widget.kampung)
                    FilterChip(
                      label: Text('${k.nama} (Z${k.zona})'),
                      selected: _wilayah.contains(k.id),
                      onSelected: (v) => setState(
                          () => v ? _wilayah.add(k.id) : _wilayah.remove(k.id)),
                    ),
                ],
              ),
              if (edit) ...[
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Akun agen aktif'),
                  subtitle:
                      const Text('Nonaktifkan untuk mencabut akses HP agen'),
                  value: _aktif,
                  onChanged: (v) => setState(() => _aktif = v),
                ),
              ],
            ]),
      ),
      actions: [
        TextButton(
          onPressed: _loading ? null : () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _loading
              ? null
              : () async {
                  setState(() => _loading = true);
                  try {
                    final agen = await s.cloudApi.simpanAgen(
                      Agen(
                        _id.text.trim(),
                        _nama.text.trim(),
                        _wilayah.toList(),
                        aktif: _aktif,
                      ),
                      'Admin Kantor',
                    );
                    final pin = _pinAwal.text.trim();
                    if (!edit && pin.isNotEmpty) {
                      await s.cloudApi.aturPinPerangkat(
                        peran: Peran.agen,
                        pemilikId: agen.id,
                        pinBaru: pin,
                        oleh: 'Admin Kantor',
                      );
                    }
                    if (context.mounted) {
                      tampilkanPesan(context, 'Data agen tersimpan');
                      Navigator.pop(context, true);
                    }
                  } catch (e) {
                    if (context.mounted) {
                      setState(() => _loading = false);
                      tampilkanPesan(context, '$e', galat: true);
                    }
                  }
                },
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}

// ============================================================ FORM TOKO

class _FormToko extends StatefulWidget {
  final List<Kampung> kampung;
  final Toko? awal;
  const _FormToko({required this.kampung, this.awal});
  @override
  State<_FormToko> createState() => _FormTokoState();
}

class _FormTokoState extends State<_FormToko> {
  late final _id = TextEditingController(text: widget.awal?.id ?? '');
  late final _nama = TextEditingController(text: widget.awal?.nama ?? '');
  final _pinAwal = TextEditingController();
  late String _kampungId = widget.awal?.kampungId ?? widget.kampung.first.id;
  late bool _aktif = widget.awal?.aktif ?? true;
  bool _loading = false;

  @override
  void dispose() {
    _id.dispose();
    _nama.dispose();
    _pinAwal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final edit = widget.awal != null;
    return AlertDialog(
      title: Text(edit ? 'Ubah Toko Kampung' : 'Tambah Toko Kampung'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: _id,
            enabled: !edit,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
                labelText: 'ID Toko', hintText: 'Mis. TK04'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _nama,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Nama Toko'),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            initialValue: _kampungId,
            decoration: const InputDecoration(labelText: 'Lokasi Kampung'),
            items: [
              for (final k in widget.kampung)
                DropdownMenuItem(
                    value: k.id, child: Text('${k.nama} (${k.distrik})')),
            ],
            onChanged: (v) =>
                setState(() => _kampungId = v ?? widget.kampung.first.id),
          ),
          if (!edit) ...[
            const SizedBox(height: 10),
            TextField(
              controller: _pinAwal,
              obscureText: true,
              maxLength: 8,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'PIN Perangkat Awal (opsional, 4-8 digit)',
                helperText: 'Bisa juga diatur nanti lewat tombol PIN',
              ),
            ),
          ],
          if (edit) ...[
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Akun toko aktif'),
              subtitle: const Text('Nonaktifkan untuk mencabut akses HP toko'),
              value: _aktif,
              onChanged: (v) => setState(() => _aktif = v),
            ),
          ],
        ]),
      ),
      actions: [
        TextButton(
          onPressed: _loading ? null : () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _loading
              ? null
              : () async {
                  setState(() => _loading = true);
                  try {
                    final toko = await s.cloudApi.simpanToko(
                      Toko(
                        _id.text.trim(),
                        _nama.text.trim(),
                        _kampungId,
                        aktif: _aktif,
                      ),
                      'Admin Kantor',
                    );
                    final pin = _pinAwal.text.trim();
                    if (!edit && pin.isNotEmpty) {
                      await s.cloudApi.aturPinPerangkat(
                        peran: Peran.toko,
                        pemilikId: toko.id,
                        pinBaru: pin,
                        oleh: 'Admin Kantor',
                      );
                    }
                    if (context.mounted) {
                      tampilkanPesan(context, 'Data toko tersimpan');
                      Navigator.pop(context, true);
                    }
                  } catch (e) {
                    if (context.mounted) {
                      setState(() => _loading = false);
                      tampilkanPesan(context, '$e', galat: true);
                    }
                  }
                },
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}

// ============================================================ DIALOG ATUR PIN

class _DialogAturPin extends StatefulWidget {
  final Peran peran;
  final String pemilikId;
  final String nama;
  const _DialogAturPin({
    required this.peran,
    required this.pemilikId,
    required this.nama,
  });
  @override
  State<_DialogAturPin> createState() => _DialogAturPinState();
}

class _DialogAturPinState extends State<_DialogAturPin> {
  final _pin = TextEditingController();
  bool _loading = false;

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return AlertDialog(
      title: Text('Atur PIN ${widget.pemilikId}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Tetapkan PIN 4-8 digit untuk ${widget.nama}. '
            'Sesi lama pada perangkat ini akan otomatis dicabut.',
            style: const TextStyle(fontSize: 13, color: Warna.redup),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _pin,
            autofocus: true,
            obscureText: true,
            maxLength: 8,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'PIN baru (4-8 digit)',
              prefixIcon: Icon(Icons.lock_rounded),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _loading ? null : () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _loading
              ? null
              : () async {
                  setState(() => _loading = true);
                  try {
                    await s.cloudApi.aturPinPerangkat(
                      peran: widget.peran,
                      pemilikId: widget.pemilikId,
                      pinBaru: _pin.text.trim(),
                      oleh: 'Admin Kantor',
                    );
                    if (context.mounted) {
                      tampilkanPesan(
                          context, 'PIN ${widget.pemilikId} berhasil diatur');
                      Navigator.pop(context, true);
                    }
                  } catch (e) {
                    if (context.mounted) {
                      setState(() => _loading = false);
                      tampilkanPesan(context, '$e', galat: true);
                    }
                  }
                },
          child: const Text('Simpan PIN'),
        ),
      ],
    );
  }
}
