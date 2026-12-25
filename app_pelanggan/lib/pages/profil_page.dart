import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../widgets/hapus_akun.dart';
import '../services/api.dart';

class ProfilPage extends StatefulWidget {
  /// true = dibuka otomatis karena nomor HP belum diisi.
  final bool wajib;
  /// true = tampil sebagai tab di menu bawah (tidak ditutup setelah simpan).
  final bool diTab;
  const ProfilPage({super.key, this.wajib = false, this.diTab = false});

  @override
  State<ProfilPage> createState() => _ProfilPageState();
}

class _ProfilPageState extends State<ProfilPage> {
  final _nama = TextEditingController();
  final _hp = TextEditingController();
  final _form = GlobalKey<FormState>();
  bool _simpan = false;

  @override
  void initState() {
    super.initState();
    Api.profilSaya().then((p) {
      if (p == null || !mounted) return;
      _nama.text = (p['nama'] as String?) ?? '';
      _hp.text = (p['no_hp'] as String?) ?? '';
    });
  }

  /// 0812... / +62812... / 62812... -> 62812...
  String _rapikanHp(String v) {
    var s = v.replaceAll(RegExp(r'[^0-9]'), '');
    if (s.startsWith('0')) s = '62${s.substring(1)}';
    return s;
  }

  Future<void> _simpanProfil() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _simpan = true);
    try {
      await Api.simpanProfil(nama: _nama.text.trim(), noHp: _rapikanHp(_hp.text));
      if (!mounted) return;
      if (widget.diTab) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Profil disimpan.')));
      } else {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Gagal menyimpan: $e')));
    } finally {
      if (mounted) setState(() => _simpan = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !widget.wajib,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Profil'),
          automaticallyImplyLeading: !widget.wajib && !widget.diTab,
        ),
        body: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              if (widget.wajib)
                const Padding(
                  padding: EdgeInsets.only(bottom: 16),
                  child: Text(
                    'Isi nomor HP / WhatsApp Anda supaya mitra bisa menghubungi saat menjemput.',
                    style: TextStyle(fontSize: 16),
                  ),
                ),
              TextFormField(
                controller: _nama,
                decoration: const InputDecoration(labelText: 'Nama'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Nama wajib diisi' : null,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _hp,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Nomor HP / WhatsApp',
                  hintText: '0812xxxxxxxx',
                ),
                validator: (v) {
                  final s = _rapikanHp(v ?? '');
                  return (s.length < 10 || !s.startsWith('62')) ? 'Nomor HP belum benar' : null;
                },
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _simpan ? null : _simpanProfil,
                child: Text(_simpan ? 'Menyimpan…' : 'Simpan'),
              ),
              if (!widget.wajib) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () async {
                    await Api.keluar();
                    if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
                  },
                  icon: const Icon(Symbols.logout_rounded),
                  label: const Text('Keluar'),
                ),
                const SizedBox(height: 28),
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: const Color(0xFFD64545)),
                  onPressed: () => konfirmasiHapusAkun(context),
                  icon: const Icon(Symbols.person_remove_rounded),
                  label: const Text('Hapus akun'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
