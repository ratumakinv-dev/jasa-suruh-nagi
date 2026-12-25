import 'dart:math' as math;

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

/// Pin lokasi bergaya: lingkaran berwarna dengan ikon + ekor.
class PinLokasi extends StatelessWidget {
  final Color warna;
  final IconData ikon;
  final String? label;
  const PinLokasi({super.key, required this.warna, required this.ikon, this.label});

  static const lebar = 120.0;
  static const tinggi = 86.0;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        if (label != null)
          Container(
            margin: const EdgeInsets.only(bottom: 4),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(99),
              boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 6, offset: Offset(0, 2))],
            ),
            child: Text(label!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: warna)),
          ),
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: warna,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 3),
            boxShadow: [BoxShadow(color: warna.withValues(alpha: .4), blurRadius: 10, offset: const Offset(0, 4))],
          ),
          child: Icon(ikon, color: Colors.white, size: 18, fill: 1),
        ),
        Container(width: 3, height: 10, color: warna),
        Container(
          width: 10,
          height: 4,
          decoration: BoxDecoration(color: Colors.black26, borderRadius: BorderRadius.circular(99)),
        ),
      ],
    );
  }
}

Marker markerPin(LatLng p, {required Color warna, required IconData ikon, String? label}) => Marker(
      point: p,
      width: PinLokasi.lebar,
      height: PinLokasi.tinggi,
      alignment: Alignment.topCenter,
      child: PinLokasi(warna: warna, ikon: ikon, label: label),
    );

Marker markerJemput(LatLng p, {String? label = 'Jemput'}) =>
    markerPin(p, warna: Warna.laut, ikon: Symbols.person_pin_circle_rounded, label: label);

Marker markerTujuan(LatLng p, {String? label = 'Tujuan'}) =>
    markerPin(p, warna: Warna.tenun, ikon: Symbols.flag_rounded, label: label);

/// Motor mitra: lingkaran putih + ikon, dengan denyut halus.
class IkonMotor extends StatefulWidget {
  final bool utama;
  const IkonMotor({super.key, this.utama = true});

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
    final besar = widget.utama ? 44.0 : 30.0;
    return Stack(
      alignment: Alignment.center,
      children: [
        if (widget.utama)
          AnimatedBuilder(
            animation: _c,
            builder: (_, _) => Container(
              width: besar + 30 * _c.value,
              height: besar + 30 * _c.value,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Warna.laut.withValues(alpha: .25 * (1 - _c.value)),
              ),
            ),
          ),
        Container(
          width: besar,
          height: besar,
          decoration: BoxDecoration(
            color: widget.utama ? Warna.laut : Colors.white,
            shape: BoxShape.circle,
            border: Border.all(color: widget.utama ? Colors.white : Warna.lautMuda, width: widget.utama ? 3 : 2),
            boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 8, offset: Offset(0, 3))],
          ),
          child: Icon(Symbols.two_wheeler_rounded,
              fill: 1, size: besar * .55, color: widget.utama ? Colors.white : Warna.laut),
        ),
      ],
    );
  }
}

Marker markerMotor(LatLng p, {bool utama = true}) => Marker(
      point: p,
      width: utama ? 80 : 34,
      height: utama ? 80 : 34,
      child: IkonMotor(utama: utama),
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
