import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';
import '../widgets/ui.dart';

/// Splash: motor JSN masuk dari kiri dan berhenti memantul, merek JSN. dan
/// slogan muncul, lalu motor melaju keluar ke kanan dan masuk ke [lanjut]
/// (halaman login menurunkan header-nya sendiri). Ketuk untuk melewati.
class SplashPage extends StatefulWidget {
  final Widget lanjut;
  final String slogan;
  const SplashPage({super.key, required this.lanjut, this.slogan = 'Antar, jemput, titip — semua beres.'});

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  bool _mulai = false;
  bool _sudahPindah = false;

  static const _motor = AssetImage('assets/splash_motor.png');

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 3300))
      ..addStatusListener((s) {
        if (s == AnimationStatus.completed) _pindah();
      });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_mulai) return;
    _mulai = true;
    if (MediaQuery.of(context).disableAnimations) {
      _c.value = 0.5;
      Future.delayed(const Duration(milliseconds: 900), _pindah);
      return;
    }
    precacheImage(_motor, context).whenComplete(() {
      if (mounted) _c.forward();
    });
  }

  void _pindah() {
    if (_sudahPindah || !mounted) return;
    _sudahPindah = true;
    Navigator.of(context).pushReplacement(PageRouteBuilder(
      transitionDuration: Duration.zero,
      pageBuilder: (_, __, ___) => widget.lanjut,
    ));
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (_c.isAnimating && _c.value < 0.68) _c.value = 0.68; // langsung ke bagian keluar
        },
        child: LayoutBuilder(
          builder: (context, box) => AnimatedBuilder(
            animation: _c,
            builder: (context, _) => _bingkai(Size(box.maxWidth, box.maxHeight), _c.value),
          ),
        ),
      ),
    );
  }

  Widget _bingkai(Size s, double t) {
    double cl(double v) => v.clamp(0.0, 1.0);
    final lebarMotor = (s.width * 0.62).clamp(200.0, 380.0);

    // 1) masuk dari kiri, berhenti dengan pantulan (0.00–0.24)
    final masuk = Curves.easeOutBack.transform(cl(t / 0.24));
    // 2) keluar ke kanan sambil mempercepat (0.68–0.86)
    final keluar = Curves.easeInCubic.transform(cl((t - 0.68) / 0.18));
    final xTengah = (s.width - lebarMotor) / 2;
    final x = -lebarMotor + (xTengah + lebarMotor) * masuk + (s.width + 40 - xTengah) * keluar;
    // goyang mesin saat diam
    final goyang = (t > 0.24 && t < 0.68) ? math.sin(t * 160) * 1.2 : 0.0;
    // condong ke depan saat menyentak keluar
    final condong = -0.06 * Curves.easeOut.transform(cl((t - 0.66) / 0.06)) * (1 - keluar * 0.5);

    // 3) merek muncul (0.24–0.40), slogan (0.34–0.48), keduanya hilang (0.70–0.84)
    final pMerek = Curves.easeOutBack.transform(cl((t - 0.24) / 0.16));
    final pSlogan = Curves.easeOutCubic.transform(cl((t - 0.34) / 0.14));
    final hilang = 1 - Curves.easeIn.transform(cl((t - 0.70) / 0.14));

    final yMotor = s.height * 0.30;
    return Stack(
      children: [
        // lingkaran lembut di belakang motor
        Positioned(
          left: s.width / 2 - lebarMotor * 0.42,
          top: yMotor + lebarMotor * 0.05,
          child: Opacity(
            opacity: cl(masuk) * hilang,
            child: Transform.scale(
              scale: 0.6 + 0.4 * cl(masuk),
              child: Container(
                width: lebarMotor * 0.84,
                height: lebarMotor * 0.84 * 0.62,
                decoration: BoxDecoration(
                  shape: BoxShape.rectangle,
                  borderRadius: BorderRadius.circular(lebarMotor),
                  gradient: RadialGradient(colors: [
                    Warna.kuning.withValues(alpha: 0.35),
                    Warna.kuning.withValues(alpha: 0.0),
                  ]),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: x,
          top: yMotor + goyang,
          child: Transform.rotate(
            angle: condong,
            alignment: Alignment.bottomCenter,
            child: Image(image: _motor, width: lebarMotor),
          ),
        ),
        Positioned(
          left: 24,
          right: 24,
          top: yMotor + lebarMotor * 0.70 + 28,
          child: Opacity(
            opacity: hilang,
            child: Transform.translate(
              offset: Offset(60 * (1 - hilang), 0),
              child: Column(
                children: [
                  Opacity(
                    opacity: cl(pMerek),
                    child: Transform.scale(
                      scale: 0.7 + 0.3 * pMerek,
                      child: const MerekJsn(ukuran: 48, warna: Warna.navy),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Opacity(
                    opacity: pSlogan,
                    child: Transform.translate(
                      offset: Offset(0, 10 * (1 - pSlogan)),
                      child: Column(
                        children: [
                          const Text('Jasa Suruh Nagi',
                              style: TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.w700, color: Warna.laut, letterSpacing: 2)),
                          const SizedBox(height: 4),
                          Text(widget.slogan,
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 14, color: Warna.redup)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
