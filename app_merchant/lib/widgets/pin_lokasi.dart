import 'package:flutter/material.dart';

import '../theme.dart';

/// Pin lokasi bergaya tetesan: badan bergradasi, lingkaran putih berikon,
/// label di atas, dan bayangan berdenyut di titik tepatnya.
class PinLokasi extends StatefulWidget {
  final Color warna;
  final IconData ikon;
  final String? label;
  const PinLokasi({super.key, required this.warna, required this.ikon, this.label});

  static const lebar = 130.0;
  static const tinggi = 92.0;

  @override
  State<PinLokasi> createState() => _PinLokasiState();
}

class _PinLokasiState extends State<PinLokasi> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.warna;
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        if (widget.label != null)
          Container(
            margin: const EdgeInsets.only(bottom: 3),
            padding: const EdgeInsets.fromLTRB(6, 3, 9, 3),
            decoration: BoxDecoration(
              color: Warna.navy,
              borderRadius: BorderRadius.circular(99),
              boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 6, offset: Offset(0, 2))],
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Container(width: 7, height: 7, decoration: BoxDecoration(color: w, shape: BoxShape.circle)),
              const SizedBox(width: 5),
              Flexible(
                child: Text(widget.label!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white)),
              ),
            ]),
          ),
        SizedBox(
          width: 40,
          height: 50,
          child: CustomPaint(
            painter: _CatTetes(w),
            child: Align(
              alignment: const Alignment(0, -.42),
              child: Container(
                width: 26,
                height: 26,
                decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                child: Icon(widget.ikon, color: w, size: 17, fill: 1),
              ),
            ),
          ),
        ),
        SizedBox(
          width: 40,
          height: 12,
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, _) => Stack(alignment: Alignment.center, children: [
              Container(
                width: 12 + 26 * _c.value,
                height: 5 + 7 * _c.value,
                decoration: BoxDecoration(
                  color: w.withValues(alpha: .35 * (1 - _c.value)),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              Container(
                width: 12,
                height: 5,
                decoration: BoxDecoration(color: Colors.black26, borderRadius: BorderRadius.circular(99)),
              ),
            ]),
          ),
        ),
      ],
    );
  }
}

class _CatTetes extends CustomPainter {
  final Color warna;
  _CatTetes(this.warna);

  @override
  void paint(Canvas canvas, Size s) {
    final r = s.width / 2;
    final path = Path()
      ..moveTo(r, s.height)
      ..cubicTo(r * .55, s.height * .78, 0, s.height * .62, 0, r)
      ..arcToPoint(Offset(s.width, r), radius: Radius.circular(r))
      ..cubicTo(s.width, s.height * .62, r * 1.45, s.height * .78, r, s.height)
      ..close();
    canvas.drawShadow(path, Colors.black, 4, false);
    final hsl = HSLColor.fromColor(warna);
    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [hsl.withLightness((hsl.lightness + .12).clamp(0, 1)).toColor(), warna],
        ).createShader(Offset.zero & s),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant _CatTetes old) => old.warna != warna;
}

