/// Format angka dan tanggal Indonesia tanpa dependensi tambahan.
String rupiah(num n) {
  final neg = n < 0;
  final s = n.abs().round().toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write('.');
    buf.write(s[i]);
  }
  return '${neg ? '-' : ''}Rp$buf';
}

const _bulan = [
  'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
  'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
];

String tanggal(DateTime d) => '${d.day} ${_bulan[d.month - 1]} ${d.year}';

String jam(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}.${d.minute.toString().padLeft(2, '0')}';

String tanggalJam(DateTime d) => '${tanggal(d)}, ${jam(d)}';

String angka(num n, {int desimal = 0}) {
  final s = n.toStringAsFixed(desimal);
  return s.replaceAll('.', ',');
}

/// "3 hari lalu", "2 jam lalu", "baru saja".
String sejak(DateTime dulu, DateTime kini) {
  final d = kini.difference(dulu);
  if (d.inDays >= 1) return '${d.inDays} hari lalu';
  if (d.inHours >= 1) return '${d.inHours} jam lalu';
  if (d.inMinutes >= 1) return '${d.inMinutes} menit lalu';
  return 'baru saja';
}
