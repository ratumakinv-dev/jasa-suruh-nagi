import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Splash beranimasi: motor JSN melaju mengikuti jalan aspal yang berkelok dan
/// menyempit ke kejauhan, mengecil lalu hilang di ujung jalan; logo JSN muncul,
/// kemudian masuk ke [lanjut]. Ketuk layar untuk melewati.
class SplashPage extends StatefulWidget {
  final Widget lanjut;
  const SplashPage({super.key, required this.lanjut});

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  bool _mulai = false;
  bool _sudahPindah = false;

  static const _motor = AssetImage('assets/splash_motor.png');
  static const _teks = AssetImage('assets/splash_teks.png');

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 3600))
      ..addStatusListener((s) {
        if (s == AnimationStatus.completed) _pindah();
      });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_mulai) return;
    _mulai = true;
    // Animasi dimatikan di pengaturan HP: tampilkan logo diam sebentar.
    if (MediaQuery.of(context).disableAnimations) {
      _c.value = 0.85;
      Future.delayed(const Duration(milliseconds: 900), _pindah);
      return;
    }
    Future.wait([precacheImage(_motor, context), precacheImage(_teks, context)])
        .whenComplete(() {
      if (mounted) _c.forward();
    });
  }

  void _pindah() {
    if (_sudahPindah || !mounted) return;
    _sudahPindah = true;
    Navigator.of(context).pushReplacement(PageRouteBuilder(
      transitionDuration: const Duration(milliseconds: 450),
      pageBuilder: (_, __, ___) => widget.lanjut,
      transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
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
          if (_c.isAnimating) _c.animateTo(1, duration: const Duration(milliseconds: 250));
        },
        child: LayoutBuilder(
          builder: (context, box) {
            final geo = _Jalan(Size(box.maxWidth, box.maxHeight));
            return AnimatedBuilder(
              animation: _c,
              builder: (context, _) => _bingkai(geo, _c.value),
            );
          },
        ),
      ),
    );
  }

  Widget _bingkai(_Jalan g, double t) {
    final s = g.size;
    double cl(double v) => v.clamp(0.0, 1.0);

    // Fase: 0–0.74 motor melaju | 0.60–0.80 logo muncul | 0.90–1 semua memudar
    final pMotor = 1 - math.pow(1 - cl(t / 0.74), 2.2).toDouble();
    final pTeks = Curves.easeOutBack.transform(cl((t - 0.60) / 0.20));
    final pudar = 1 - cl((t - 0.90) / 0.10);

    final d = g.panjang * (0.04 + 0.93 * pMotor);
    final tg = g.metric.getTangentForOffset(d)!;
    final lebarMotor = (s.width * 0.70).clamp(200.0, 420.0);
    final skala = g.perspektif(d);
    final sudut = (math.atan2(tg.vector.dy, tg.vector.dx) * 0.5).clamp(-0.45, 0.45);
    final opMotor = (1 - cl((pMotor - 0.86) / 0.14)) * pudar;

    return Stack(
      children: [
        Positioned.fill(
          child: Opacity(
            opacity: pudar,
            child: CustomPaint(painter: _JalanPainter(g, geser: t * 1100)),
          ),
        ),
        if (opMotor > 0.01)
          Positioned(
            left: tg.position.dx,
            top: tg.position.dy,
            child: Opacity(
              opacity: opMotor,
              child: Transform(
                alignment: Alignment.topLeft,
                transform: Matrix4.rotationZ(sudut)
                  ..multiply(Matrix4.diagonal3Values(skala, skala, 1))
                  ..multiply(Matrix4.translationValues(-lebarMotor * 0.55, -lebarMotor * 0.60, 0)),
                child: Image(image: _motor, width: lebarMotor),
              ),
            ),
          ),
        Positioned(
          left: 0,
          right: 0,
          top: s.height * 0.24 - 50,
          child: Opacity(
            opacity: cl(pTeks) * pudar,
            child: Transform.scale(
              scale: 0.85 + 0.15 * pTeks,
              child: Center(
                child: Image(image: _teks, width: (s.width * 0.74).clamp(200.0, 420.0)),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Bentuk jalan: kurva S dari kiri bawah ke "cakrawala" di kanan atas.
class _Jalan {
  final Size size;
  late final Path path;
  late final ui.PathMetric metric;
  late final double panjang;
  late final double lebarAwal;

  _Jalan(this.size) {
    final w = size.width, h = size.height;
    path = Path()
      ..moveTo(-0.05 * w, 1.06 * h)
      ..cubicTo(1.05 * w, 0.98 * h, -0.10 * w, 0.60 * h, 0.64 * w, 0.40 * h);
    metric = path.computeMetrics().first;
    panjang = metric.length;
    lebarAwal = (w * 0.56).clamp(170.0, 340.0);
  }

  /// 1 di dekat (bawah) → 0,07 di cakrawala.
  double perspektif(double d) => 1 - 0.93 * (d / panjang);
}

class _JalanPainter extends CustomPainter {
  final _Jalan g;
  final double geser;
  _JalanPainter(this.g, {required this.geser});

  @override
  void paint(Canvas canvas, Size size) {
    const n = 90;
    final m = g.metric;
    final lapisan = [
      (14.0, const Color(0xFFE6E2D8)), // bahu jalan
      (6.0, const Color(0xFFF2B705)), // garis tepi kuning
      (0.0, const Color(0xFF3D4045)), // aspal
    ];
    for (final (tambah, warna) in lapisan) {
      final p = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..color = warna;
      for (var i = 0; i < n; i++) {
        final a = g.panjang * i / n;
        final b = math.min(g.panjang, g.panjang * (i + 1) / n + 1);
        final f = g.perspektif(a);
        p.strokeWidth = (g.lebarAwal + tambah) * f;
        canvas.drawPath(m.extractPath(a, b), p);
      }
    }

    // Garis tengah putus-putus, makin pendek ke kejauhan, bergerak ke belakang.
    final garis = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..color = Colors.white.withValues(alpha: 0.92);
    var d = -(geser % 70.0);
    while (d < g.panjang) {
      final f = g.perspektif(math.max(d, 0));
      final pj = 40 * f, jk = 30 * f;
      final a = math.max(d, 0.0), b = math.min(d + pj, g.panjang);
      if (b > a) {
        garis.strokeWidth = math.max(1.2, 7 * f);
        canvas.drawPath(m.extractPath(a, b), garis);
      }
      d += pj + jk;
    }
  }

  @override
  bool shouldRepaint(_JalanPainter old) => old.geser != geser || old.g.size != g.size;
}
