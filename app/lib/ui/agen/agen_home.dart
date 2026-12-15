import 'package:flutter/material.dart';
import 'package:papua_core/papua_core.dart';

import '../umum/menu_pengaturan.dart';
import '../umum/sinkron_screen.dart';
import '../umum/widgets.dart';
import 'riwayat_screen.dart';
import 'serah_tunai_screen.dart';
import 'transaksi_screen.dart';
import 'warga_screen.dart';

class AgenHome extends StatelessWidget {
  const AgenHome({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final m = s.master;
    final agen = m?.agenById[s.pemilikId];
    final hariIni = s.transaksi
        .where((t) =>
            t.dibuat.year == s.now.year &&
            t.dibuat.month == s.now.month &&
            t.dibuat.day == s.now.day)
        .toList();
    final totalKgHariIni = m == null
        ? 0.0
        : hariIni.fold<double>(0, (sum, t) => sum + hitungTotalKg(t, m));
    final menungguTunai = s.serahTunai
        .where((e) => e.status == StatusSerahTunai.menungguAgen)
        .toList();
    final totalTunai =
        menungguTunai.fold<int>(0, (sum, e) => sum + e.nominal);

    void buka(Widget w) =>
        Navigator.push(context, MaterialPageRoute<void>(builder: (_) => w));

    final belumAktif = m == null;
    final wilayah = agen?.kampungIds.map((k) {
          final kp = m?.kampungById[k];
          return kp == null ? k : '${kp.nama} (${kp.distrik})';
        }).join(', ') ??
        '';

    return Scaffold(
      body: ListView(padding: EdgeInsets.zero, children: [
        // KepalaBeranda memakai NokenPatternHeader + ServerStatusBadge di atas
        KepalaBeranda(
          sapaan: 'Agen Distribusi · ${s.pemilikId}',
          nama: agen?.nama ?? 'Agen ${s.pemilikId}',
          keterangan:
              wilayah.isEmpty ? 'Perangkat ${s.perangkatId}' : wilayah,
          aksi: const TombolPengaturan(terang: true),
          angka: [
            ('${s.outbox.length}', 'antre\ndi HP'),
            (
              '${angka(totalKgHariIni, desimal: totalKgHariIni % 1 == 0 ? 0 : 1)} kg',
              'muatan\nhari ini'
            ),
            (
              s.terakhirSinkron == null
                  ? '-'
                  : sejak(s.terakhirSinkron!, s.now).replaceAll(' lalu', ''),
              'sejak\nsinkron'
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const PeringatanOffline(),
            if (belumAktif)
              const Kotak(
                warna: Warna.kuningMuda,
                garis: Warna.kuning,
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.wifi_find_rounded, color: Warna.emasGelap),
                  title: Text('Perangkat belum aktif'),
                  subtitle: Text(
                      'Sambungkan ke Wi-Fi/Hotspot server laptop lalu tekan Sinkron untuk mengunduh data kampung, barang, dan tarif.'),
                ),
              )
            else ...[
              // CTA Utama: Emas Hangat (#D97706), tinggi >= 74dp untuk 1 tangan
              TombolBesar(
                utama: true,
                ikon: Icons.agriculture_rounded,
                label: 'Setor Hasil Bumi',
                keterangan: 'Warga menyetor, koperasi membayar',
                onTap: () async {
                  final w = await Navigator.push<Warga>(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const WargaScreen(pilih: true)));
                  if (w != null && context.mounted) {
                    buka(TransaksiScreen(jenis: JenisTransaksi.setor, warga: w));
                  }
                },
              ),
              const SizedBox(height: 12),
              TombolBesar(
                ikon: Icons.local_shipping_rounded,
                label: 'Kirim ke Toko Kampung',
                keterangan: 'Kebutuhan pokok, cetak label QR & berat',
                warna: Warna.honai,
                onTap: () =>
                    buka(const TransaksiScreen(jenis: JenisTransaksi.kirim)),
              ),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: _TombolKecil(Icons.groups_rounded, 'Warga',
                      '${s.warga.length} terdaftar', () => buka(const WargaScreen())),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _TombolKecil(Icons.receipt_long_rounded, 'Riwayat',
                      '${hariIni.length} hari ini', () => buka(const RiwayatScreen())),
                ),
              ]),
              const SizedBox(height: 12),
              TombolBesar(
                ikon: Icons.payments_rounded,
                label: 'Serah Terima Tunai Warga',
                keterangan: menungguTunai.isEmpty
                    ? 'Cek daftar pencairan tunai dari koperasi'
                    : '${menungguTunai.length} warga menunggu · ${rupiah(totalTunai)}',
                warna: menungguTunai.isEmpty ? Warna.utama : Warna.emas,
                lencana: menungguTunai.isEmpty ? null : '${menungguTunai.length}',
                onTap: () => buka(const SerahTunaiScreen()),
              ),
            ],
            const Seksi('Sinkronisasi Server Lokal'),
            TombolBesar(
              ikon: Icons.sync_rounded,
              label: 'Sinkron ke Server Laptop',
              keterangan: s.outbox.isEmpty
                  ? 'Semua catatan sudah tersinkron'
                  : 'Kirim ${s.outbox.length} catatan tersimpan di HP',
              warna: s.outbox.isEmpty ? Warna.hijau : Warna.emas,
              lencana: s.outbox.isEmpty ? null : '${s.outbox.length}',
              onTap: () => buka(const SinkronScreen()),
            ),
            if (m != null) ...[
              const Seksi('Tarif Angkut Berlaku'),
              Kotak(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Lencana('Versi ${m.tarif.versi}', warna: Warna.honai),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                              'Biaya tetap ${rupiah(m.tarif.biayaTetap)}',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700)),
                        ),
                      ]),
                      const NokenDivider(
                        padding: EdgeInsets.symmetric(vertical: 8),
                      ),
                      Row(children: [
                        for (final e in m.tarif.perKg.entries)
                          Expanded(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Zona ${e.key}',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall),
                                  Text('${rupiah(e.value)}/kg',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 15)),
                                ]),
                          ),
                      ]),
                    ]),
              ),
            ],
          ]),
        ),
      ]),
    );
  }
}

class _TombolKecil extends StatelessWidget {
  final IconData ikon;
  final String label;
  final String ket;
  final VoidCallback onTap;
  const _TombolKecil(this.ikon, this.label, this.ket, this.onTap);
  @override
  Widget build(BuildContext context) => Material(
        color: Warna.permukaan,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusKartu),
            side: const BorderSide(color: Warna.garis)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 96),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(ikon, color: Warna.honai, size: 28),
                    const SizedBox(height: 10),
                    Text(label,
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w800)),
                    Text(ket, style: Theme.of(context).textTheme.bodySmall),
                  ]),
            ),
          ),
        ),
      );
}
