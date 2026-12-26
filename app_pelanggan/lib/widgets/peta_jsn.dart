import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../config.dart';
import '../theme.dart';

/// Lapisan peta dasar OpenStreetMap.
TileLayer lapisanPeta() => TileLayer(
      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      userAgentPackageName: 'id.jasasuruhnagi.pelanggan',
    );

/// Lapisan lalu lintas TomTom (opsional, bila TOMTOM_KEY diisi di config.json).
Widget? lapisanLaluLintas() {
  if (AppConfig.tomtomKey.isEmpty) return null;
  return Opacity(
    opacity: .85,
    child: TileLayer(
      urlTemplate:
          'https://api.tomtom.com/traffic/map/4/tile/flow/relative0/{z}/{x}/{y}.png?key=${AppConfig.tomtomKey}',
      userAgentPackageName: 'id.jasasuruhnagi.pelanggan',
    ),
  );
}

const atribusiPeta = RichAttributionWidget(
  attributions: [TextSourceAttribution('© OpenStreetMap'), TextSourceAttribution('Rute: OSRM')],
);

/// Garis rute: tebal bergaris tepi putih (gaya aplikasi ojek online).
Polyline garisRute(List<LatLng> titik, {Color warna = Warna.laut, bool putus = false, double tebal = 6}) =>
    Polyline(
      points: titik,
      strokeWidth: tebal,
      color: warna,
      borderStrokeWidth: putus ? 0 : 2.5,
      borderColor: Colors.white,
      strokeCap: StrokeCap.round,
      strokeJoin: StrokeJoin.round,
      pattern: putus ? StrokePattern.dashed(segments: const [10, 8]) : const StrokePattern.solid(),
    );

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
    final path = ui.Path()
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
          colors: [hsl.withLightness((hsl.lightness + .12).clamp(0.0, 1.0)).toColor(), warna],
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

Marker markerPin(LatLng p, {required Color warna, required IconData ikon, String? label}) => Marker(
      point: p,
      width: PinLokasi.lebar,
      height: PinLokasi.tinggi,
      alignment: Alignment.topCenter,
      child: PinLokasi(warna: warna, ikon: ikon, label: label),
    );

/// Titik jemput (biru) dan titik akhir / tujuan (merah) — dipakai di semua peta.
Marker markerJemput(LatLng p, {String? label = 'Jemput'}) =>
    markerPin(p, warna: Warna.laut, ikon: Symbols.person_pin_circle_rounded, label: label);

Marker markerTujuan(LatLng p, {String? label = 'Tujuan'}) =>
    markerPin(p, warna: Warna.tenun, ikon: Symbols.sports_score_rounded, label: label);

/// Motor mitra: gambar motor aplikasi (PNG transparan) dengan bayangan
/// lembut dan denyut di bawahnya. [keKiri] membalik arah hadap.
class IkonMotor extends StatefulWidget {
  final bool utama;
  final bool keKiri;
  const IkonMotor({super.key, this.utama = true, this.keKiri = false});

  @override
  State<IkonMotor> createState() => _IkonMotorState();
}

class _IkonMotorState extends State<IkonMotor> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lebar = widget.utama ? 66.0 : 42.0;
    Widget gambar = Image.asset('assets/peta_motor.png', width: lebar, filterQuality: FilterQuality.medium);
    if (widget.keKiri) {
      gambar = Transform.flip(flipX: true, child: gambar);
    }
    return Stack(
      alignment: Alignment.center,
      children: [
        if (widget.utama)
          AnimatedBuilder(
            animation: _c,
            builder: (_, _) => Transform.translate(
              offset: Offset(0, lebar * .30),
              child: Container(
                width: lebar * (.7 + .6 * _c.value),
                height: lebar * (.22 + .18 * _c.value),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(99),
                  color: Warna.laut.withValues(alpha: .35 * (1 - _c.value)),
                ),
              ),
            ),
          ),
        Transform.translate(
          offset: Offset(0, lebar * .30),
          child: Container(
            width: lebar * .62,
            height: lebar * .12,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(99),
              boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 6)],
              color: const Color(0x33000000),
            ),
          ),
        ),
        gambar,
      ],
    );
  }
}

Marker markerMotor(LatLng p, {bool utama = true, bool keKiri = false}) => Marker(
      point: p,
      width: utama ? 96 : 48,
      height: utama ? 80 : 40,
      child: IkonMotor(utama: utama, keKiri: keKiri),
    );

/// Gelombang radar "mencari mitra" di sekitar titik jemput.
class Radar extends StatefulWidget {
  const Radar({super.key});

  @override
  State<Radar> createState() => _RadarState();
}

class _RadarState extends State<Radar> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2400))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, _) => CustomPaint(painter: _CatRadar(_c.value)),
      ),
    );
  }
}

class _CatRadar extends CustomPainter {
  final double t;
  _CatRadar(this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final pusat = size.center(Offset.zero);
    final maks = size.shortestSide / 2;
    for (var i = 0; i < 3; i++) {
      final f = (t + i / 3) % 1;
      final cat = Paint()
        ..color = Warna.laut.withValues(alpha: .28 * (1 - f))
        ..style = PaintingStyle.fill;
      canvas.drawCircle(pusat, maks * f, cat);
      canvas.drawCircle(
          pusat,
          maks * f,
          Paint()
            ..color = Warna.laut.withValues(alpha: .5 * (1 - f))
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5);
    }
    // sapuan radar: irisan 90 derajat yang berputar
    final mulai = t * 2 * math.pi;
    final kotak = Rect.fromCircle(center: pusat, radius: maks);
    final sapu = Paint()
      ..shader = SweepGradient(
        startAngle: 0,
        endAngle: math.pi / 2,
        colors: [Warna.laut.withValues(alpha: 0), Warna.laut.withValues(alpha: .22)],
        transform: GradientRotation(mulai),
      ).createShader(kotak);
    canvas.drawArc(kotak, mulai, math.pi / 2, true, sapu);
  }

  @override
  bool shouldRepaint(covariant _CatRadar old) => old.t != t;
}

Marker markerRadar(LatLng p) => Marker(point: p, width: 280, height: 280, child: const Radar());

/// Layanan yang memakai mobil / pick-up (marker kendaraan berbeda dari motor).
bool pakaiMobil(String layanan) => layanan == 'mobil' || layanan == 'pickup' || layanan == 'truk';

/// Marker mobil / pick-up: lingkaran putih berbayang dengan ikon kendaraan.
Marker markerMobil(LatLng p, {bool pickup = false, bool utama = false}) {
  final u = utama ? 52.0 : 38.0;
  return Marker(
    point: p,
    width: u + 8,
    height: u + 8,
    child: Center(
      child: Container(
        width: u,
        height: u,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          border: Border.all(color: pickup ? const Color(0xFFB86E00) : Warna.navy, width: 2.5),
          boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 8, offset: Offset(0, 3))],
        ),
        child: Icon(pickup ? Symbols.local_shipping_rounded : Symbols.directions_car_rounded,
            size: u * .55, color: pickup ? const Color(0xFFB86E00) : Warna.navy, fill: 1),
      ),
    ),
  );
}
