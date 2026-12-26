import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../config.dart';
import '../theme.dart';

/// Titik awal peta bila lokasi belum didapat (Larantuka).
const titikAwal = LatLng(AppConfig.awalLat, AppConfig.awalLng);

/// Peta dasar OpenStreetMap (gratis).
TileLayer lapisanPeta() => TileLayer(
      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      userAgentPackageName: AppConfig.paketAndroid,
    );

const atribusiPeta = RichAttributionWidget(
  alignment: AttributionAlignment.bottomLeft,
  attributions: [TextSourceAttribution('© OpenStreetMap'), TextSourceAttribution('Rute: OSRM')],
);

Polyline garisRute(List<LatLng> titik, {bool putus = false}) => Polyline(
      points: titik,
      strokeWidth: 6,
      color: Warna.laut,
      borderStrokeWidth: putus ? 0 : 2.5,
      borderColor: Colors.white,
      strokeCap: StrokeCap.round,
      strokeJoin: StrokeJoin.round,
      pattern: putus ? StrokePattern.dashed(segments: const [10, 8]) : const StrokePattern.solid(),
    );

/// Titik biru berdenyut (posisi mitra). [navigasi] = panah arah seperti mode navigasi.
class TitikSaya extends StatefulWidget {
  final bool navigasi;
  final double arah; // derajat
  const TitikSaya({super.key, this.navigasi = false, this.arah = 0});

  @override
  State<TitikSaya> createState() => _TitikSayaState();
}

class _TitikSayaState extends State<TitikSaya> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, _) => Stack(
        alignment: Alignment.center,
        children: [
          for (final f in [_c.value, (_c.value + .5) % 1])
            Container(
              width: 24 + 76 * f,
              height: 24 + 76 * f,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Warna.laut.withValues(alpha: .22 * (1 - f)),
                border: Border.all(color: Warna.laut.withValues(alpha: .35 * (1 - f))),
              ),
            ),
          if (widget.navigasi)
            Transform.rotate(
              angle: widget.arah * 3.1415926 / 180,
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Warna.navy,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 3),
                  boxShadow: const [BoxShadow(color: Color(0x44000000), blurRadius: 8)],
                ),
                child: const Icon(Symbols.navigation_rounded, color: Colors.white, size: 22, fill: 1),
              ),
            )
          else
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: Warna.laut,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 4),
                boxShadow: const [BoxShadow(color: Color(0x44000000), blurRadius: 6)],
              ),
            ),
        ],
      ),
    );
  }
}

/// Pin merah dengan gelembung label di atasnya ("Jemput: Jalan Taebenu").
class PinLabel extends StatelessWidget {
  final String? judul;
  final String isi;
  final Color warna;
  final bool gelap;
  const PinLabel({super.key, this.judul, required this.isi, this.warna = Warna.tenun, this.gelap = false});

  static const lebar = 180.0;
  static const tinggi = 110.0;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: lebar,
      height: tinggi,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Container(
            constraints: const BoxConstraints(maxWidth: lebar),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: gelap ? Warna.navy : Colors.white,
              borderRadius: BorderRadius.circular(10),
              boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 8, offset: Offset(0, 2))],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (judul != null)
                  Text(judul!, style: TextStyle(fontSize: 10.5, color: gelap ? Colors.white70 : Warna.redup)),
                Text(isi,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w800, color: gelap ? Colors.white : Warna.teks)),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Icon(Symbols.location_on_rounded, color: warna, size: 40, fill: 1,
              shadows: const [Shadow(color: Color(0x55000000), blurRadius: 6)]),
        ],
      ),
    );
  }
}

/// Penanda untuk [PinLabel]: ujung bawah pin tepat di titik.
Marker penandaPin(LatLng titik, PinLabel pin) => Marker(
      point: titik,
      width: PinLabel.lebar,
      height: PinLabel.tinggi,
      alignment: Alignment.topCenter,
      child: pin,
    );

/// Kartu putih melayang (dipakai di atas peta).
class KartuMelayang extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color warna;
  const KartuMelayang({super.key, required this.child, this.padding = const EdgeInsets.all(14), this.warna = Colors.white});

  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: BoxDecoration(
          color: warna,
          borderRadius: BorderRadius.circular(18),
          boxShadow: [BoxShadow(color: Warna.navy.withValues(alpha: .14), blurRadius: 18, offset: const Offset(0, 6))],
        ),
        child: child,
      );
}

/// Tombol bulat putih kecil di atas peta (mis. ke lokasi saya).
class TombolPeta extends StatelessWidget {
  final IconData ikon;
  final VoidCallback onTap;
  const TombolPeta({super.key, required this.ikon, required this.onTap});

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        shape: const CircleBorder(),
        elevation: 3,
        shadowColor: const Color(0x33000000),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Padding(padding: const EdgeInsets.all(11), child: Icon(ikon, color: Warna.navy, size: 22)),
        ),
      );
}
