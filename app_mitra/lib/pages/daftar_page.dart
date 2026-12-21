import 'package:flutter/material.dart';

import '../services/api.dart';

class DaftarPage extends StatefulWidget {
  final VoidCallback onSelesai;
  const DaftarPage({super.key, required this.onSelesai});

  @override
  State<DaftarPage> createState() => _DaftarPageState();
}

class _DaftarPageState extends State<DaftarPage> {
  final _form = GlobalKey<FormState>();
  final _nama = TextEditingController();
  final _hp = TextEditingController();
  final _plat = TextEditingController();
  String _kendaraan = 'motor';
  bool _kirim = false;

  @override
  void initState() {
    super.initState();
    Api.profilSaya().then((p) {
      if (p == null || !mounted) return;
      _nama.text = (p['nama'] as String?) ?? '';
      _hp.text = (p['no_hp'] as String?) ?? '';
    });
  }

  String _rapikanHp(String v) {
    var s = v.replaceAll(RegExp(r'[^0-9]'), '');
    if (s.startsWith('0')) s = '62${s.substring(1)}';
    return s;
  }

  Future<void> _daftar() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _kirim = true);
    try {
      await Api.daftar(
        nama: _nama.text.trim(),
        noHp: _rapikanHp(_hp.text),
        kendaraan: _kendaraan,
        plat: _plat.text.trim().toUpperCase(),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal mendaftar: $e')));
      }
    } finally {
      // Selalu periksa ulang: bila data sudah tersimpan, layar pindah ke "Menunggu verifikasi".
      widget.onSelesai();
      if (mounted) setState(() => _kirim = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Daftar jadi mitra')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text(
              'Isi data Anda. Admin akan memeriksa sebelum Anda bisa menerima order.',
              style: TextStyle(fontSize: 16),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _nama,
              decoration: const InputDecoration(labelText: 'Nama lengkap'),
              validator: (v) => (v ?? '').trim().isEmpty ? 'Wajib diisi' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _hp,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Nomor HP / WhatsApp', hintText: '0812…'),
              validator: (v) {
                final s = _rapikanHp(v ?? '');
                return (s.length < 10 || !s.startsWith('62')) ? 'Nomor HP belum benar' : null;
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _kendaraan,
              decoration: const InputDecoration(labelText: 'Kendaraan'),
              items: const [
                DropdownMenuItem(value: 'motor', child: Text('Motor')),
                DropdownMenuItem(value: 'mobil', child: Text('Mobil')),
                DropdownMenuItem(value: 'pickup', child: Text('Pick-up')),
              ],
              onChanged: (v) => setState(() => _kendaraan = v ?? 'motor'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _plat,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(labelText: 'Nomor plat', hintText: 'EB 1234 XX'),
              validator: (v) => (v ?? '').trim().isEmpty ? 'Wajib diisi' : null,
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _kirim ? null : _daftar,
              child: Text(_kirim ? 'Mengirim…' : 'Daftar'),
            ),
            TextButton(onPressed: Api.keluar, child: const Text('Keluar')),
          ],
        ),
      ),
    );
  }
}
