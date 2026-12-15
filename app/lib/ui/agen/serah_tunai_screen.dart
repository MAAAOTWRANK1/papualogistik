import 'package:flutter/material.dart';
import 'package:papua_core/papua_core.dart';

import '../umum/bukti_lapangan.dart';
import '../umum/widgets.dart';

/// Layar Agen Distribusi untuk menyerahkan uang tunai pencairan batch dari Koperasi
/// langsung kepada Warga, dengan verifikasi kode klaim 6-digit warga + foto bukti + GPS.
class SerahTunaiScreen extends StatelessWidget {
  const SerahTunaiScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final semua = s.serahTunai;
    final menunggu =
        semua.where((e) => e.status == StatusSerahTunai.menungguAgen).toList();
    final selesai =
        semua.where((e) => e.status != StatusSerahTunai.menungguAgen).toList();
    final totalMenunggu = menunggu.fold<int>(0, (sum, e) => sum + e.nominal);

    return Scaffold(
      appBar: AppBar(title: const Text('Serah Terima Tunai Warga')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          NokenPatternHeader(
            borderRadius: BorderRadius.circular(radiusKartu),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Dana Pencairan Tunai via Agen',
                    style: TextStyle(
                      color: Warna.emasMuda,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    menunggu.isEmpty
                        ? 'Tidak ada antrean serah tunai'
                        : '${menunggu.length} warga menunggu · ${rupiah(totalMenunggu)}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Wajib masukkan kode klaim 6-digit dari SMS/voucher warga (atau foto serah terima jika warga tanpa HP) agar pencairan sah.',
                    style: TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
          if (semua.isEmpty) ...[
            const SizedBox(height: 32),
            const Center(
              child: Text(
                'Belum ada tugas serah terima tunai dari Keuangan.\nLakukan sinkronisasi setelah batch dibayar oleh kantor.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Warna.redup),
              ),
            ),
          ],
          if (menunggu.isNotEmpty) ...[
            const Seksi('Menunggu Diserahkan ke Warga'),
            for (final st in menunggu)
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: Warna.utamaMuda,
                    foregroundColor: Warna.utama,
                    child: Icon(Icons.payments_rounded),
                  ),
                  title: Text(
                    '${st.namaWarga} · ${rupiah(st.nominal)}',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  subtitle: Text(
                    'Batch ${st.batchId} · ${st.transaksiIds.length} transaksi\n'
                    '${st.hpWarga == null ? 'Tanpa HP (wajib foto serah terima)' : 'HP: ${st.hpWarga} (wajib kode 6-digit)'}',
                    style: const TextStyle(fontSize: 12),
                  ),
                  isThreeLine: true,
                  trailing: FilledButton(
                    onPressed: () => _bukaDialogSerah(context, st),
                    child: const Text('Serahkan'),
                  ),
                ),
              ),
          ],
          if (selesai.isNotEmpty) ...[
            const Seksi('Riwayat Penyerahan'),
            for (final st in selesai)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: Icon(
                    st.status == StatusSerahTunai.sengketa
                        ? Icons.report_problem_rounded
                        : Icons.check_circle_rounded,
                    color: st.status == StatusSerahTunai.sengketa
                        ? Warna.aksen
                        : Warna.hijau,
                  ),
                  title: Text('${st.namaWarga} · ${rupiah(st.nominal)}'),
                  subtitle: Text(
                    '${st.status == StatusSerahTunai.sengketa ? 'Sengketa' : (st.terverifikasiKode ? 'Terverifikasi Kode Warga' : 'Bukti Foto/GPS (Audit)')}'
                    '${st.diserahkanPada == null ? '' : ' · ${tanggalJam(st.diserahkanPada!)}'}'
                    '${s.belumTerkirim(st.id) ? ' · Antre sinkron' : ''}',
                    style: const TextStyle(fontSize: 12),
                  ),
                  trailing:
                      s.belumTerkirim(st.id) ? const LencanaAntre() : null,
                ),
              ),
          ],
        ],
      ),
    );
  }

  Future<void> _bukaDialogSerah(
      BuildContext context, PenyerahanTunai st) async {
    final s = AppScope.of(context);
    final kodeCtrl = TextEditingController();
    final catCtrl = TextEditingController();
    String? fotoB64;
    KoordinatGps? gps;
    var setujuNominal = false;
    String? err;
    final punyaHp = st.hpWarga != null && st.hpWarga!.trim().isNotEmpty;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text('Serah Tunai · ${st.namaWarga}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Kotak(
                  warna: Warna.utamaMuda,
                  garis: Warna.utama,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Nominal wajib diterima warga:',
                          style: TextStyle(fontSize: 12)),
                      Text(
                        rupiah(st.nominal),
                        style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: Warna.utama),
                      ),
                      Text(
                        '${st.transaksiIds.length} transaksi · Batch ${st.batchId}',
                        style:
                            const TextStyle(fontSize: 11.5, color: Warna.redup),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: kodeCtrl,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  decoration: InputDecoration(
                    labelText: punyaHp
                        ? 'Kode Klaim 6-Digit dari Warga (Wajib)'
                        : 'Kode Klaim 6-Digit (Opsional jika tanpa HP)',
                    hintText: 'Minta warga membacakan 6 angka dari SMS',
                    counterText: '',
                    prefixIcon: const Icon(Icons.password_rounded),
                  ),
                ),
                const SizedBox(height: 10),
                KartuBuktiLapangan(
                  fotoBase64: fotoB64,
                  gps: gps,
                  onFotoChanged: (v) => setD(() => fotoB64 = v),
                  onGpsChanged: (v) => setD(() => gps = v),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: catCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Catatan serah terima (opsional)',
                    hintText: 'Mis. Diserahkan di balai kampung',
                  ),
                ),
                const SizedBox(height: 6),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: setujuNominal,
                  onChanged: (v) => setD(() => setujuNominal = v ?? false),
                  title: Text(
                    'Warga telah menghitung dan menerima tunai tepat sebesar ${rupiah(st.nominal)}.',
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ),
                if (err != null) ...[
                  const SizedBox(height: 6),
                  Text(err!,
                      style:
                          const TextStyle(color: Warna.aksen, fontSize: 12)),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Batal'),
            ),
            FilledButton.icon(
              onPressed: !setujuNominal
                  ? null
                  : () async {
                      try {
                        await s.konfirmasiSerahTunai(
                          target: st,
                          kodeKonfirmasi: kodeCtrl.text,
                          gps: gps,
                          fotoBase64: fotoB64,
                          catatan: catCtrl.text,
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (context.mounted) {
                          tampilkanPesan(context,
                              'Serah tunai dicatat, akan dikirim saat sinkron');
                        }
                      } catch (e) {
                        setD(() => err = e is ApiException ? e.pesan : '$e');
                      }
                    },
              icon: const Icon(Icons.verified_rounded, size: 18),
              label: const Text('Konfirmasi Diserahkan'),
            ),
          ],
        ),
      ),
    );
    kodeCtrl.dispose();
    catCtrl.dispose();
  }
}
