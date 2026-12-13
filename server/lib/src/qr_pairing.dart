import 'dart:convert';

import 'package:qr/qr.dart';

/// Membuat payload JSON standar QR Pairing: `{"url":"http://<IP>:8080"}`.
String buatPayloadPairing(String url) => jsonEncode({'url': url.trim()});

/// Mem-parsing hasil pindai QR Pairing (JSON `{"url":"..."}` atau URL `http(s)://...`).
/// Mengembalikan URL bersih tanpa garis miring akhir, atau `null` jika tidak valid.
String? parsePayloadPairing(String raw) {
  final teks = raw.trim();
  if (teks.isEmpty) return null;
  String? kandidat;
  if (teks.startsWith('{')) {
    try {
      final decoded = jsonDecode(teks);
      if (decoded is Map && decoded['url'] is String) {
        kandidat = (decoded['url'] as String).trim();
      }
    } catch (_) {
      return null;
    }
  } else {
    kandidat = teks;
  }
  if (kandidat == null || kandidat.isEmpty) return null;
  final uri = Uri.tryParse(kandidat);
  if (uri == null ||
      (uri.scheme != 'http' && uri.scheme != 'https') ||
      uri.host.isEmpty) {
    return null;
  }
  return kandidat.endsWith('/')
      ? kandidat.substring(0, kandidat.length - 1)
      : kandidat;
}

QrImage _buatMatriksQr(String data) {
  final qr = QrCode.fromData(
    data: data,
    errorCorrectLevel: QrErrorCorrectLevel.M,
  );
  return QrImage(qr);
}

/// Merender QR Code dalam bentuk ASCII/Unicode half-block agar ringkas dan
/// mudah dipindai kamera HP langsung dari terminal laptop.
String renderAsciiQr(String data) {
  final img = _buatMatriksQr(data);
  final n = img.moduleCount;
  const pad = 2;
  final total = n + pad * 2;
  bool gelap(int x, int y) {
    final mx = x - pad;
    final my = y - pad;
    if (mx < 0 || my < 0 || mx >= n || my >= n) return false;
    return img.isDark(my, mx);
  }

  final buf = StringBuffer();
  for (var y = 0; y < total; y += 2) {
    for (var x = 0; x < total; x++) {
      final atas = gelap(x, y);
      final bawah = y + 1 < total ? gelap(x, y + 1) : false;
      if (atas && bawah) {
        buf.write('█');
      } else if (atas && !bawah) {
        buf.write('▀');
      } else if (!atas && bawah) {
        buf.write('▄');
      } else {
        buf.write(' ');
      }
    }
    buf.writeln();
  }
  return buf.toString();
}

/// Merender QR Code sebagai SVG tajam tanpa dependensi eksternal.
String renderSvgQr(String data, {int ukuran = 280}) {
  final img = _buatMatriksQr(data);
  final n = img.moduleCount;
  const pad = 3;
  final total = n + pad * 2;
  final rects = StringBuffer();
  for (var y = 0; y < n; y++) {
    for (var x = 0; x < n; x++) {
      if (img.isDark(y, x)) {
        rects.write('<rect x="${x + pad}" y="${y + pad}" width="1" height="1"/>');
      }
    }
  }
  return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 $total $total" '
      'width="$ukuran" height="$ukuran" shape-rendering="crispEdges">'
      '<rect width="$total" height="$total" fill="#FFFFFF"/>'
      '<g fill="#111827">$rects</g></svg>';
}

String _escHtml(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

/// Halaman HTML ringan untuk `GET /pairing` yang menampilkan QR Code besar di browser laptop.
String buatHalamanPairingHtml(
  String url, {
  List<String> alternatif = const [],
}) {
  final payload = buatPayloadPairing(url);
  final svg = renderSvgQr(payload, ukuran: 320);
  final altItems = alternatif
      .where((u) => u != url)
      .map((u) => '<li><code>${_escHtml(u)}</code></li>')
      .join();
  return '''<!DOCTYPE html>
<html lang="id">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>QR Pairing — PapuaLogistik Digital</title>
  <style>
    body { font-family: system-ui, -apple-system, sans-serif; background: #F5F2EB; color: #1E293B; margin: 0; display: grid; place-items: center; min-height: 100vh; padding: 20px; }
    .card { background: #FFFFFF; border-radius: 20px; padding: 28px 32px; max-width: 440px; width: 100%; text-align: center; box-shadow: 0 12px 32px rgba(0,0,0,0.08); }
    h1 { margin: 0 0 6px; font-size: 22px; color: #14532D; }
    p { margin: 0 0 18px; font-size: 14px; color: #475569; }
    .qr { display: inline-block; padding: 14px; border: 2px solid #E2E8F0; border-radius: 16px; background: #FFF; }
    .url { margin-top: 16px; padding: 10px 14px; background: #F1F5F9; border-radius: 10px; font-family: monospace; font-size: 15px; font-weight: 700; word-break: break-all; }
    .alt { margin-top: 14px; text-align: left; font-size: 13px; color: #64748B; }
    .alt ul { margin: 6px 0 0; padding-left: 18px; }
  </style>
</head>
<body>
  <div class="card">
    <h1>PapuaLogistik Digital</h1>
    <p>Buka aplikasi di HP Android &rarr; ketuk <b>Pindai QR Server Laptop</b> untuk terhubung otomatis.</p>
    <div class="qr">$svg</div>
    <div class="url">${_escHtml(url)}</div>
    ${altItems.isNotEmpty ? '<div class="alt">Alamat IP alternatif laptop:<ul>$altItems</ul></div>' : ''}
  </div>
</body>
</html>''';
}
