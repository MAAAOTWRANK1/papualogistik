import 'package:flutter/material.dart';
import 'package:papua_core/papua_core.dart';

import '../umum/widgets.dart';

/// Daftar warga dampingan agen. Dengan [pilih], mengembalikan warga terpilih.
class WargaScreen extends StatefulWidget {
  final bool pilih;
  const WargaScreen({super.key, this.pilih = false});

  @override
  State<WargaScreen> createState() => _WargaScreenState();
}

class _WargaScreenState extends State<WargaScreen> {
  String _cari = '';

  Future<void> _daftar() async {
    final s = AppScope.of(context);
    final w = await showDialog<Warga>(
      context: context,
      builder: (_) => AppScope(state: s, child: const _FormWarga()),
    );
    if (w != null && mounted) {
      tampilkanPesan(context, '${w.nama} terdaftar, akan dikirim saat sinkron');
      if (widget.pilih) Navigator.pop(context, w);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final m = s.master!;
    final q = _cari.toLowerCase();
    final daftar = s.warga
        .where((w) =>
            q.isEmpty ||
            w.nama.toLowerCase().contains(q) ||
            w.id.toLowerCase().contains(q))
        .toList();
    return Scaffold(
      appBar:
          AppBar(title: Text(widget.pilih ? 'Pilih warga' : 'Warga dampingan')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _daftar,
        icon: const Icon(Icons.person_add),
        label: const Text('Warga baru'),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Cari nama atau nomor kartu warga',
            ),
            onChanged: (v) => setState(() => _cari = v),
          ),
        ),
        Expanded(
          child: daftar.isEmpty
              ? const Center(child: Text('Tidak ada warga yang cocok'))
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 88),
                  itemCount: daftar.length,
                  itemBuilder: (_, i) {
                    final w = daftar[i];
                    return ListTile(
                      leading: CircleAvatar(
                          backgroundColor: Warna.utamaMuda,
                          foregroundColor: Warna.utama,
                          child: Text(w.nama.isEmpty ? '?' : w.nama[0],
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700))),
                      title: Text(w.nama),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                              '${m.kampungById[w.kampungId]?.nama ?? w.kampungId} · ${w.id}'),
                          if (w.komitmenPrivasi != null)
                            const Padding(
                              padding: EdgeInsets.only(top: 2),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.verified_user_outlined,
                                      size: 13, color: Warna.utama),
                                  SizedBox(width: 4),
                                  Text('Identitas Terlindungi',
                                      style: TextStyle(
                                          fontSize: 11,
                                          color: Warna.utama,
                                          fontWeight: FontWeight.w600)),
                                ],
                              ),
                            ),
                        ],
                      ),
                      trailing: s.belumTerkirim(w.id)
                          ? const LencanaAntre()
                          : (widget.pilih
                              ? const Icon(Icons.chevron_right)
                              : null),
                      onTap: widget.pilih ? () => Navigator.pop(context, w) : null,
                    );
                  },
                ),
        ),
      ]),
    );
  }
}

class _FormWarga extends StatefulWidget {
  const _FormWarga();
  @override
  State<_FormWarga> createState() => _FormWargaState();
}

class _FormWargaState extends State<_FormWarga> {
  final _nama = TextEditingController();
  final _hp = TextEditingController();
  String? _kampung;
  bool _setuju = false;

  @override
  void dispose() {
    _nama.dispose();
    _hp.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final m = s.master!;
    final kandidat = m.agenById[s.pemilikId]?.kampungIds ??
        m.kampung.map((k) => k.id).toList();
    final kampung = kandidat
        .where((id) => m.kampungById[id]?.aktif ?? false)
        .toList();
    if (_kampung != null && !kampung.contains(_kampung)) _kampung = null;
    _kampung ??= kampung.isEmpty ? null : kampung.first;
    final valid = _nama.text.trim().length >= 2 && _setuju && _kampung != null;
    return AlertDialog(
      title: const Text('Daftarkan warga'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: _nama,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Nama lengkap'),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            initialValue: _kampung,
            decoration: const InputDecoration(labelText: 'Kampung'),
            items: [
              for (final k in kampung)
                DropdownMenuItem(
                    value: k, child: Text(m.kampungById[k]?.nama ?? k)),
            ],
            onChanged: (v) => setState(() => _kampung = v),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _hp,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
                labelText: 'Nomor HP (opsional)',
                helperText: 'Untuk SMS bukti transaksi'),
          ),
          const SizedBox(height: 8),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _setuju,
            onChanged: (v) => setState(() => _setuju = v ?? false),
            title: const Text(
                'Warga sudah dijelaskan dan setuju datanya dipakai untuk pencatatan dan ketertelusuran (UU 27/2022).',
                style: TextStyle(fontSize: 13)),
          ),
        ]),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context), child: const Text('Batal')),
        FilledButton(
          onPressed: !valid
              ? null
              : () async {
                  final w = await s.daftarWarga(
                      nama: _nama.text, kampungId: _kampung!, hp: _hp.text);
                  if (context.mounted) Navigator.pop(context, w);
                },
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}
