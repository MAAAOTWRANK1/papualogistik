import 'package:flutter/material.dart';

/// Palet "Lembah Pegunungan Tengah" (Lembah Baliem / Wamena):
/// - Primary      : Merah Tanah Pegunungan / Kayu Honai (`#7C2D12`)
/// - Accent / CTA : Emas Hangat (`#D97706`) untuk tombol aksi utama
/// - Secondary    : Hijau Lembah (`#166534`) untuk selesai / terima / server terhubung
/// - Background   : Putih Kabut Pagi (`#FAF9F6`) + Kartu Putih (`#FFFFFF`)
/// - Border       : Abu Batu Halus (`#E7E5E4`)
/// - Teks         : Arang Pekat (`#1C1917`) kontras tinggi untuk lapangan outdoor
abstract final class Warna {
  /// Primary: Merah Tanah Pegunungan / Kayu Honai.
  static const utama = Color(0xFF7C2D12);
  static const utamaGelap = Color(0xFF541D0B);
  static const utamaMuda = Color(0xFFF6EBE6);

  /// Alias tematik Pegunungan Tengah.
  static const honai = Color(0xFF7C2D12);
  static const honaiGelap = Color(0xFF541D0B);

  /// Accent / CTA: Emas Hangat agar mencolok di luar ruangan.
  static const emas = Color(0xFFD97706);
  static const emasGelap = Color(0xFFB45309);
  static const emasMuda = Color(0xFFFEF3C7);

  /// Secondary: Hijau Lembah untuk transaksi selesai, barang diterima, server aktif.
  static const lembah = Color(0xFF166534);
  static const hijau = Color(0xFF166534);
  static const hijauMuda = Color(0xFFDCFCE7);

  /// Status galat / gagal sinkron / pembatalan.
  static const aksen = Color(0xFFDC2626);
  static const aksenMuda = Color(0xFFFEE2E2);

  /// Status offline / antre sinkron (oranye/amber kontras tinggi).
  static const kuning = Color(0xFFD97706);
  static const kuningMuda = Color(0xFFFEF3C7);

  /// Permukaan bersih & teks kontras maksimal.
  static const latar = Color(0xFFFAF9F6); // Putih Kabut Pagi
  static const permukaan = Color(0xFFFFFFFF);
  static const tinta = Color(0xFF1C1917);
  static const redup = Color(0xFF57534E);
  static const garis = Color(0xFFE7E5E4);
}

const fontUtama = 'PlusJakartaSans';
const radiusKartu = 18.0;

ThemeData buatTema() {
  const skema = ColorScheme(
    brightness: Brightness.light,
    primary: Warna.utama,
    onPrimary: Colors.white,
    primaryContainer: Warna.utamaMuda,
    onPrimaryContainer: Warna.utamaGelap,
    secondary: Warna.hijau,
    onSecondary: Colors.white,
    secondaryContainer: Warna.hijauMuda,
    onSecondaryContainer: Color(0xFF14532D),
    tertiary: Warna.emas,
    onTertiary: Colors.white,
    tertiaryContainer: Warna.emasMuda,
    onTertiaryContainer: Color(0xFF78350F),
    error: Warna.aksen,
    onError: Colors.white,
    errorContainer: Warna.aksenMuda,
    onErrorContainer: Color(0xFF7F1D1D),
    surface: Warna.permukaan,
    onSurface: Warna.tinta,
    surfaceContainerHighest: Color(0xFFF3F1EC),
    onSurfaceVariant: Warna.redup,
    outline: Warna.garis,
    outlineVariant: Color(0xFFD6D3D1),
    shadow: Color(0x1F1C1917),
    scrim: Color(0x661C1917),
    inverseSurface: Warna.tinta,
    onInverseSurface: Warna.latar,
    inversePrimary: Warna.emasMuda,
  );

  final teks = Typography.blackMountainView
      .apply(
        fontFamily: fontUtama,
        bodyColor: Warna.tinta,
        displayColor: Warna.tinta,
      )
      .copyWith(
        headlineMedium: const TextStyle(
          fontFamily: fontUtama,
          fontSize: 25,
          fontWeight: FontWeight.w800,
          height: 1.18,
          letterSpacing: -0.3,
          color: Warna.tinta,
        ),
        titleLarge: const TextStyle(
          fontFamily: fontUtama,
          fontSize: 20,
          fontWeight: FontWeight.w800,
          color: Warna.tinta,
        ),
        titleMedium: const TextStyle(
          fontFamily: fontUtama,
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: Warna.tinta,
        ),
        bodyMedium: const TextStyle(
          fontFamily: fontUtama,
          fontSize: 14.5,
          height: 1.42,
          color: Warna.tinta,
        ),
        bodySmall: const TextStyle(
          fontFamily: fontUtama,
          fontSize: 13,
          height: 1.35,
          color: Warna.redup,
        ),
      );

  final bentukTombol = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(14),
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: skema,
    fontFamily: fontUtama,
    textTheme: teks,
    scaffoldBackgroundColor: Warna.latar,
    splashFactory: InkRipple.splashFactory,
    appBarTheme: const AppBarTheme(
      backgroundColor: Warna.utama,
      foregroundColor: Colors.white,
      iconTheme: IconThemeData(color: Colors.white),
      actionsIconTheme: IconThemeData(color: Colors.white),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 1,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: fontUtama,
        fontSize: 19,
        fontWeight: FontWeight.w800,
        color: Colors.white,
      ),
    ),
    cardTheme: CardThemeData(
      color: Warna.permukaan,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radiusKartu),
        side: const BorderSide(color: Warna.garis),
      ),
    ),
    dividerTheme: const DividerThemeData(
      color: Warna.garis,
      thickness: 1,
      space: 1,
    ),
    listTileTheme: const ListTileThemeData(
      iconColor: Warna.utama,
      minVerticalPadding: 10,
      titleTextStyle: TextStyle(
        fontFamily: fontUtama,
        fontSize: 15.5,
        fontWeight: FontWeight.w700,
        color: Warna.tinta,
      ),
      subtitleTextStyle: TextStyle(
        fontFamily: fontUtama,
        fontSize: 13,
        color: Warna.redup,
      ),
    ),
    // Tombol CTA utama: Emas Hangat, tinggi minimal 52dp untuk operasi satu tangan.
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Warna.emas,
        foregroundColor: Colors.white,
        disabledBackgroundColor: const Color(0xFFE7E5E4),
        disabledForegroundColor: Warna.redup,
        minimumSize: const Size(64, 52),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        shape: bentukTombol,
        textStyle: const TextStyle(
          fontFamily: fontUtama,
          fontSize: 16,
          fontWeight: FontWeight.w800,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 50),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        shape: bentukTombol,
        foregroundColor: Warna.utama,
        backgroundColor: Warna.permukaan,
        side: const BorderSide(color: Warna.garis, width: 1.25),
        textStyle: const TextStyle(
          fontFamily: fontUtama,
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: Warna.utama,
        minimumSize: const Size(48, 48),
        textStyle: const TextStyle(
          fontFamily: fontUtama,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Warna.permukaan,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      labelStyle: const TextStyle(color: Warna.redup, fontWeight: FontWeight.w600),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Warna.garis),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Warna.garis, width: 1.2),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Warna.utama, width: 2),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Warna.tinta,
      contentTextStyle: const TextStyle(
        fontFamily: fontUtama,
        color: Colors.white,
        fontSize: 14,
        fontWeight: FontWeight.w600,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Warna.permukaan,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      titleTextStyle: const TextStyle(
        fontFamily: fontUtama,
        fontSize: 20,
        fontWeight: FontWeight.w800,
        color: Warna.tinta,
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Warna.permukaan,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Warna.permukaan,
      surfaceTintColor: Colors.transparent,
      indicatorColor: Warna.utamaMuda,
      elevation: 0,
      height: 68,
      labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
            fontFamily: fontUtama,
            fontSize: 12,
            fontWeight:
                s.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w600,
            color:
                s.contains(WidgetState.selected) ? Warna.utama : Warna.redup,
          )),
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(
            color:
                s.contains(WidgetState.selected) ? Warna.utama : Warna.redup,
          )),
    ),
    navigationRailTheme: const NavigationRailThemeData(
      backgroundColor: Warna.permukaan,
      indicatorColor: Warna.utamaMuda,
      selectedIconTheme: IconThemeData(color: Warna.utama),
      unselectedIconTheme: IconThemeData(color: Warna.redup),
      selectedLabelTextStyle: TextStyle(
        fontFamily: fontUtama,
        fontWeight: FontWeight.w800,
        color: Warna.utama,
        fontSize: 12,
      ),
      unselectedLabelTextStyle: TextStyle(
        fontFamily: fontUtama,
        color: Warna.redup,
        fontSize: 12,
      ),
    ),
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      side: const BorderSide(color: Warna.garis),
      labelStyle: const TextStyle(
        fontFamily: fontUtama,
        fontWeight: FontWeight.w600,
        color: Warna.tinta,
      ),
      selectedColor: Warna.aksenMuda,
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: Warna.emas,
      foregroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    switchTheme: SwitchThemeData(
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Warna.hijau : Warna.garis,
      ),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: Warna.emas,
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        minimumSize: const Size(64, 50),
        selectedBackgroundColor: Warna.utama,
        selectedForegroundColor: Colors.white,
        foregroundColor: Warna.tinta,
        side: const BorderSide(color: Warna.garis),
        textStyle: const TextStyle(
          fontFamily: fontUtama,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );
}
