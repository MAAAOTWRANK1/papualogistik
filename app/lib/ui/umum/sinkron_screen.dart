import 'package:flutter/material.dart';
import 'package:papua_core/papua_core.dart';

import '../../state/app_state.dart';
import 'widgets.dart';

/// Layar sinkronisasi: perangkat -> hub kecamatan -> cloud.
class SinkronScreen extends StatelessWidget {
  const SinkronScreen({super.key});

  Future<void> _sinkron(BuildContext context, {bool putus = false}) async {
    final s = AppScope.of(context);
    try {
      final h = await s.sinkron(putus: putus);
      if (!context.mounted) return;
      tampilkanPesan(context, h.ringkas, galat: h.ditolak.isNotEmpty);
    } on SinkronGagal catch (e) {
      if (context.mounted) tampilkanPesan(context, e.pesan, galat: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final demo = s.mode == ModeKoneksi.demo;
    return Scaffold(
      appBar: AppBar(title: const Text('Sinkron')),
      body: Column(children: [
        const PitaStatus(),
        Expanded(
          child: ListView(padding: const EdgeInsets.all(16), children: [
            const PeringatanOffline(),
            _Alur(
              perangkat: s.outbox.length,
              hub: demo ? s.antreanHub : s.menungguCloudLokal,
              sinyal: !demo || s.sinyal,
            ),
            const SizedBox(height: 8),
            Text(
              s.terakhirSinkron == null
                  ? 'Belum pernah sinkron.'
                  : 'Sinkron terakhir ${sejak(s.terakhirSinkron!, s.now)} (${tanggalJam(s.terakhirSinkron!)}).',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: s.sedangSinkron ? null : () => _sinkron(context),
              icon: s.sedangSinkron
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.sync),
              label: Text(s.outbox.isEmpty
                  ? 'Sinkron (ambil data terbaru)'
                  : 'Kirim ${s.outbox.length} catatan'),
            ),
            if (demo) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: s.sedangSinkron || s.outbox.isEmpty
                    ? null
                    : () => _sinkron(context, putus: true),
                icon: const Icon(Icons.link_off),
                label: const Text('Simulasi: koneksi putus di tengah kirim'),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                value: s.hubOtomatis,
                onChanged: s.aturHubOtomatis,
                title: const Text('Hub langsung meneruskan ke cloud'),
                subtitle: const Text(
                    'Matikan untuk melihat data tertahan di hub (store and forward).'),
              ),
              if (!s.hubOtomatis)
                OutlinedButton.icon(
                  onPressed: s.antreanHub == 0
                      ? null
                      : () async {
                          final n = await s.teruskanHub();
                          if (context.mounted) {
                            tampilkanPesan(
                                context, '$n catatan diteruskan hub ke cloud');
                          }
                        },
                  icon: const Icon(Icons.satellite_alt),
                  label:
                      Text('Hub teruskan ke cloud lewat VSAT (${s.antreanHub})'),
                ),
            ],
            const SizedBox(height: 20),
            if (s.outbox.isNotEmpty) ...[
              const Seksi('Antrean di HP (belum masuk cloud)'),
              for (final c in s.outbox)
                Card(
                    child: ListTile(
                  dense: true,
                  leading: Icon(switch (c.tipe) {
                    'warga' => Icons.person_add,
                    'transaksi' => Icons.receipt_long,
                    'konfirmasi' => Icons.qr_code_scanner,
                    _ => Icons.undo,
                  }),
                  title: Text(c.id),
                  subtitle: Text(c.tipe),
                )),
              const SizedBox(height: 12),
            ],
            const Seksi('Riwayat sinkron'),
            if (s.riwayatSinkron.isEmpty)
              Text('Belum ada.', style: Theme.of(context).textTheme.bodySmall),
            for (final h in s.riwayatSinkron)
              Card(
                child: ListTile(
                  leading: Icon(
                    h.ditolak.isNotEmpty
                        ? Icons.error_rounded
                        : h.tunda.isNotEmpty
                            ? Icons.schedule_rounded
                            : Icons.check_circle_rounded,
                    color: h.ditolak.isNotEmpty
                        ? Warna.aksen
                        : h.tunda.isNotEmpty
                            ? const Color(0xFFB27A00)
                            : Warna.hijau,
                  ),
                  title: Text(h.ringkas),
                  subtitle: Text([
                    tanggalJam(h.waktu),
                    for (final e in h.tunda.entries)
                      'Ditunda (tetap di HP) ${e.key}: ${e.value}',
                    for (final e in h.ditolak.entries)
                      'Ditolak ${e.key}: ${e.value}',
                  ].join('\n')),
                ),
              ),
          ]),
        ),
      ]),
    );
  }
}

class _Alur extends StatelessWidget {
  final int perangkat;
  final int hub;
  final bool sinyal;
  const _Alur(
      {required this.perangkat, required this.hub, required this.sinyal});

  @override
  Widget build(BuildContext context) {
    Widget simpul(IconData i, String judul, String isi) => Expanded(
          child: Column(children: [
            Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                    color: Warna.utamaMuda,
                    borderRadius: BorderRadius.circular(16)),
                child: Icon(i, color: Warna.utama)),
            const SizedBox(height: 6),
            Text(judul,
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.bold)),
            Text(isi,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12)),
          ]),
        );
    Widget panah(bool aktif) => Padding(
          padding: const EdgeInsets.only(bottom: 34),
          child: Icon(aktif ? Icons.arrow_forward : Icons.close,
              color: aktif ? warnaUtama : warnaAksen),
        );
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
        child: Row(children: [
          simpul(Icons.phone_android, 'HP ini', '$perangkat menunggu'),
          panah(sinyal),
          simpul(Icons.cell_tower, 'Hub / Server',
              hub == 0 ? 'siap' : '$hub tertampung'),
          panah(true),
          simpul(Icons.cloud, 'Cloud', 'catatan resmi'),
        ]),
      ),
    );
  }
}
