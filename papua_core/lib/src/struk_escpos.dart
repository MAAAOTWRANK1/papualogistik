import 'dart:convert';
import 'dart:typed_data';

import 'api.dart';
import 'format.dart';
import 'models.dart';

/// Generator struk thermal 58mm (32 karakter/baris) dan perintah biner ESC/POS
/// tanpa dependensi eksternal, siap untuk printer thermal Wi-Fi/LAN (:9100),
/// bridge Bluetooth (RawBT), maupun salin/kirim teks offline di lapangan.
class StrukThermal {
  static const int lebarDefault = 32;

  /// Menghasilkan teks struk 58mm rapi (monospace 32 kolom).
  static String formatTeks58mm(
    Transaksi t,
    MasterData m, {
    String? namaPenerima,
    int lebar = lebarDefault,
  }) {
    final w = lebar.clamp(24, 48);
    final b = m.barangById;
    final k = m.kampungById[t.kampungId];
    final setor = t.jenis == JenisTransaksi.setor;
    final totalKg = t.items.fold<double>(
      0,
      (sum, i) => sum + i.qty * (b[i.barangId]?.kgPerSatuan ?? 0),
    );
    final tarif = (k != null && m.tarif.versi == t.tarifVersi)
        ? m.tarif.hitung(t.items, b, k)
        : null;

    final garis = '-' * w;
    final garisTebal = '=' * w;
    final out = StringBuffer();

    out.writeln(_tengah('KOPERASI PAPUALOGISTIK', w));
    out.writeln(_tengah(
      setor ? 'BUKTI SETOR HASIL BUMI' : 'LABEL KIRIMAN KAMPUNG',
      w,
    ));
    out.writeln(garisTebal);
    out.writeln('RESI : ${t.id}');
    out.writeln(
      'LOK  : ${k == null ? t.kampungId : '${k.nama} (${k.distrik})'}',
    );
    out.writeln(
      'BERAT: ${angka(totalKg, desimal: totalKg % 1 == 0 ? 0 : 1)} kg'
      '${k == null ? '' : ' | Zona ${k.zona}'}',
    );
    out.writeln(garis);
    out.writeln(_kolom('Waktu', tanggalJam(t.dibuat), w));
    out.writeln(_kolom(
      setor ? 'Warga' : 'Toko',
      namaPenerima ?? (t.wargaId ?? t.tokoId ?? '-'),
      w,
    ));
    out.writeln(_kolom('Agen', t.agenId, w));
    if (t.status == StatusTransaksi.dibatalkan) {
      out.writeln(_tengah('*** TRANSAKSI DIBATALKAN ***', w));
    }
    out.writeln(garis);

    for (final i in t.items) {
      final namaBrg = b[i.barangId]?.nama ?? i.barangId;
      final sat = b[i.barangId]?.satuan ?? '';
      out.writeln(_potong(namaBrg, w));
      final kiri =
          ' ${angka(i.qty, desimal: i.qty % 1 == 0 ? 0 : 1)} $sat x ${rupiah(i.harga)}';
      out.writeln(_kolom(kiri, rupiah(i.nilai), w));
    }

    out.writeln(garis);
    out.writeln(_kolom('Nilai barang', rupiah(t.nilaiBarang), w));
    out.writeln(_kolom(
      setor ? 'Tarif angkut (-)' : 'Tarif angkut (+)',
      rupiah(t.tarif),
      w,
    ));
    if (tarif != null) {
      out.writeln(_potong('(${tarif.penjelasan})', w));
    }
    out.writeln(garisTebal);
    out.writeln(_kolom(
      setor ? 'DIBAYAR KE WARGA' : 'TAGIHAN TOKO',
      rupiah(t.total),
      w,
    ));
    out.writeln(garisTebal);
    out.writeln('QR: ${t.kodeQr}');
    out.writeln(_tengah(
      setor ? 'Dibayar via batch koperasi' : 'Pindai QR saat barang tiba',
      w,
    ));
    return out.toString();
  }

  /// Menghasilkan payload biner ESC/POS 58mm lengkap dengan judul tebal,
  /// total ganda, QR code bawaan printer (`GS ( k`), dan pemotong kertas.
  static Uint8List buatBytesEscPos(
    Transaksi t,
    MasterData m, {
    String? namaPenerima,
    int lebar = lebarDefault,
  }) {
    final w = lebar.clamp(24, 48);
    final b = m.barangById;
    final k = m.kampungById[t.kampungId];
    final setor = t.jenis == JenisTransaksi.setor;
    final totalKg = t.items.fold<double>(
      0,
      (sum, i) => sum + i.qty * (b[i.barangId]?.kgPerSatuan ?? 0),
    );
    final bytes = BytesBuilder();

    void tulis(String s) => bytes.add(latin1.encode(_asciiAman(s)));
    void baris(String s) => tulis('$s\n');

    // ESC @ : Inisialisasi printer
    bytes.add(const [0x1B, 0x40]);

    // Header rata tengah + tebal
    bytes.add(const [0x1B, 0x61, 0x01]); // ESC a 1 (center)
    bytes.add(const [0x1B, 0x45, 0x01]); // ESC E 1 (bold on)
    baris('KOPERASI PAPUALOGISTIK');
    bytes.add(const [0x1B, 0x45, 0x00]); // bold off
    baris(setor ? 'BUKTI SETOR HASIL BUMI' : 'LABEL KIRIMAN KAMPUNG');
    baris('=' * w);

    // Nomor Resi & Berat ditonjolkan
    bytes.add(const [0x1B, 0x61, 0x00]); // ESC a 0 (left)
    bytes.add(const [0x1B, 0x45, 0x01]);
    baris('RESI: ${t.id}');
    baris(
      'LOK : ${k == null ? t.kampungId : '${k.nama} (${k.distrik})'}',
    );
    baris(
      'BERAT: ${angka(totalKg, desimal: totalKg % 1 == 0 ? 0 : 1)} kg'
      '${k == null ? '' : ' | Zona ${k.zona}'}',
    );
    bytes.add(const [0x1B, 0x45, 0x00]);
    baris('-' * w);

    baris(_kolom('Waktu', tanggalJam(t.dibuat), w));
    baris(_kolom(
      setor ? 'Warga' : 'Toko',
      namaPenerima ?? (t.wargaId ?? t.tokoId ?? '-'),
      w,
    ));
    baris(_kolom('Agen', t.agenId, w));
    if (t.status == StatusTransaksi.dibatalkan) {
      bytes.add(const [0x1B, 0x45, 0x01]);
      baris(_tengah('TRANSAKSI DIBATALKAN', w));
      bytes.add(const [0x1B, 0x45, 0x00]);
    }
    baris('-' * w);

    for (final i in t.items) {
      final namaBrg = b[i.barangId]?.nama ?? i.barangId;
      final sat = b[i.barangId]?.satuan ?? '';
      baris(_potong(namaBrg, w));
      final kiri =
          ' ${angka(i.qty, desimal: i.qty % 1 == 0 ? 0 : 1)} $sat x ${rupiah(i.harga)}';
      baris(_kolom(kiri, rupiah(i.nilai), w));
    }

    baris('-' * w);
    baris(_kolom('Nilai barang', rupiah(t.nilaiBarang), w));
    baris(_kolom(
      setor ? 'Tarif angkut (-)' : 'Tarif angkut (+)',
      rupiah(t.tarif),
      w,
    ));
    baris('=' * w);

    // Total cetak tebal + tinggi ganda (GS ! 0x01)
    bytes.add(const [0x1B, 0x45, 0x01]);
    bytes.add(const [0x1D, 0x21, 0x01]);
    baris(_kolom(
      setor ? 'DIBAYAR WARGA' : 'TAGIHAN TOKO',
      rupiah(t.total),
      w,
    ));
    bytes.add(const [0x1D, 0x21, 0x00]); // normal size
    bytes.add(const [0x1B, 0x45, 0x00]);
    baris('=' * w);

    // QR Code ESC/POS (Model 2, ukuran modul 5, koreksi M)
    bytes.add(const [0x1B, 0x61, 0x01]); // center
    _tambahQrEscPos(bytes, t.kodeQr);
    baris('');
    baris(setor ? 'Simpan struk ini sebagai bukti' : 'Pindai QR saat barang tiba');
    baris('');
    baris('');

    // GS V 66 0 : Partial cut dengan feed
    bytes.add(const [0x1D, 0x56, 0x42, 0x00]);
    return bytes.toBytes();
  }

  static void _tambahQrEscPos(BytesBuilder out, String data) {
    final payload = utf8.encode(data);
    final len = payload.length + 3;
    final pL = len & 0xFF;
    final pH = (len >> 8) & 0xFF;
    // Pilih QR Model 2
    out.add(const [0x1D, 0x28, 0x6B, 0x04, 0x00, 0x31, 0x41, 0x32, 0x00]);
    // Ukuran modul = 5
    out.add(const [0x1D, 0x28, 0x6B, 0x03, 0x00, 0x31, 0x43, 0x05]);
    // Level koreksi galat = M (49)
    out.add(const [0x1D, 0x28, 0x6B, 0x03, 0x00, 0x31, 0x45, 0x31]);
    // Simpan data QR ke buffer printer
    out.add([0x1D, 0x28, 0x6B, pL, pH, 0x31, 0x50, 0x30]);
    out.add(payload);
    // Cetak QR
    out.add(const [0x1D, 0x28, 0x6B, 0x03, 0x00, 0x31, 0x51, 0x30]);
  }

  static String _asciiAman(String s) => s
      .replaceAll('·', '-')
      .replaceAll('–', '-')
      .replaceAll('—', '-')
      .replaceAll('≤', '<=')
      .replaceAll('≥', '>=')
      .replaceAll(RegExp(r'[^\x0A\x20-\x7E]'), '?');

  static String _potong(String s, int lebar) =>
      s.length <= lebar ? s : '${s.substring(0, lebar - 1)}~';

  static String _tengah(String s, int lebar) {
    final p = _potong(s, lebar);
    final pad = ((lebar - p.length) / 2).floor();
    return '${' ' * pad}$p';
  }

  static String _kolom(String kiri, String kanan, int lebar) {
    final ruangKiri = lebar - kanan.length - 1;
    if (ruangKiri <= 1) return _potong('$kiri $kanan', lebar);
    final k = _potong(kiri, ruangKiri);
    final spasi = lebar - k.length - kanan.length;
    return '$k${' ' * (spasi < 1 ? 1 : spasi)}$kanan';
  }
}
