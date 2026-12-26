import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../services/auth.dart';
import '../theme.dart';
import '../widgets/ui.dart';

/// Lupa password: kirim kode 6 digit ke email → masukkan kode + password baru.
class LupaPasswordPage extends StatefulWidget {
  final String emailAwal;
  const LupaPasswordPage({super.key, this.emailAwal = ''});

  @override
  State<LupaPasswordPage> createState() => _LupaPasswordPageState();
}

class _LupaPasswordPageState extends State<LupaPasswordPage> {
  final _form = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.emailAwal);
  final _kode = TextEditingController();
  final _sandi = TextEditingController();
  bool _kodeTerkirim = false;
  bool _proses = false;

  void _pesan(String s) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));

  Future<void> _lanjut() async {
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _proses = true);
    try {
      if (!_kodeTerkirim) {
        await Auth.kirimKodeReset(_email.text);
        setState(() => _kodeTerkirim = true);
        _pesan('Kode dikirim ke ${_email.text.trim()}. Cek juga folder Spam.');
      } else {
        await Auth.resetDenganKode(email: _email.text, kode: _kode.text, sandiBaru: _sandi.text);
        if (!mounted) return;
        _pesan('Password berhasil diganti.');
        Navigator.of(context).popUntil((r) => r.isFirst);
      }
    } catch (e) {
      if (mounted) _pesan(Auth.pesan(e));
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
            Container(
              width: 64,
              height: 64,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: Warna.lautMuda, borderRadius: BorderRadius.circular(20)),
              child: const Icon(Symbols.key_rounded, color: Warna.laut, size: 32),
            ),
            const SizedBox(height: 18),
            const Text('Lupa password',
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -0.5)),
            const SizedBox(height: 4),
            Text(
              _kodeTerkirim
                  ? 'Masukkan kode 6 digit dari email dan password baru Anda.'
                  : 'Kami akan mengirim kode ke email Anda.',
              style: const TextStyle(color: Warna.redup),
            ),
            if (!_kodeTerkirim) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: Warna.lautMuda, borderRadius: BorderRadius.circular(14)),
                child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(Symbols.phone_iphone_rounded, color: Warna.laut, size: 20),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text('Daftar dengan nomor HP? Password tidak bisa direset lewat email — '
                        'hubungi admin JSN untuk dibantu.',
                        style: TextStyle(fontSize: 12.5, color: Warna.teks)),
                  ),
                ]),
              ),
            ],
            const SizedBox(height: 22),
            KolomInput(
              controller: _email,
              hint: 'Email',
              ikon: Symbols.mail_rounded,
              keyboard: TextInputType.emailAddress,
              validator: Auth.cekEmail,
            ),
            if (_kodeTerkirim) ...[
              const SizedBox(height: 14),
              Muncul(
                child: KolomInput(
                  controller: _kode,
                  hint: 'Kode dari email',
                  ikon: Symbols.pin_rounded,
                  keyboard: TextInputType.number,
                  autofill: const [AutofillHints.oneTimeCode],
                  validator: (v) => (v ?? '').trim().length < 6 ? 'Kode 6 digit' : null,
                ),
              ),
              const SizedBox(height: 14),
              Muncul(
                tunda: const Duration(milliseconds: 80),
                child: KolomInput(
                  controller: _sandi,
                  hint: 'Password baru',
                  ikon: Symbols.lock_rounded,
                  sandi: true,
                  aksi: TextInputAction.done,
                  validator: Auth.cekSandi,
                ),
              ),
            ],
            const SizedBox(height: 26),
            TombolGradasi(
              label: _kodeTerkirim ? 'Simpan password baru' : 'Kirim kode',
              memuat: _proses,
              onPressed: _lanjut,
            ),
            if (_kodeTerkirim)
              TextButton(
                onPressed: _proses ? null : () => setState(() => _kodeTerkirim = false),
                child: const Text('Kirim ulang kode'),
              ),
          ],
        ),
      ),
    );
  }
}
