import 'package:flutter/material.dart';
import 'package:papua_core/papua_core.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../state/app_state.dart';
import 'tema.dart';

export 'tema.dart';

const warnaUtama = Warna.utama;
const warnaAksen = Warna.aksen;
const warnaKuning = Warna.kuning;

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
      : super(notifier: state);

  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
}

// ============================================================================
// ORNAMEN GEOMETRIS RAJUTAN NOKEN PEGUNUNGAN TENGAH (CustomPainter ringan)
// ============================================================================

/// Latar header / kartu ringkasan dengan gradasi Merah Tanah Pegunungan - Kayu
/// Honai (`#7C2D12` -> `#541D0B`) dan pola rajutan Noken (anyaman zig-zag &
/// belah ketupat tipis berulang dengan opacity 6%–10%).
class NokenPatternHeader extends StatelessWidget {
  final Widget child;
  final BorderRadiusGeometry borderRadius;
  final List<Color> colors;
  final double patternOpacity;

  const NokenPatternHeader({
    super.key,
    required this.child,
    this.borderRadius =
        const BorderRadius.vertical(bottom: Radius.circular(28)),
    this.colors = const [Warna.honai, Warna.honaiGelap],
    this.patternOpacity = 0.08,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: borderRadius,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: colors,
          ),
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _NokenWeavePainter(
                    garisUtama: Colors.white.withValues(alpha: patternOpacity),
                    aksenBenang: Warna.emasMuda
                        .withValues(alpha: (patternOpacity * 0.95).clamp(0.06, 0.10)),
                  ),
                ),
              ),
            ),
            child,
          ],
        ),
      ),
    );
  }
}

class _NokenWeavePainter extends CustomPainter {
  final Color garisUtama;
  final Color aksenBenang;
  const _NokenWeavePainter({
    required this.garisUtama,
    required this.aksenBenang,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final zigZagPaint = Paint()
      ..color = garisUtama
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25
      ..strokeJoin = StrokeJoin.miter;

    final diamondPaint = Paint()
      ..color = aksenBenang
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;

    // 1. Anyaman zig-zag horizontal khas rajutan serat kulit kayu Noken.
    const stepX = 28.0;
    const stepY = 26.0;
    const amp = 7.0;
    for (double y = 10; y < size.height + stepY; y += stepY) {
      final path = Path()..moveTo(0, y);
      var naik = true;
      for (double x = 0; x <= size.width + stepX; x += stepX / 2) {
        path.lineTo(x, naik ? y - amp : y + amp);
        naik = !naik;
      }
      canvas.drawPath(path, zigZagPaint);
    }

    // 2. Pola belah ketupat simpul rajutan berulang.
    const cellW = 56.0;
    const cellH = 52.0;
    for (double y = 0; y < size.height + cellH; y += cellH) {
      final rowIdx = (y / cellH).round();
      final offsetX = rowIdx.isOdd ? cellW / 2 : 0.0;
      for (double x = -cellW; x < size.width + cellW; x += cellW) {
        final cx = x + offsetX;
        final cy = y;
        final d = Path()
          ..moveTo(cx, cy - 11)
          ..lineTo(cx + 14, cy)
          ..lineTo(cx, cy + 11)
          ..lineTo(cx - 14, cy)
          ..close();
        canvas.drawPath(d, diamondPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _NokenWeavePainter oldDelegate) =>
      oldDelegate.garisUtama != garisUtama ||
      oldDelegate.aksenBenang != aksenBenang;
}

/// Garis potong bermotif rajutan Noken (zig-zag & belah ketupat tipis)
/// untuk struk digital (`StrukView` / `struk_screen.dart`) dan pemisah seksi.
class NokenDivider extends StatelessWidget {
  final Color warna;
  final Color aksen;
  final double tinggi;
  final EdgeInsetsGeometry padding;

  const NokenDivider({
    super.key,
    this.warna = Warna.honai,
    this.aksen = Warna.emas,
    this.tinggi = 14,
    this.padding = const EdgeInsets.symmetric(vertical: 10),
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: RepaintBoundary(
        child: SizedBox(
          height: tinggi,
          width: double.infinity,
          child: CustomPaint(
            painter: _NokenDividerPainter(
              warna: warna.withValues(alpha: 0.30),
              aksen: aksen.withValues(alpha: 0.65),
            ),
          ),
        ),
      ),
    );
  }
}

class _NokenDividerPainter extends CustomPainter {
  final Color warna;
  final Color aksen;
  const _NokenDividerPainter({required this.warna, required this.aksen});

  @override
  void paint(Canvas canvas, Size size) {
    final midY = size.height / 2;
    final zigZag = Paint()
      ..color = warna
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final simpul = Paint()
      ..color = aksen
      ..style = PaintingStyle.fill;

    // Garis zig-zag rajutan Noken tipis sepanjang lebar kontainer
    const seg = 10.0;
    final p = Path()..moveTo(0, midY);
    var atas = true;
    for (double x = seg / 2; x <= size.width; x += seg) {
      p.lineTo(x, atas ? midY - 3.5 : midY + 3.5);
      atas = !atas;
    }
    canvas.drawPath(p, zigZag);

    // Simpul belah ketupat kecil di tengah pola tiap 30px
    for (double x = 15.0; x < size.width - 10; x += 30.0) {
      final d = Path()
        ..moveTo(x, midY - 3.0)
        ..lineTo(x + 3.6, midY)
        ..lineTo(x, midY + 3.0)
        ..lineTo(x - 3.6, midY)
        ..close();
      canvas.drawPath(d, simpul);
    }
  }

  @override
  bool shouldRepaint(covariant _NokenDividerPainter oldDelegate) =>
      oldDelegate.warna != warna || oldDelegate.aksen != aksen;
}

// ============================================================================
// STATUS JARINGAN LOKAL (SERVER LAPTOP): HIJAU / ORANYE / MERAH
// ============================================================================

enum StatusServerLokal { terhubung, offlineAntre, gagalSinkron }

/// Badge status koneksi ke Server Laptop yang selalu jelas di bagian atas layar:
/// * **Hijau Lembah (`#166534`)** : Terhubung ke Server Laptop & semua data aman tersinkron.
/// * **Oranye/Amber (`#D97706`)** : Mode Offline / ada catatan tersimpan di HP menunggu sinkron.
/// * **Merah (`#DC2626`)**        : Gagal Sinkron / catatan ditolak / lewat batas 7 hari.
/// Lampu indikator koneksi bulat ringkas ala BCA Mobile untuk AppBar & header.
///
/// * **Hijau (`#22C55E`)**  : Terhubung ke Server & semua data tersinkron.
/// * **Kuning (`#F59E0B`)** : Mode Offline atau masih ada antrean sinkronisasi di HP.
/// * **Merah (`#EF4444`)**  : Terputus / Gagal Sinkron / melewati batas offline 7 hari.
class ServerStatusBadge extends StatelessWidget {
  /// Set `terang: true` jika diletakkan di atas header Merah Tanah / Kayu Honai.
  final bool terang;
  final VoidCallback? onTap;
  const ServerStatusBadge({super.key, this.terang = false, this.onTap});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final demo = s.mode == ModeKoneksi.demo;
    final hari = s.hariTanpaSinkron ?? 0;
    final riwayatTerakhir =
        s.riwayatSinkron.isEmpty ? null : s.riwayatSinkron.first;

    final bool gagal = s.galatSinkronTerakhir != null ||
        s.galatServer != null ||
        (riwayatTerakhir != null && riwayatTerakhir.ditolak.isNotEmpty) ||
        hari >= batasOfflineHari;

    final bool offlineAtauAntre =
        (demo && !s.sinyal) || s.outbox.isNotEmpty || s.menungguCloudLokal > 0;

    final StatusServerLokal status;
    final String ringkasan;
    final String detail;

    if (s.sedangSinkron) {
      status = StatusServerLokal.offlineAntre;
      ringkasan = 'Menyinkronkan data...';
      detail = 'Sedang mengirim ${s.outbox.length} catatan ke server.';
    } else if (gagal) {
      status = StatusServerLokal.gagalSinkron;
      ringkasan = hari >= batasOfflineHari
          ? 'Batas Offline Terlewati ($hari hari)'
          : 'Koneksi Terputus / Gagal Sinkron';
      detail = s.galatSinkronTerakhir ??
          s.galatServer ??
          'Periksa jaringan Wi-Fi/Hotspot atau coba sinkron ulang.';
    } else if (offlineAtauAntre) {
      status = StatusServerLokal.offlineAntre;
      if (demo && !s.sinyal) {
        ringkasan = 'Mode Offline (Simulasi)';
        detail = s.outbox.isEmpty
            ? 'Sinyal sedang dimatikan. Transaksi tetap tersimpan aman di HP.'
            : 'Offline · ${s.outbox.length} transaksi tersimpan di HP menunggu sinyal.';
      } else {
        ringkasan = 'Menunggu Sinkronisasi';
        detail = '${s.outbox.length} transaksi tersimpan di HP, siap dikirim ke server.';
      }
    } else {
      status = StatusServerLokal.terhubung;
      ringkasan = demo
          ? 'Terhubung (Mode Demo)'
          : 'Server Terhubung (${Uri.tryParse(s.url)?.authority ?? s.url})';
      detail = s.terakhirSinkron == null
          ? 'Semua data siap digunakan.'
          : 'Sinkron terakhir: ${tanggalJam(s.terakhirSinkron!)}';
    }

    final Color warnaLampu = switch (status) {
      StatusServerLokal.terhubung => const Color(0xFF22C55E),
      StatusServerLokal.offlineAntre => const Color(0xFFF59E0B),
      StatusServerLokal.gagalSinkron => const Color(0xFFEF4444),
    };

    void bukaDetail() {
      showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        color: warnaLampu,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: warnaLampu.withValues(alpha: 0.45),
                            blurRadius: 6,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        ringkasan,
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(detail,
                    style: const TextStyle(fontSize: 13.5, color: Warna.redup)),
                if (demo && s.offsetHari > 0) ...[
                  const SizedBox(height: 4),
                  Text('Simulasi tanggal: +${s.offsetHari} hari',
                      style: const TextStyle(
                          fontSize: 12,
                          color: Warna.emas,
                          fontWeight: FontWeight.w700)),
                ],
                const SizedBox(height: 16),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    if (s.siap && !(s.peran?.adalahKantor ?? false))
                      FilledButton.icon(
                        onPressed: s.sedangSinkron
                            ? null
                            : () async {
                                Navigator.pop(ctx);
                                try {
                                  await s.sinkron();
                                  if (context.mounted) {
                                    tampilkanPesan(
                                        context, 'Sinkronisasi berhasil');
                                  }
                                } catch (e) {
                                  if (context.mounted) {
                                    tampilkanPesan(context, '$e', galat: true);
                                  }
                                }
                              },
                        icon: const Icon(Icons.sync_rounded, size: 18),
                        label: const Text('Sinkron Sekarang'),
                      ),
                    if (demo)
                      OutlinedButton.icon(
                        onPressed: () {
                          s.aturSinyal(!s.sinyal);
                          Navigator.pop(ctx);
                        },
                        icon: Icon(
                          s.sinyal
                              ? Icons.signal_cellular_off_rounded
                              : Icons.wifi_rounded,
                          size: 18,
                        ),
                        label: Text(
                            s.sinyal ? 'Simulasikan Offline' : 'Nyalakan Sinyal'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Tooltip(
      message: ringkasan,
      child: InkResponse(
        onTap: onTap ?? bukaDetail,
        radius: 20,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Container(
            width: 14,
            height: 14,
            decoration: BoxDecoration(
              color: warnaLampu,
              shape: BoxShape.circle,
              border: Border.all(
                color: terang ? Colors.white : Colors.white,
                width: 2,
              ),
              boxShadow: [
                BoxShadow(
                  color: warnaLampu.withValues(alpha: 0.55),
                  blurRadius: 5,
                  spreadRadius: 0.5,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Alias kompatibel dengan pemanggilan lama `PilSinyal`.
class PilSinyal extends StatelessWidget {
  final bool terang;
  const PilSinyal({super.key, this.terang = false});

  @override
  Widget build(BuildContext context) => ServerStatusBadge(terang: terang);
}

/// Baris status server lokal di bawah AppBar layar turunan.
class PitaStatus extends StatelessWidget {
  const PitaStatus({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final demo = s.mode == ModeKoneksi.demo;
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: Warna.permukaan,
        border: Border(bottom: BorderSide(color: Warna.garis)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Row(children: [
        const ServerStatusBadge(),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            demo
                ? (s.sinyal
                    ? 'Ketuk lencana untuk simulasi offline'
                    : 'Data aman di HP')
                : s.url,
            style: Theme.of(context).textTheme.bodySmall,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ]),
    );
  }
}

// ============================================================================
// KOMPONEN BERANDA, ERGONOMI LOGISTIK PEGUNUNGAN TENGAH, & STRUK DIGITAL
// ============================================================================

/// Ikon bergambar per barang agar agen cepat memilih komoditas di lapangan.
class IkonBarang extends StatelessWidget {
  final String barangId;
  final double size;
  const IkonBarang(this.barangId, {super.key, this.size = 42});

  static const _ikon = {
    'kopi': (Icons.coffee_rounded, Color(0xFF7C2D12)),
    'kakao': (Icons.spa_rounded, Color(0xFF9A3412)),
    'ubi': (Icons.egg_alt_rounded, Color(0xFF7E22CE)),
    'sayur': (Icons.eco_rounded, Color(0xFF166534)),
    'buahmerah': (Icons.local_florist_rounded, Color(0xFFB91C1C)),
    'madu': (Icons.hive_rounded, Color(0xFFB45309)),
    'beras': (Icons.rice_bowl_rounded, Color(0xFF78350F)),
    'gula': (Icons.view_in_ar_rounded, Color(0xFF0369A1)),
    'minyak': (Icons.water_drop_rounded, Color(0xFFD97706)),
    'garam': (Icons.grain_rounded, Color(0xFF475569)),
    'sabun': (Icons.soap_rounded, Color(0xFF166534)),
    'tepung': (Icons.bakery_dining_rounded, Color(0xFF92400E)),
    'teh': (Icons.emoji_food_beverage_rounded, Color(0xFF15803D)),
  };

  @override
  Widget build(BuildContext context) {
    final (ikon, warna) =
        _ikon[barangId] ?? (Icons.inventory_2_rounded, Warna.redup);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: warna.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(size * 0.28),
        border: Border.all(color: warna.withValues(alpha: 0.2)),
      ),
      child: Icon(ikon, color: warna, size: size * 0.54),
    );
  }
}

/// Kepala layar beranda: memakai `NokenPatternHeader` (Merah Tanah / Kayu Honai
/// dengan pola rajutan Noken), `ServerStatusBadge`, dan ringkasan angka besar.
class KepalaBeranda extends StatelessWidget {
  final String sapaan;
  final String nama;
  final String keterangan;
  final List<(String, String)> angka;
  final Widget? aksi;
  const KepalaBeranda({
    super.key,
    required this.sapaan,
    required this.nama,
    required this.keterangan,
    required this.angka,
    this.aksi,
  });

  @override
  Widget build(BuildContext context) {
    return NokenPatternHeader(
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 12, 22),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Flexible(child: ServerStatusBadge(terang: true)),
              const Spacer(),
              ?aksi,
            ]),
            const SizedBox(height: 14),
            Text(
              sapaan,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.85),
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              nama,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 25,
                fontWeight: FontWeight.w800,
                height: 1.15,
              ),
            ),
            const SizedBox(height: 4),
            Row(children: [
              const Icon(Icons.place_rounded,
                  size: 16, color: Warna.emasMuda),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  keterangan,
                  style: const TextStyle(
                    color: Warna.emasMuda,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ]),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Row(children: [
                for (final (i, (nilai, label)) in angka.indexed) ...[
                  if (i > 0) const SizedBox(width: 10),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 12),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                            color: Colors.white.withValues(alpha: 0.18)),
                      ),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                nilai,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            Text(
                              label,
                              maxLines: 2,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.86),
                                fontSize: 11.5,
                                height: 1.25,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ]),
                    ),
                  ),
                ],
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Peringatan bila data lokal mendekati atau melewati batas offline 7 hari.
class PeringatanOffline extends StatelessWidget {
  const PeringatanOffline({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final h = s.hariTanpaSinkron;
    if (h == null || h < batasOfflineHari - 2) return const SizedBox.shrink();
    final kritis = h >= batasOfflineHari;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Kotak(
        warna: kritis ? Warna.aksenMuda : Warna.kuningMuda,
        garis: kritis ? Warna.aksen : Warna.kuning,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(
            Icons.warning_amber_rounded,
            color: kritis ? Warna.aksen : Warna.emasGelap,
          ),
          const SizedBox(width: 12),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                kritis
                    ? 'Sudah $h hari belum sinkron'
                    : '$h hari belum sinkron, batasnya $batasOfflineHari hari',
                style: const TextStyle(
                    fontWeight: FontWeight.w800, color: Warna.tinta),
              ),
              const SizedBox(height: 2),
              const Text(
                'Sambungkan HP ke Wi-Fi/Hotspot laptop hub kecamatan atau kantor untuk sinkron.',
                style: TextStyle(fontSize: 13, color: Warna.tinta),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Kotak sederhana dengan latar bersih & border halus.
class Kotak extends StatelessWidget {
  final Widget child;
  final Color warna;
  final Color? garis;
  final EdgeInsets padding;
  const Kotak({
    super.key,
    required this.child,
    this.warna = Warna.permukaan,
    this.garis,
    this.padding = const EdgeInsets.all(14),
  });

  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: BoxDecoration(
          color: warna,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: (garis ?? Warna.garis)
                .withValues(alpha: garis == null ? 1 : 0.55),
            width: garis == null ? 1 : 1.25,
          ),
        ),
        child: child,
      );
}

/// Kartu aksi beranda ramah satu tangan (>= 72dp).
/// Jika [utama] = true, memakai Emas Hangat (`#D97706`) agar CTA mencolok di luar ruangan.
class TombolBesar extends StatelessWidget {
  final IconData ikon;
  final String label;
  final String? keterangan;
  final VoidCallback onTap;
  final Color? warna;
  final bool utama;
  final String? lencana;
  const TombolBesar({
    super.key,
    required this.ikon,
    required this.label,
    required this.onTap,
    this.keterangan,
    this.warna,
    this.utama = false,
    this.lencana,
  });

  @override
  Widget build(BuildContext context) {
    final w = warna ?? (utama ? Warna.emas : Warna.utama);
    final fg = utama ? Colors.white : Warna.tinta;
    return Material(
      color: utama ? w : Warna.permukaan,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radiusKartu),
        side: utama ? BorderSide.none : const BorderSide(color: Warna.garis),
      ),
      elevation: utama ? 1.5 : 0,
      shadowColor: w.withValues(alpha: 0.3),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 74),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: utama
                      ? Colors.white.withValues(alpha: 0.2)
                      : w.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(ikon, color: utama ? Colors.white : w, size: 28),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: TextStyle(
                          color: fg,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (keterangan != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          keterangan!,
                          style: TextStyle(
                            color: utama
                                ? Colors.white.withValues(alpha: 0.92)
                                : Warna.redup,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ]),
              ),
              if (lencana != null)
                Container(
                  margin: const EdgeInsets.only(right: 8),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Warna.aksen,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    lencana!,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              Icon(
                Icons.arrow_forward_ios_rounded,
                size: 16,
                color: utama ? Colors.white : Warna.redup,
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Judul seksi dengan kontras tinggi.
class Seksi extends StatelessWidget {
  final String teks;
  final Widget? kanan;
  const Seksi(this.teks, {super.key, this.kanan});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
        child: Row(children: [
          Expanded(
            child: Text(
              teks,
              style: const TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w800,
                color: Warna.tinta,
              ),
            ),
          ),
          ?kanan,
        ]),
      );
}

/// Garis putus-putus untuk rincian struk.
class GarisPutus extends StatelessWidget {
  const GarisPutus({super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: LayoutBuilder(
          builder: (_, c) => Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(
              (c.maxWidth / 8).floor(),
              (_) => Container(width: 4, height: 1.2, color: Colors.black26),
            ),
          ),
        ),
      );
}

/// Tepi bergerigi di bawah struk digital.
class _Gerigi extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    const t = 8.0;
    final p = Path()
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height - t);
    var x = size.width;
    var turun = true;
    while (x > 0) {
      x -= t;
      p.lineTo(x < 0 ? 0 : x, turun ? size.height : size.height - t);
      turun = !turun;
    }
    return p..close();
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

/// Menghitung total berat (kg) untuk satu transaksi agar ditonjolkan pada
/// ergonomi logistik Pegunungan Tengah.
double hitungTotalKg(Transaksi t, MasterData m) {
  final b = m.barangById;
  return t.items.fold<double>(
    0,
    (sum, i) => sum + i.qty * (b[i.barangId]?.kgPerSatuan ?? 0),
  );
}

/// Struk transaksi untuk warga, atau label QR untuk kiriman.
/// Menonjolkan **Nomor Resi**, **Distrik / Kampung Tujuan**, dan **Berat (kg)**
/// dengan tipografi ExtraBold + garis potong `NokenDivider`.
class StrukView extends StatelessWidget {
  final Transaksi t;
  final MasterData m;
  final String? namaPenerima;
  const StrukView(
      {super.key, required this.t, required this.m, this.namaPenerima});

  @override
  Widget build(BuildContext context) {
    final b = m.barangById;
    final k = m.kampungById[t.kampungId];
    final setor = t.jenis == JenisTransaksi.setor;
    final totalKg = hitungTotalKg(t, m);
    final tarif = (k != null && m.tarif.versi == t.tarifVersi)
        ? m.tarif.hitung(t.items, b, k)
        : null;
    const mono =
        TextStyle(fontFamily: 'monospace', fontSize: 13, color: Warna.tinta);
    Widget baris(String a, String val, {bool tebal = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(a,
                style: mono.copyWith(
                    fontWeight: tebal ? FontWeight.bold : FontWeight.normal)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(val,
                  textAlign: TextAlign.right,
                  style: mono.copyWith(
                      fontWeight: tebal ? FontWeight.bold : FontWeight.normal)),
            ),
          ]),
        );

    return DecoratedBox(
      decoration: BoxDecoration(
        boxShadow: [
          BoxShadow(
            color: Warna.honaiGelap.withValues(alpha: 0.14),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipPath(
        clipper: _Gerigi(),
        child: Container(
          color: Colors.white,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Pita atas bermotif rajutan Noken Pegunungan Tengah
              NokenPatternHeader(
                borderRadius: BorderRadius.zero,
                patternOpacity: 0.10,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 20, vertical: 16),
                  child: Column(children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: Warna.emas,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.local_shipping_rounded,
                          color: Colors.white, size: 22),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'KOPERASI PAPUALOGISTIK',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: fontUtama,
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        color: Colors.white,
                        letterSpacing: 0.5,
                      ),
                    ),
                    Text(
                      setor
                          ? 'Bukti Setor Hasil Bumi'
                          : 'Label Kiriman Pegunungan Tengah',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: fontUtama,
                        color: Warna.emasMuda,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ]),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Sorotan 3 informasi krusial logistik pegunungan (ExtraBold)
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Warna.latar,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Warna.garis, width: 1.2),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'NOMOR RESI',
                            style: TextStyle(
                              fontFamily: fontUtama,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Warna.redup,
                              letterSpacing: 0.8,
                            ),
                          ),
                          const SizedBox(height: 2),
                          SelectableText(
                            t.id,
                            style: const TextStyle(
                              fontFamily: fontUtama,
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: Warna.tinta,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(children: [
                            Expanded(
                              flex: 3,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'DISTRIK / KAMPUNG',
                                    style: TextStyle(
                                      fontFamily: fontUtama,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: Warna.redup,
                                      letterSpacing: 0.6,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    k == null
                                        ? t.kampungId
                                        : '${k.nama} · ${k.distrik}',
                                    style: const TextStyle(
                                      fontFamily: fontUtama,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                      color: Warna.honai,
                                    ),
                                  ),
                                  if (k != null)
                                    Text(
                                      'Zona Tarif ${k.zona}',
                                      style: const TextStyle(
                                        fontFamily: fontUtama,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: Warna.redup,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                color: Warna.utamaMuda,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                    color: Warna.honai.withValues(alpha: 0.25)),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  const Text(
                                    'BERAT',
                                    style: TextStyle(
                                      fontFamily: fontUtama,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: Warna.honai,
                                    ),
                                  ),
                                  Text(
                                    '${angka(totalKg, desimal: totalKg % 1 == 0 ? 0 : 1)} kg',
                                    style: const TextStyle(
                                      fontFamily: fontUtama,
                                      fontSize: 20,
                                      fontWeight: FontWeight.w800,
                                      color: Warna.tinta,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ]),
                        ],
                      ),
                    ),
                    const NokenDivider(),
                    DefaultTextStyle(
                      style: mono,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          baris('Waktu', tanggalJam(t.dibuat)),
                          baris(setor ? 'Warga' : 'Toko',
                              namaPenerima ?? (t.wargaId ?? t.tokoId ?? '-')),
                          baris('Agen', t.agenId),
                          const GarisPutus(),
                          for (final i in t.items) ...[
                            Text(
                              b[i.barangId]?.nama ?? i.barangId,
                              style: mono.copyWith(fontWeight: FontWeight.bold),
                            ),
                            baris(
                              '  ${angka(i.qty, desimal: i.qty % 1 == 0 ? 0 : 1)} ${b[i.barangId]?.satuan ?? ''} x ${rupiah(i.harga)}',
                              rupiah(i.nilai),
                            ),
                          ],
                          const GarisPutus(),
                          baris('Nilai barang', rupiah(t.nilaiBarang)),
                          baris(setor ? 'Tarif angkut (-)' : 'Tarif angkut (+)',
                              rupiah(t.tarif)),
                          if (tarif != null)
                            Text(
                              '  ${tarif.penjelasan}',
                              style: mono.copyWith(
                                  fontSize: 11, color: Warna.redup),
                            ),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 10),
                            decoration: BoxDecoration(
                              color: Warna.hijauMuda,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                  color: Warna.hijau.withValues(alpha: 0.3)),
                            ),
                            child: baris(
                              setor ? 'DIBAYAR KE WARGA' : 'TAGIHAN TOKO',
                              rupiah(t.total),
                              tebal: true,
                            ),
                          ),
                          if (setor)
                            const Padding(
                              padding: EdgeInsets.only(top: 6),
                              child: Text(
                                'Dibayar lewat batch harian koperasi.',
                                style: TextStyle(
                                    fontSize: 11, color: Warna.redup),
                              ),
                            ),
                        ],
                      ),
                    ),
                    // Garis potong bermotif Noken sebelum QR
                    const NokenDivider(
                      padding: EdgeInsets.symmetric(vertical: 12),
                    ),
                    Center(
                      child: QrImageView(
                        data: t.kodeQr,
                        size: 156,
                        backgroundColor: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      setor
                          ? 'Simpan struk ini. QR dipakai untuk menelusuri transaksi.'
                          : 'Tempel label pada karung/kardus. Toko memindai QR saat barang tiba.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: fontUtama,
                        fontSize: 12,
                        color: Warna.redup,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

void tampilkanPesan(BuildContext context, String pesan, {bool galat = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Row(children: [
        Icon(
          galat ? Icons.error_outline : Icons.check_circle_outline,
          color: Colors.white,
        ),
        const SizedBox(width: 10),
        Expanded(child: Text(pesan)),
      ]),
      backgroundColor: galat ? Warna.aksen : Warna.hijau,
      duration: Duration(seconds: galat ? 6 : 3),
    ));
}

/// Lencana kecil ber-kontras tinggi.
class Lencana extends StatelessWidget {
  final String teks;
  final Color warna;
  const Lencana(this.teks, {super.key, this.warna = Warna.redup});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: warna.withValues(alpha: 0.13),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: warna.withValues(alpha: 0.25)),
        ),
        child: Text(
          teks,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w800,
            color: warna,
          ),
        ),
      );
}

/// Lencana "Tersimpan di HP" untuk catatan yang belum terkirim ke server.
class LencanaAntre extends StatelessWidget {
  const LencanaAntre({super.key});
  @override
  Widget build(BuildContext context) =>
      const Lencana('Di HP', warna: Warna.emasGelap);
}
