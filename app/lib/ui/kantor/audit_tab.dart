import 'package:flutter/material.dart';
import 'package:papua_core/papua_core.dart';

import '../umum/widgets.dart';
import 'kantor_home.dart';

/// Petugas mutu: audit trail (hanya bisa ditambah, tidak bisa diubah).
class AuditTab extends StatefulWidget {
  const AuditTab({super.key});
  @override
  State<AuditTab> createState() => _AuditTabState();
}

class _AuditTabState extends State<AuditTab> {
  String _filter = '';

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Pemuat<List<LogAudit>>(
      muat: () => s.cloudApi.audit(batas: 300),
      builder: (context, log, _) {
        final q = _filter.toLowerCase();
        final tampil = log
            .where((l) =>
                q.isEmpty ||
                '${l.aksi} ${l.siapa} ${l.detail} ${l.perangkat}'
                    .toLowerCase()
                    .contains(q))
            .toList();
        return ListView(padding: const EdgeInsets.all(16), children: [
          TextField(
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Cari aksi, agen, ID transaksi, atau PIN',
            ),
            onChanged: (v) => setState(() => _filter = v),
          ),
          const SizedBox(height: 8),
          Text('${tampil.length} catatan audit (terbaru di atas)',
              style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 6),
          for (final l in tampil)
            ListTile(
              dense: true,
              leading: Icon(
                switch (l.aksi) {
                  'TOLAK' ||
                  'BATCH DITOLAK' ||
                  'SENGKETA TUNAI' ||
                  'LOGIN GAGAL' ||
                  'NONAKTIFKAN AGEN' ||
                  'NONAKTIFKAN TOKO' ||
                  'NONAKTIFKAN BARANG' ||
                  'NONAKTIFKAN KAMPUNG' =>
                    Icons.block,
                  'DUPLIKAT' => Icons.copy_all,
                  'SMS' => Icons.sms,
                  'BATAL' => Icons.undo,
                  'TARIF BARU' => Icons.price_change,
                  'ATUR PIN' || 'KLAIM KANTOR' => Icons.lock_rounded,
                  'MASUK PERANGKAT' => Icons.verified_user_rounded,
                  'BACKUP DATA' => Icons.backup_rounded,
                  'PULIHKAN BACKUP' => Icons.restore_rounded,
                  'STOK MASUK' ||
                  'STOK KELUAR' ||
                  'STOK PENYESUAIAN' ||
                  'BATAS STOK' =>
                    Icons.inventory_2_rounded,
                  'SINKRON' => Icons.sync,
                  _ => Icons.circle,
                },
                color: (l.aksi == 'TOLAK' ||
                        l.aksi == 'BATCH DITOLAK' ||
                        l.aksi == 'LOGIN GAGAL' ||
                        l.aksi.startsWith('NONAKTIFKAN'))
                    ? Warna.aksen
                    : Warna.utama,
                size: 20,
              ),
              title: Text('${l.aksi} · ${l.detail}'),
              subtitle: Text('${tanggalJam(l.waktu)} · ${l.siapa}'
                  '${l.perangkat == null ? '' : ' · ${l.perangkat}'}'),
            ),
        ]);
      },
    );
  }
}
