import 'dart:io';
import 'dart:typed_data';

final _polaHost = RegExp(r'^[A-Za-z0-9._-]{1,120}$');

/// Mengirim perintah biner ESC/POS langsung ke printer thermal Wi-Fi/LAN lokal.
Future<void> kirimEscPosKePrinter(String host, int port, Uint8List data) async {
  final h = host.trim();
  if (!_polaHost.hasMatch(h)) {
    throw const FormatException(
        'Alamat IP printer tidak valid (contoh: 192.168.43.100)');
  }
  if (port < 1 || port > 65535) {
    throw const FormatException('Port printer harus antara 1 dan 65535');
  }
  final socket = await Socket.connect(
    h,
    port,
    timeout: const Duration(seconds: 5),
  );
  try {
    socket.add(data);
    await socket.flush();
  } finally {
    await socket.close();
  }
}
