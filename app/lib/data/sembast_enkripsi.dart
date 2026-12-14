import 'dart:convert';

import 'package:papua_core/papua_core.dart';
import 'package:sembast/sembast.dart';

/// Codec enkripsi terautentikasi (Encrypt-then-MAC: SHA-256-CTR + HMAC-SHA256)
/// untuk Sembast agar seluruh data lokal di HP (PII warga, token sesi, hash PIN,
/// kunci estafet, dan outbox transaksi) tersimpan dalam bentuk ciphertext di disk.
SembastCodec buatSembastCodecTerenkripsi(String kunciRahasia) {
  final enk = EnkripsiLokal.dariKunci(kunciRahasia);
  return SembastCodec(
    signature: 'plg-enc-v1',
    codec: _CodecJsonTerenkripsi(enk),
  );
}

class _CodecJsonTerenkripsi extends Codec<Object?, String> {
  final EnkripsiLokal _enk;
  _CodecJsonTerenkripsi(this._enk);

  @override
  Converter<String, Object?> get decoder => _Dekoder(_enk);

  @override
  Converter<Object?, String> get encoder => _Enkoder(_enk);
}

class _Enkoder extends Converter<Object?, String> {
  final EnkripsiLokal _enk;
  const _Enkoder(this._enk);

  @override
  String convert(Object? input) => _enk.enkripsiTeks(jsonEncode(input));
}

class _Dekoder extends Converter<String, Object?> {
  final EnkripsiLokal _enk;
  const _Dekoder(this._enk);

  @override
  Object? convert(String input) => jsonDecode(_enk.dekripsiTeks(input));
}
