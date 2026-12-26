import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../services/api.dart';
import '../services/auth.dart';
import '../theme.dart';
import '../widgets/header_masuk.dart';
import '../widgets/ui.dart';
import 'daftar_akun_page.dart';
import 'lupa_password_page.dart';

const _slogan = 'Jual makanan & minuman\nke pelanggan sekitar Anda.';
const _sub = 'Masuk sebagai toko mitra Jasa Suruh Nagi.';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> with SingleTickerProviderStateMixin {
  late final AnimationController _masuk =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..forward();
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _sandi = TextEditingController();
  bool _prosesEmail = false;
  bool _prosesGoogle = false;

  @override
  void dispose() {
    _masuk.dispose();
    super.dispose();
  }

  void _pesan(String s) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));

  Future<void> _masukEmail() async {
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _prosesEmail = true);
    try {
      await Auth.masuk(_email.text, _sandi.text);
    } catch (e) {
      if (mounted) _pesan(Auth.pesan(e));
    } finally {
      if (mounted) setState(() => _prosesEmail = false);
    }
  }

  Future<void> _masukGoogle() async {
    setState(() => _prosesGoogle = true);
    try {
      await Api.masukDenganGoogle();
    } catch (e) {
      if (mounted) _pesan('Gagal masuk dengan Google: ${Auth.pesan(e)}');
    } finally {
      if (mounted) setState(() => _prosesGoogle = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.of(context).size.height;
    final tinggiHeader = (h * 0.34).clamp(250.0, 330.0);
    const jeda = Duration(milliseconds: 70);
    var i = 0;
    Duration tunda() => const Duration(milliseconds: 520) + jeda * (i++);

    return Scaffold(
      backgroundColor: Colors.white,
      body: SingleChildScrollView(
        child: Column(
          children: [
            HeaderMasuk(
                tinggi: tinggiHeader, masuk: _masuk, slogan: _slogan, peran: 'APLIKASI MERCHANT', ikonPeran: Symbols.storefront_rounded),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 26, 24, 24),
              child: Form(
                key: _form,
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Muncul(
                        tunda: tunda(),
                        child: const Text('Selamat Datang',
                            style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -0.5)),
                      ),
                      const SizedBox(height: 4),
                      Muncul(
                        tunda: tunda(),
                        child: const Text(_sub, style: TextStyle(color: Warna.redup)),
                      ),
                      const SizedBox(height: 22),
                      Muncul(
                        tunda: tunda(),
                        child: KolomInput(
                          controller: _email,
                          hint: 'Email atau nomor HP',
                          ikon: Symbols.account_circle_rounded,
                          keyboard: TextInputType.emailAddress,
                          autofill: const [AutofillHints.email, AutofillHints.telephoneNumber],
                          validator: Auth.cekEmailAtauHp,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Muncul(
                        tunda: tunda(),
                        child: KolomInput(
                          controller: _sandi,
                          hint: 'Password',
                          ikon: Symbols.lock_rounded,
                          sandi: true,
                          aksi: TextInputAction.done,
                          autofill: const [AutofillHints.password],
                          validator: (v) => (v ?? '').isEmpty ? 'Password wajib diisi' : null,
                        ),
                      ),
                      Muncul(
                        tunda: tunda(),
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                                builder: (_) => LupaPasswordPage(emailAwal: _email.text))),
                            child: const Text('Lupa password?',
                                style: TextStyle(color: Warna.laut, fontWeight: FontWeight.w600)),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Muncul(
                        tunda: tunda(),
                        child: TombolGradasi(
                          label: 'Masuk',
                          memuat: _prosesEmail,
                          onPressed: _prosesGoogle ? null : _masukEmail,
                        ),
                      ),
                      const SizedBox(height: 22),
                      Muncul(tunda: tunda(), child: const PemisahTeks('atau lanjut dengan')),
                      const SizedBox(height: 18),
                      Muncul(
                        tunda: tunda(),
                        child: TombolGoogle(
                          memuat: _prosesGoogle,
                          onPressed: _prosesEmail ? null : _masukGoogle,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Muncul(tunda: tunda(), child: const TombolApple()),
                      const SizedBox(height: 22),
                      Muncul(
                        tunda: tunda(),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Text('Belum punya akun? ', style: TextStyle(color: Warna.redup)),
                            GestureDetector(
                              onTap: () => Navigator.of(context)
                                  .push(MaterialPageRoute(builder: (_) => const DaftarAkunPage())),
                              child: const Text('Daftar',
                                  style: TextStyle(color: Warna.laut, fontWeight: FontWeight.w700)),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
