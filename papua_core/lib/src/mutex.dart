import 'dart:async';
import 'dart:collection';

/// Antrean kunci penulisan asinkron (FIFO async write mutex) agar operasi
/// sinkronisasi atau mutasi state serentak dari banyak perangkat tidak
/// saling menimpa saat menulis ke memori maupun disk.
class AsyncMutex {
  final Queue<Completer<void>> _antrean = Queue<Completer<void>>();
  bool _terkunci = false;

  bool get terkunci => _terkunci;
  int get jumlahMenunggu => _antrean.length;

  /// Menjalankan [aksi] secara eksklusif (hanya 1 penulis pada satu waktu).
  Future<T> jalankan<T>(FutureOr<T> Function() aksi) async {
    if (_terkunci) {
      final c = Completer<void>();
      _antrean.addLast(c);
      await c.future;
    } else {
      _terkunci = true;
    }
    try {
      return await aksi();
    } finally {
      if (_antrean.isNotEmpty) {
        final berikut = _antrean.removeFirst();
        berikut.complete();
      } else {
        _terkunci = false;
      }
    }
  }
}
