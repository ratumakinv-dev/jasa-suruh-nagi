import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../theme.dart';

/// Merek "JSN." dengan titik kuning.
class MerekJsn extends StatelessWidget {
  final double ukuran;
  final Color warna;
  const MerekJsn({super.key, this.ukuran = 30, this.warna = Colors.white});

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(children: [
        TextSpan(text: 'JSN', style: TextStyle(color: warna)),
        const TextSpan(text: '.', style: TextStyle(color: Warna.kuning)),
      ]),
      style: TextStyle(fontSize: ukuran, fontWeight: FontWeight.w800, letterSpacing: -0.5, height: 1),
    );
  }
}

/// Tombol pil bergradasi navy → biru.
class TombolGradasi extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool memuat;
  final IconData? ikon;
  const TombolGradasi({super.key, required this.label, this.onPressed, this.memuat = false, this.ikon});

  @override
  Widget build(BuildContext context) {
    final aktif = onPressed != null && !memuat;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: aktif ? 1 : 0.55,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: Warna.gradasiTombol,
          borderRadius: BorderRadius.circular(28),
          boxShadow: [
            BoxShadow(color: Warna.laut.withValues(alpha: 0.30), blurRadius: 16, offset: const Offset(0, 6)),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(28),
            onTap: aktif ? onPressed : null,
            child: SizedBox(
              height: 54,
              child: Center(
                child: memuat
                    ? const SizedBox(
                        width: 22, height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (ikon != null) ...[Icon(ikon, color: Colors.white, size: 20), const SizedBox(width: 8)],
                          Text(label,
                              style: const TextStyle(
                                  color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Tombol "Google" bergaya garis.
class TombolGoogle extends StatelessWidget {
  final VoidCallback? onPressed;
  final bool memuat;
  final String label;
  const TombolGoogle({super.key, this.onPressed, this.memuat = false, this.label = 'Lanjut dengan Google'});

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: memuat ? null : onPressed,
      style: OutlinedButton.styleFrom(backgroundColor: Colors.white),
      child: memuat
          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text.rich(
                  TextSpan(children: [
                    TextSpan(text: 'G', style: TextStyle(color: Color(0xFF4285F4))),
                  ]),
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                ),
                const SizedBox(width: 10),
                Text(label),
              ],
            ),
    );
  }
}

/// Baris ringkas "Google  |  Apple" di bawah tombol Masuk.
class BarisMasukSosial extends StatelessWidget {
  final VoidCallback? onGoogle;
  final bool memuatGoogle;
  const BarisMasukSosial({super.key, this.onGoogle, this.memuatGoogle = false});

  static void _infoApple(BuildContext context) => showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          icon: const Icon(Icons.apple, size: 40),
          title: const Text('Masih dalam pengembangan'),
          content: const Text(
            'Masuk dengan akun Apple (iPhone) sedang disiapkan bersama aplikasi JSN versi iPhone.\n\n'
            'Untuk sekarang, silakan masuk dengan nomor HP, email, atau Google.',
          ),
          actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Mengerti'))],
        ),
      );

  Widget _tombol({required Widget ikon, required String label, VoidCallback? onTap, bool memuat = false}) =>
      Expanded(
        child: TextButton(
          onPressed: memuat ? null : onTap,
          style: TextButton.styleFrom(
            foregroundColor: Warna.teks,
            minimumSize: const Size.fromHeight(46),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          child: memuat
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : Row(mainAxisSize: MainAxisSize.min, children: [
                  ikon,
                  const SizedBox(width: 8),
                  Text(label, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      _tombol(
        ikon: const Text('G',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Color(0xFF4285F4))),
        label: 'Google',
        onTap: onGoogle,
        memuat: memuatGoogle,
      ),
      _tombol(
        ikon: const Icon(Icons.apple, size: 22, color: Colors.black),
        label: 'Apple',
        onTap: () => _infoApple(context),
      ),
    ]);
  }
}

/// Tombol "Lanjut dengan Apple" (hitam). Untuk sementara hanya memberi tahu
/// bahwa masuk dengan akun Apple masih dalam pengembangan.
class TombolApple extends StatelessWidget {
  const TombolApple({super.key});

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      style: FilledButton.styleFrom(backgroundColor: Colors.black, foregroundColor: Colors.white),
      onPressed: () => showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          icon: const Icon(Icons.apple, size: 40),
          title: const Text('Masih dalam pengembangan'),
          content: const Text(
            'Masuk dengan akun Apple (iPhone) sedang disiapkan bersama aplikasi JSN versi iPhone.\n\n'
            'Untuk sekarang, silakan masuk dengan nomor HP, email, atau Google.',
          ),
          actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Mengerti'))],
        ),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.apple, size: 22),
          SizedBox(width: 10),
          Text('Lanjut dengan Apple'),
        ],
      ),
    );
  }
}

/// Garis dengan teks di tengah: ——— atau lanjut dengan ———
class PemisahTeks extends StatelessWidget {
  final String teks;
  const PemisahTeks(this.teks, {super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Expanded(child: Divider(color: Warna.garis)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(teks, style: const TextStyle(color: Warna.redup, fontSize: 13)),
        ),
        const Expanded(child: Divider(color: Warna.garis)),
      ],
    );
  }
}

/// Kolom input dengan ikon; password bisa ditampilkan/disembunyikan.
class KolomInput extends StatefulWidget {
  final TextEditingController controller;
  final String hint;
  final IconData ikon;
  final bool sandi;
  final TextInputType? keyboard;
  final String? Function(String?)? validator;
  final TextInputAction? aksi;
  final Iterable<String>? autofill;
  const KolomInput({
    super.key,
    required this.controller,
    required this.hint,
    required this.ikon,
    this.sandi = false,
    this.keyboard,
    this.validator,
    this.aksi,
    this.autofill,
  });

  @override
  State<KolomInput> createState() => _KolomInputState();
}

class _KolomInputState extends State<KolomInput> {
  late bool _sembunyi = widget.sandi;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: widget.controller,
      obscureText: _sembunyi,
      keyboardType: widget.keyboard,
      textInputAction: widget.aksi ?? TextInputAction.next,
      autofillHints: widget.autofill,
      validator: widget.validator,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      decoration: InputDecoration(
        hintText: widget.hint,
        prefixIcon: Icon(widget.ikon, size: 21),
        suffixIcon: widget.sandi
            ? IconButton(
                tooltip: _sembunyi ? 'Tampilkan' : 'Sembunyikan',
                icon: Icon(_sembunyi ? Symbols.visibility_off_rounded : Symbols.visibility_rounded, size: 21),
                onPressed: () => setState(() => _sembunyi = !_sembunyi),
              )
            : null,
      ),
    );
  }
}

/// Muncul pelan (fade + geser naik) setelah [tunda].
class Muncul extends StatefulWidget {
  final Widget child;
  final Duration tunda;
  final double geser;
  const Muncul({super.key, required this.child, this.tunda = Duration.zero, this.geser = 18});

  @override
  State<Muncul> createState() => _MunculState();
}

class _MunculState extends State<Muncul> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 520));

  @override
  void initState() {
    super.initState();
    Future.delayed(widget.tunda, () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).disableAnimations) return widget.child;
    final a = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);
    return AnimatedBuilder(
      animation: a,
      child: widget.child,
      builder: (_, child) => Opacity(
        opacity: a.value,
        child: Transform.translate(offset: Offset(0, widget.geser * (1 - a.value)), child: child),
      ),
    );
  }
}

/// Judul bagian + tombol "Lihat semua" opsional.
class JudulBagian extends StatelessWidget {
  final String judul;
  final String? aksi;
  final VoidCallback? onAksi;
  const JudulBagian(this.judul, {super.key, this.aksi, this.onAksi});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 22, 12, 10),
      child: Row(
        children: [
          Expanded(
            child: Text(judul, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          ),
          if (aksi != null)
            TextButton(
              onPressed: onAksi,
              child: Text(aksi!, style: const TextStyle(color: Warna.laut, fontWeight: FontWeight.w600)),
            ),
        ],
      ),
    );
  }
}
