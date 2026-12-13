import 'dart:typed_data';

import 'printer_lan_stub.dart'
    if (dart.library.io) 'printer_lan_io.dart' as impl;

/// Mengirim payload ESC/POS ke printer thermal jaringan lokal (Wi-Fi/LAN TCP :9100).
Future<void> kirimEscPosKePrinter(String host, int port, Uint8List data) =>
    impl.kirimEscPosKePrinter(host, port, data);
