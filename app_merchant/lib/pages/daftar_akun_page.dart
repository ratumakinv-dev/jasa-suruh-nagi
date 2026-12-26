import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../services/auth.dart';
import '../theme.dart';
import '../widgets/ui.dart';

class DaftarAkunPage extends StatefulWidget {
  const DaftarAkunPage({super.key});

  @override
  State<DaftarAkunPage> createState() => _DaftarAkunPageState();
}

class _DaftarAkunPageState extends State<DaftarAkunPage> {
  final _form = GlobalKey<FormState>();
  final _nama = TextEditingController();
  final _hp = TextEditingController();
  final _email = TextEditingController();
  final _sandi = TextEditingController();
  final _ulang = TextEditingController();
  bool _proses = false;
  bool _pakaiHp = true;

  Future<void> _daftar() async {
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _proses = true);
    try {
      if (_pakaiHp) {
        await Auth.daftarHp(nama: _nama.text, noHp: _hp.text, sandi: _sandi.text);
        if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
        return;
      }
      final perluKonfirmasi = await Auth.daftar(
        nama: _nama.text,
        noHp: _hp.text,
        email: _email.text,
        sandi: _sandi.text,
      );
      if (!mounted) return;
      if (perluKonfirmasi) {
        await showDialog<void>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('Cek email Anda'),
            content: Text('Kami mengirim tautan konfirmasi ke ${_email.text.trim()}. '
                'Buka tautan itu, lalu kembali dan masuk.'),
            actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Mengerti'))],
          ),
        );
        if (mounted) Navigator.of(context).pop();
      } else {
        Navigator.of(context).popUntil((r) => r.isFirst);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(Auth.pesan(e))));
      }
    } finally {
      if (mounted) setState(() => _proses = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(backgroundColor: Colors.white),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
          children: [
            const Muncul(
              child: Text('Buat akun',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.5)),
            ),
            const SizedBox(height: 4),
            const Muncul(
              tunda: Duration(milliseconds: 60),
              child: Text('Setelah ini, lengkapi data toko & dokumen usaha Anda.', style: TextStyle(color: Warna.redup)),
            ),
            const SizedBox(height: 18),
            Muncul(
              tunda: const Duration(milliseconds: 90),
              child: SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: true, icon: Icon(Symbols.phone_iphone_rounded), label: Text('Nomor HP')),
                  ButtonSegment(value: false, icon: Icon(Symbols.mail_rounded), label: Text('Email')),
                ],
                selected: {_pakaiHp},
                showSelectedIcon: false,
                onSelectionChanged: (v) => setState(() => _pakaiHp = v.first),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _pakaiHp
                  ? 'Tanpa email. Anda masuk dengan nomor HP & password ini.'
                  : 'Pakai email bila ingin bisa mengatur ulang password sendiri lewat email.',
              style: const TextStyle(fontSize: 12.5, color: Warna.redup),
            ),
            const SizedBox(height: 16),
            Muncul(
              tunda: const Duration(milliseconds: 120),
              child: KolomInput(
                controller: _nama,
                hint: 'Nama lengkap',
                ikon: Symbols.person_rounded,
                autofill: const [AutofillHints.name],
                validator: (v) => (v ?? '').trim().isEmpty ? 'Nama wajib diisi' : null,
              ),
            ),
            const SizedBox(height: 14),
            Muncul(
              tunda: const Duration(milliseconds: 180),
              child: KolomInput(
                controller: _hp,
                hint: _pakaiHp ? 'Nomor HP / WhatsApp (untuk masuk)' : 'Nomor HP / WhatsApp',
                ikon: Symbols.phone_iphone_rounded,
                keyboard: TextInputType.phone,
                autofill: const [AutofillHints.telephoneNumber],
                validator: (v) {
                  final s = Auth.rapikanHp(v ?? '');
                  return (s.length < 10 || !s.startsWith('62')) ? 'Nomor HP belum benar' : null;
                },
              ),
            ),
            if (!_pakaiHp) const SizedBox(height: 14),
            if (!_pakaiHp) Muncul(
              tunda: const Duration(milliseconds: 240),
              child: KolomInput(
                controller: _email,
                hint: 'Email',
                ikon: Symbols.mail_rounded,
                keyboard: TextInputType.emailAddress,
                autofill: const [AutofillHints.email],
                validator: Auth.cekEmail,
              ),
            ),
            const SizedBox(height: 14),
            Muncul(
              tunda: const Duration(milliseconds: 300),
              child: KolomInput(
                controller: _sandi,
                hint: 'Password (min. 6 karakter)',
                ikon: Symbols.lock_rounded,
                sandi: true,
                autofill: const [AutofillHints.newPassword],
                validator: Auth.cekSandi,
              ),
            ),
            const SizedBox(height: 14),
            Muncul(
              tunda: const Duration(milliseconds: 360),
              child: KolomInput(
                controller: _ulang,
                hint: 'Ulangi password',
                ikon: Symbols.lock_reset_rounded,
                sandi: true,
                aksi: TextInputAction.done,
                validator: (v) => v != _sandi.text ? 'Password tidak sama' : null,
              ),
            ),
            const SizedBox(height: 26),
            Muncul(
              tunda: const Duration(milliseconds: 420),
              child: TombolGradasi(label: 'Daftar', memuat: _proses, onPressed: _daftar),
            ),
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text('Sudah punya akun? ', style: TextStyle(color: Warna.redup)),
                GestureDetector(
                  onTap: () => Navigator.of(context).pop(),
                  child: const Text('Masuk', style: TextStyle(color: Warna.laut, fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
