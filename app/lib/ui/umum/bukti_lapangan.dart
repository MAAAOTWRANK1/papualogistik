import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:papua_core/papua_core.dart';

import 'widgets.dart';

/// Kartu opsional bukti fisik lapangan (foto bukti timbangan/muatan terkompresi
/// maksimal ~150 KB / 1024px JPEG + koordinat GPS offline).
/// Bersifat *graceful*: transaksi tetap dapat disimpan jika GPS/foto tidak tersedia.
class KartuBuktiLapangan extends StatefulWidget {
  final String? fotoBase64;
  final KoordinatGps? gps;
  final ValueChanged<String?> onFotoChanged;
  final ValueChanged<KoordinatGps?> onGpsChanged;

  const KartuBuktiLapangan({
    super.key,
    required this.fotoBase64,
    required this.gps,
    required this.onFotoChanged,
    required this.onGpsChanged,
  });

  @override
  State<KartuBuktiLapangan> createState() => _KartuBuktiLapanganState();
}

class _KartuBuktiLapanganState extends State<KartuBuktiLapangan> {
  final _picker = ImagePicker();
  bool _ambilFoto = false;
  bool _ambilGps = false;
  String? _infoGps;

  Future<void> _tangkapFoto() async {
    setState(() => _ambilFoto = true);
    try {
      final file = await _picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 65,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (bytes.length > batasUkuranFotoByte) {
        if (mounted) {
          tampilkanPesan(
            context,
            'Ukuran foto terlalu besar (${(bytes.length / 1024).round()} KB). Coba foto ulang.',
            galat: true,
          );
        }
        return;
      }
      final b64 = sanitasiFotoBase64(base64Encode(bytes));
      if (b64 != null) {
        widget.onFotoChanged(b64);
      }
    } catch (_) {
      if (mounted) {
        tampilkanPesan(
          context,
          'Kamera tidak tersedia. Transaksi tetap bisa disimpan tanpa foto.',
        );
      }
    } finally {
      if (mounted) setState(() => _ambilFoto = false);
    }
  }

  Future<void> _tangkapGps() async {
    setState(() {
      _ambilGps = true;
      _infoGps = null;
    });
    try {
      final aktif = await Geolocator.isLocationServiceEnabled();
      if (!aktif) {
        setState(() => _infoGps = 'GPS mati — transaksi tetap bisa disimpan.');
        return;
      }
      var izin = await Geolocator.checkPermission();
      if (izin == LocationPermission.denied) {
        izin = await Geolocator.requestPermission();
      }
      if (izin == LocationPermission.denied ||
          izin == LocationPermission.deniedForever) {
        setState(() => _infoGps = 'Izin lokasi ditolak — dilewati.');
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 8),
        ),
      );
      final k = KoordinatGps(
        lat: pos.latitude,
        lng: pos.longitude,
        akurasi: pos.accuracy,
      ).sanitasi();
      widget.onGpsChanged(k);
    } catch (_) {
      if (mounted) {
        setState(() =>
            _infoGps = 'Sinyal GPS belum didapat — transaksi tetap bisa disimpan.');
      }
    } finally {
      if (mounted) setState(() => _ambilGps = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final foto = widget.fotoBase64;
    final gps = widget.gps;
    final ukuranKb =
        foto == null ? 0 : ((foto.length * 3) / 4 / 1024).round();
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Row(children: [
              Icon(Icons.verified_outlined, size: 18, color: Warna.utama),
              SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Bukti Fisik Lapangan (Opsional)',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                ),
              ),
            ]),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: _ambilFoto ? null : _tangkapFoto,
                  icon: _ambilFoto
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : Icon(
                          foto != null
                              ? Icons.check_circle_rounded
                              : Icons.camera_alt_rounded,
                          size: 16,
                        ),
                  label: Flexible(
                    child: Text(
                      foto != null ? 'Foto ($ukuranKb KB)' : 'Foto Bukti',
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: _ambilGps ? null : _tangkapGps,
                  icon: _ambilGps
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : Icon(
                          gps != null
                              ? Icons.my_location_rounded
                              : Icons.location_on_outlined,
                          size: 16,
                        ),
                  label: Flexible(
                    child: Text(
                      gps != null ? 'GPS Terkunci' : 'Tag GPS',
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                  ),
                ),
              ),
            ]),
            if (gps != null) ...[
              const SizedBox(height: 6),
              Text(
                'Koordinat: ${gps.lat.toStringAsFixed(5)}, ${gps.lng.toStringAsFixed(5)}'
                '${gps.akurasi != null ? ' (±${gps.akurasi!.round()} m)' : ''}',
                style: const TextStyle(fontSize: 12, color: Warna.hijau),
              ),
            ],
            if (_infoGps != null) ...[
              const SizedBox(height: 6),
              Text(
                _infoGps!,
                style: const TextStyle(fontSize: 12, color: Warna.redup),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
