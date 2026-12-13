import 'format.dart';
import 'models.dart';

/// Formula tarif angkut yang sama untuk semua agen (tarif transparan):
///
///   tarif = biaya tetap + (berat dibulatkan ke atas, kg) x tarif per kg zona
class TarifVersi {
  final int versi;
  final DateTime berlakuMulai;
  final int biayaTetap;

  /// Tarif per kg menurut zona kampung (1, 2, 3).
  final Map<int, int> perKg;
  final String dibuatOleh;

  const TarifVersi({
    required this.versi,
    required this.berlakuMulai,
    required this.biayaTetap,
    required this.perKg,
    this.dibuatOleh = 'Pengurus',
  });

  RincianTarif hitung(List<ItemTransaksi> items, Map<String, Barang> barang,
      Kampung kampung) {
    final kg = items.fold<double>(0, (s, i) {
      if (!i.qty.isFinite || i.qty <= 0) return s;
      return s + i.qty * (barang[i.barangId]?.kgPerSatuan ?? 0);
    });
    final kgBulat = kg <= 0 ? 0 : kg.ceil();
    final perKgZona =
        perKg[kampung.zona] ?? (perKg.isEmpty ? 0 : perKg.values.last);
    final total = kgBulat == 0 ? 0 : biayaTetap + kgBulat * perKgZona;
    return RincianTarif(
      versi: versi,
      beratKg: kg,
      beratDitagih: kgBulat,
      zona: kampung.zona,
      perKg: perKgZona,
      biayaTetap: biayaTetap,
      total: total,
    );
  }

  Map<String, Object?> toJson() => {
        'versi': versi,
        'berlakuMulai': berlakuMulai.toIso8601String(),
        'biayaTetap': biayaTetap,
        'perKg': perKg.map((k, v) => MapEntry('$k', v)),
        'dibuatOleh': dibuatOleh,
      };
  factory TarifVersi.fromJson(Map<String, Object?> j) {
    final rawPerKg = j['perKg'];
    if (rawPerKg is! Map) {
      throw const FormatException('Field "perKg" harus berupa map zona -> tarif');
    }
    final parsedPerKg = <int, int>{};
    for (final e in rawPerKg.entries) {
      final zona = int.tryParse('${e.key}');
      final nilai = e.value;
      if (zona == null || nilai is! num || !nilai.isFinite) {
        throw const FormatException('Isi "perKg" tidak valid');
      }
      parsedPerKg[zona] = nilai.round();
    }
    final versi = j['versi'];
    final biayaTetap = j['biayaTetap'];
    final berlaku = j['berlakuMulai'];
    if (versi is! num || biayaTetap is! num || berlaku is! String) {
      throw const FormatException('Data TarifVersi tidak lengkap');
    }
    return TarifVersi(
      versi: versi.round(),
      berlakuMulai: DateTime.parse(berlaku),
      biayaTetap: biayaTetap.round(),
      perKg: parsedPerKg,
      dibuatOleh: j['dibuatOleh'] as String? ?? 'Pengurus',
    );
  }
}

class RincianTarif {
  final int versi;
  final double beratKg;
  final int beratDitagih;
  final int zona;
  final int perKg;
  final int biayaTetap;
  final int total;

  const RincianTarif({
    required this.versi,
    required this.beratKg,
    required this.beratDitagih,
    required this.zona,
    required this.perKg,
    required this.biayaTetap,
    required this.total,
  });

  /// Kalimat formula yang dicetak di struk, agar warga bisa memeriksa.
  String get penjelasan => total == 0
      ? 'Belum ada barang'
      : '${rupiah(biayaTetap)} + $beratDitagih kg x ${rupiah(perKg)} (zona $zona) = ${rupiah(total)}';
}
