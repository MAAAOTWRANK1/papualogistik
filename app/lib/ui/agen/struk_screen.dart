import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:papua_core/papua_core.dart';

import '../umum/printer_lan.dart';
import '../umum/widgets.dart';

class StrukScreen extends StatelessWidget {
  final Transaksi transaksi;
  final Duration? durasi;
  final bool baru;
  const StrukScreen(
      {super.key, required this.transaksi, this.durasi, this.baru = false});

  Future<void> _salinTeksStruk(
    BuildContext context,
    MasterData m,
    String? namaPenerima,
  ) async {
    final teks =
        StrukThermal.formatTeks58mm(transaksi, m, namaPenerima: namaPenerima);
    await Clipboard.setData(ClipboardData(text: teks));
    if (context.mounted) {
      tampilkanPesan(
        context,
        'Teks struk 58mm disalin. Siap ditempel ke RawBT / WhatsApp / SMS.',
      );
    }
  }

  Future<void> _bukaPanelCetak(
    BuildContext context,
    MasterData m,
    String? namaPenerima,
  ) async {
    final s = AppScope.of(context);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => AppScope(
        state: s,
        child: _PanelCetakThermal(
          transaksi: transaksi,
          master: m,
          namaPenerima: namaPenerima,
        ),
      ),
    );
  }

  Future<void> _cekKeaslianPrivasi(BuildContext context, Warga warga) async {
    final s = AppScope.of(context);
    final bukti = await s.buatBuktiKeaslianWarga(warga, transaksi.id);
    final sah = s.cekBuktiKeaslianWarga(bukti, transaksi.id);
    final kodeRingkas = bukti.komitmenY.length > 14
        ? '${bukti.komitmenY.substring(0, 8)}...${bukti.komitmenY.substring(bukti.komitmenY.length - 6)}'
        : bukti.komitmenY;
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        icon: Icon(
          sah ? Icons.verified_user_rounded : Icons.gpp_bad_rounded,
          color: sah ? Warna.hijau : Warna.aksen,
          size: 40,
        ),
        title: Text(
          sah ? 'Identitas Warga Terbukti Asli' : 'Verifikasi Tidak Cocok',
          textAlign: TextAlign.center,
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              sah
                  ? 'Keaslian pemilik transaksi ini berhasil dibuktikan secara matematis '
                      'tanpa perlu membuka KTP, nama lengkap, atau nomor HP warga.'
                  : 'Bukti keaslian tidak cocok dengan transaksi ini.',
              style: const TextStyle(fontSize: 13.5),
            ),
            const SizedBox(height: 12),
            Kotak(
              warna: sah ? Warna.hijauMuda : Warna.aksenMuda,
              garis: sah ? Warna.hijau : Warna.aksen,
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('No. Transaksi: ${transaksi.id}',
                      style: const TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text('Kode Bukti Rahasia: #$kodeRingkas',
                      style: const TextStyle(
                          fontSize: 12, fontFamily: 'monospace')),
                  const SizedBox(height: 2),
                  Text(
                    sah
                        ? 'Status: Sah & Data Pribadi Tetap Rahasia'
                        : 'Status: Tidak Valid',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: sah ? Warna.hijau : Warna.aksen,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final m = s.master!;
    final t = transaksi;
    final wargaObj = t.wargaId != null
        ? s.warga.where((w) => w.id == t.wargaId).firstOrNull
        : null;
    final nama = wargaObj != null ? wargaObj.nama : m.tokoById[t.tokoId]?.nama;
    return Scaffold(
      appBar: AppBar(
        title: Text(
            t.jenis == JenisTransaksi.setor ? 'Struk Digital' : 'Label Kiriman'),
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (baru)
          Kotak(
            warna: Warna.hijauMuda,
            garis: Warna.hijau,
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(Icons.check_circle_rounded,
                  color: Warna.hijau, size: 30),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Tersimpan Aman di HP',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15.5,
                        color: Warna.tinta,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        'Akan dikirim otomatis saat sinkron ke server laptop.',
                        if (durasi != null)
                          'Waktu catat ${durasi!.inMinutes}:${(durasi!.inSeconds % 60).toString().padLeft(2, '0')} '
                              '(${durasi!.inSeconds <= 180 ? 'memenuhi' : 'melewati'} target 3 menit).',
                      ].join(' '),
                      style: const TextStyle(fontSize: 13, color: Warna.tinta),
                    ),
                  ],
                ),
              ),
            ]),
          ),
        if (t.status == StatusTransaksi.dibatalkan) ...[
          const SizedBox(height: 8),
          const Kotak(
            warna: Warna.aksenMuda,
            garis: Warna.aksen,
            child: Row(children: [
              Icon(Icons.block_rounded, color: Warna.aksen),
              SizedBox(width: 10),
              Text(
                'Transaksi dibatalkan',
                style: TextStyle(
                    fontWeight: FontWeight.w800, color: Warna.aksen),
              ),
            ]),
          ),
        ],
        const SizedBox(height: 12),
        // StrukView menonjolkan Nomor Resi, Distrik/Kampung, Berat (kg) & NokenDivider
        StrukView(t: t, m: m, namaPenerima: nama),
        if (t.jenis == JenisTransaksi.setor) ...[
          const SizedBox(height: 14),
          _KartuSmsWarga(t: t, m: m, warga: wargaObj, namaWarga: nama),
        ],
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: () => _bukaPanelCetak(context, m, nama),
          icon: const Icon(Icons.print_rounded),
          label: const Text('Cetak Thermal 58mm (ESC/POS)'),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () => _salinTeksStruk(context, m, nama),
          icon: const Icon(Icons.copy_rounded),
          label: const Text('Salin Teks Struk (RawBT / SMS)'),
        ),
        if (t.jenis == JenisTransaksi.setor && wargaObj != null) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => _cekKeaslianPrivasi(context, wargaObj),
            icon: const Icon(Icons.verified_user_outlined),
            label: const Text('Cek Keaslian Tanpa Buka Data Pribadi'),
          ),
        ],
        const SizedBox(height: 10),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Selesai'),
        ),
      ]),
    );
  }
}

class _PanelCetakThermal extends StatefulWidget {
  final Transaksi transaksi;
  final MasterData master;
  final String? namaPenerima;

  const _PanelCetakThermal({
    required this.transaksi,
    required this.master,
    this.namaPenerima,
  });

  @override
  State<_PanelCetakThermal> createState() => _PanelCetakThermalState();
}

class _PanelCetakThermalState extends State<_PanelCetakThermal> {
  final _host = TextEditingController();
  final _port = TextEditingController();
  bool _inisial = false;
  bool _mencetak = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_inisial) {
      final s = AppScope.of(context);
      _host.text = s.printerHost;
      _port.text = '${s.printerPort}';
      _inisial = true;
    }
  }

  @override
  void dispose() {
    _host.dispose();
    _port.dispose();
    super.dispose();
  }

  Future<void> _cetakLan() async {
    final s = AppScope.of(context);
    final host = _host.text.trim();
    final port = int.tryParse(_port.text.trim()) ?? 9100;
    if (host.isEmpty) {
      tampilkanPesan(context, 'Masukkan IP printer Wi-Fi/LAN terlebih dahulu',
          galat: true);
      return;
    }
    setState(() => _mencetak = true);
    try {
      await s.aturPrinter(host, port);
      final bytes = StrukThermal.buatBytesEscPos(
        widget.transaksi,
        widget.master,
        namaPenerima: widget.namaPenerima,
      );
      await kirimEscPosKePrinter(host, port, bytes);
      if (mounted) {
        Navigator.pop(context);
        tampilkanPesan(
          context,
          'Struk ESC/POS (${bytes.length} byte + QR) terkirim ke printer $host:$port',
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _mencetak = false);
        tampilkanPesan(context, 'Gagal mencetak ke printer: $e', galat: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final teks58 = StrukThermal.formatTeks58mm(
      widget.transaksi,
      widget.master,
      namaPenerima: widget.namaPenerima,
    );
    final jmlByte = StrukThermal.buatBytesEscPos(
      widget.transaksi,
      widget.master,
      namaPenerima: widget.namaPenerima,
    ).length;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          4,
          16,
          16 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                const Icon(Icons.print_rounded, color: Warna.honai),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Cetak Thermal 58mm (ESC/POS)',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                ),
                Lencana('$jmlByte B + QR', warna: Warna.honai),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: _host,
                    decoration: const InputDecoration(
                      labelText: 'IP Printer Wi-Fi / LAN',
                      hintText: '192.168.43.100',
                    ),
                    keyboardType: TextInputType.url,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _port,
                    decoration: const InputDecoration(labelText: 'Port'),
                    keyboardType: TextInputType.number,
                  ),
                ),
              ]),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: _mencetak ? null : _cetakLan,
                icon: _mencetak
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.send_to_mobile_rounded),
                label: Text(
                    _mencetak ? 'Mengirim ke Printer...' : 'Kirim ESC/POS ke Printer'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: teks58));
                  if (context.mounted) {
                    Navigator.pop(context);
                    tampilkanPesan(
                      context,
                      'Teks struk 58mm disalin. Tempel ke RawBT (Bluetooth) atau SMS.',
                    );
                  }
                },
                icon: const Icon(Icons.bluetooth_rounded),
                label: const Text('Salin Teks 58mm (Bluetooth RawBT / Offline)'),
              ),
              const SizedBox(height: 12),
              const Text(
                'Pratinjau Kertas 58mm (32 kolom):',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Warna.latar,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Warna.garis),
                ),
                child: SelectableText(
                  teks58,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12,
                    height: 1.3,
                    color: Warna.tinta,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Kartu simulasi notifikasi SMS transparansi untuk warga (khusus transaksi setor).
class _KartuSmsWarga extends StatelessWidget {
  final Transaksi t;
  final MasterData m;
  final Warga? warga;
  final String? namaWarga;

  const _KartuSmsWarga({
    required this.t,
    required this.m,
    required this.warga,
    required this.namaWarga,
  });

  String _buatTeksSms() {
    final nama = namaWarga ?? warga?.nama ?? t.wargaId ?? 'Warga';
    final kampung = m.kampungById[t.kampungId];
    final zona = kampung?.zona ?? 1;
    var beratKg = 0.0;
    var nilaiKotor = 0;
    for (final item in t.items) {
      final b = m.barangById[item.barangId];
      beratKg += item.qty * (b?.kgPerSatuan ?? 1.0);
      nilaiKotor += item.nilai;
    }
    return '[PapuaLogistik] Yth. $nama, setor hasil bumi Anda tercatat.\n'
        'Resi: ${t.id}\n'
        'Berat: ${angka(beratKg, desimal: 1)} kg · Nilai: ${rupiah(nilaiKotor)}\n'
        'Ongkos Zona $zona (Tarif v${t.tarifVersi}): -${rupiah(t.tarif)}\n'
        'Total Diterima: ${rupiah(t.total)}. Terima kasih.';
  }

  @override
  Widget build(BuildContext context) {
    final teksSms = _buatTeksSms();
    final tujuanHp = (warga?.hp != null && warga!.hp!.trim().isNotEmpty)
        ? warga!.hp!.trim()
        : 'Nomor HP belum diisi';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.sms_outlined, color: Warna.utama, size: 20),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Pratinjau SMS Transparansi Warga',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                  ),
                ),
                Text(
                  tujuanHp,
                  style: const TextStyle(fontSize: 11.5, color: Warna.redup),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Warna.latar,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Warna.garis),
              ),
              child: SelectableText(
                teksSms,
                style: const TextStyle(fontSize: 12, height: 1.4),
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: teksSms));
                  if (context.mounted) {
                    tampilkanPesan(context, 'Teks SMS warga disalin ke papan klip');
                  }
                },
                icon: const Icon(Icons.copy_all_rounded, size: 17),
                label: const Text('Salin Teks SMS'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
