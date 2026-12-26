import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../services/api.dart';
import '../theme.dart';
import '../util.dart';

/// Layar "PESANAN BARU!" di tengah layar, dengan cincin hitung mundur.
class KartuTawaran extends StatelessWidget {
  final Tawaran tawaran;
  final int sisa;
  final int total;
  final bool proses;
  final VoidCallback onTolak;
  final VoidCallback onTerima;
  const KartuTawaran({
    super.key,
    required this.tawaran,
    required this.sisa,
    required this.total,
    required this.proses,
    required this.onTolak,
    required this.onTerima,
  });

  @override
  Widget build(BuildContext context) {
    final t = tawaran;
    final m = t.jarakKeJemputM;
    final jarak = m == null ? '-' : (m < 1000 ? '${m.round()} m' : '${(m / 1000).toStringAsFixed(1)} km');
    final menit = m == null ? null : (m / (25000 / 60)).ceil().clamp(1, 999); // ±25 km/jam
    return Positioned.fill(
      child: Container(
        color: const Color(0xB3081A33),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 22),
        child: SafeArea(
          child: SingleChildScrollView(
            child: Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(26),
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.topRight,
                      child: IconButton(
                        tooltip: 'Tolak',
                        visualDensity: VisualDensity.compact,
                        onPressed: proses ? null : onTolak,
                        icon: const Icon(Symbols.close_rounded, color: Warna.redup),
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const _Gelombang(),
                        const SizedBox(width: 10),
                        _CincinHitung(sisa: sisa, total: total),
                        const SizedBox(width: 10),
                        const _Gelombang(balik: true),
                      ],
                    ),
                    const SizedBox(height: 14),
                    const Text('PESANAN BARU!',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 23, fontWeight: FontWeight.w800, color: Warna.navy, letterSpacing: .5)),
                    Text('• JSN ${namaLayanan[t.layanan] ?? t.layanan}',
                        textAlign: TextAlign.center, style: const TextStyle(color: Warna.redup, fontSize: 14)),
                    const SizedBox(height: 14),
                    const Divider(height: 1, color: Warna.garis),
                    const SizedBox(height: 12),
                    _baris(Symbols.near_me_rounded, Warna.navy,
                        isi: menit == null ? jarak : '$jarak ($menit mnt)', tebal: true, tambahan: 'ke titik jemput'),
                    if (t.merchantNama != null)
                      _baris(Symbols.storefront_rounded, Warna.tenun,
                          judul: 'Ambil makanan di', isi: t.merchantNama!,
                          tambahan: 'Talangan ${rupiah(t.totalMakanan)} (bayar ke toko)'),
                    _baris(Symbols.radio_button_checked_rounded, Warna.laut,
                        judul: 'Jemput:', isi: _alamat(t.alamatJemput), tambahan: _catatan(t.catatan)),
                    _baris(Symbols.location_on_rounded, Warna.tenun,
                        judul: 'Tujuan:', isi: _alamat(t.alamatTujuan),
                        tambahan: t.jarakKm == null ? null : 'Perjalanan ${t.jarakKm!.toStringAsFixed(1)} km'),
                    const SizedBox(height: 4),
                    const Divider(height: 1, color: Warna.garis),
                    const SizedBox(height: 12),
                    Row(children: [
                      const Icon(Symbols.payments_rounded, color: Warna.navy, size: 22),
                      const SizedBox(width: 10),
                      Text(rupiah((t.tarif ?? 0) + (t.totalMakanan ?? 0)),
                          style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: Warna.teks)),
                      const SizedBox(width: 6),
                      const Text('(TUNAI)', style: TextStyle(fontWeight: FontWeight.w700, color: Warna.redup)),
                    ]),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        SizedBox(
                          height: 52,
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(96, 52),
                              foregroundColor: Warna.tenun,
                              side: const BorderSide(color: Warna.tenun, width: 1.5),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            onPressed: proses ? null : onTolak,
                            child: const Text('Tolak', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(child: TombolUtama(label: 'TERIMA PESANAN', memuat: proses, onPressed: proses ? null : onTerima)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  static String _alamat(String? a) => (a ?? '').trim().isEmpty ? 'Titik di peta' : a!.trim();
  static String? _catatan(String? c) => (c ?? '').trim().isEmpty ? null : '(${c!.trim()})';

  Widget _baris(IconData ikon, Color warna, {String? judul, required String isi, String? tambahan, bool tebal = false}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(padding: const EdgeInsets.only(top: 1), child: Icon(ikon, color: warna, size: 20, fill: 1)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (judul != null) Text(judul, style: const TextStyle(fontSize: 12, color: Warna.redup)),
                  Text(isi,
                      style: TextStyle(
                          fontSize: tebal ? 16 : 15, fontWeight: FontWeight.w800, color: Warna.teks, height: 1.25)),
                  if (tambahan != null)
                    Text(tambahan, style: const TextStyle(fontSize: 12.5, color: Warna.redup, height: 1.3)),
                ],
              ),
            ),
          ],
        ),
      );
}

/// Tombol utama biru tua bertepi kuning (gaya desain mitra).
class TombolUtama extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool memuat;
  final IconData? ikon;
  final Color warna;
  const TombolUtama({super.key, required this.label, this.onPressed, this.memuat = false, this.ikon, this.warna = Warna.navy});

  @override
  Widget build(BuildContext context) {
    final aktif = onPressed != null && !memuat;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: aktif ? 1 : .6,
      child: Material(
        color: Colors.transparent,
        child: Ink(
          height: 52,
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [warna, Color.lerp(warna, Warna.laut, .55)!]),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Warna.kuning, width: 2),
            boxShadow: [BoxShadow(color: Warna.kuning.withValues(alpha: .35), blurRadius: 12, offset: const Offset(0, 4))],
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: aktif ? onPressed : null,
            child: Center(
              child: memuat
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                  : Row(mainAxisSize: MainAxisSize.min, children: [
                      if (ikon != null) ...[Icon(ikon, color: Colors.white, size: 20, fill: 1), const SizedBox(width: 8)],
                      Flexible(
                        child: Text(label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: Colors.white, fontSize: 15.5, fontWeight: FontWeight.w800, letterSpacing: .4)),
                      ),
                    ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _CincinHitung extends StatelessWidget {
  final int sisa;
  final int total;
  const _CincinHitung({required this.sisa, required this.total});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 124,
        height: 124,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: total == 0 ? 0 : sisa / total),
          duration: const Duration(milliseconds: 900),
          builder: (_, v, _) => CustomPaint(
            painter: _CatCincin(v),
            child: Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Text('TERIMA DALAM',
                    style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Warna.navy, letterSpacing: .5)),
                Text('${sisa}s',
                    style: TextStyle(
                        fontSize: 38,
                        height: 1.05,
                        fontWeight: FontWeight.w800,
                        color: sisa <= 10 ? Warna.tenun : Warna.navy)),
              ]),
            ),
          ),
        ),
      );
}

class _CatCincin extends CustomPainter {
  final double nilai;
  _CatCincin(this.nilai);

  @override
  void paint(Canvas canvas, Size size) {
    final pusat = size.center(Offset.zero);
    final r = size.shortestSide / 2 - 7;
    final kotak = Rect.fromCircle(center: pusat, radius: r);
    canvas.drawCircle(pusat, r, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9
      ..color = Warna.garis);
    canvas.drawCircle(pusat, r - 12, Paint()..color = Warna.lautMuda.withValues(alpha: .6));
    final busur = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9
      ..strokeCap = StrokeCap.round
      ..shader = const SweepGradient(
        startAngle: -math.pi / 2,
        endAngle: 3 * math.pi / 2,
        colors: [Warna.laut, Warna.lautTerang, Warna.kuning, Warna.laut],
        transform: GradientRotation(-math.pi / 2),
      ).createShader(kotak);
    canvas.drawArc(kotak, -math.pi / 2, 2 * math.pi * nilai.clamp(0, 1), false, busur);
  }

  @override
  bool shouldRepaint(_CatCincin old) => old.nilai != nilai;
}

/// Batang gelombang suara yang bergerak di samping cincin.
class _Gelombang extends StatefulWidget {
  final bool balik;
  const _Gelombang({this.balik = false});

  @override
  State<_Gelombang> createState() => _GelombangState();
}

class _GelombangState extends State<_Gelombang> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const dasar = <double>[14, 26, 40, 30, 18];
    return AnimatedBuilder(
      animation: _c,
      builder: (_, _) {
        final batang = [
          for (var i = 0; i < dasar.length; i++)
            Container(
              width: 4,
              margin: const EdgeInsets.symmetric(horizontal: 2),
              height: dasar[i] * (.55 + .45 * math.sin((_c.value * 2 * math.pi) + i * .9).abs()),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(4),
                color: i.isEven ? Warna.laut : Warna.kuning,
              ),
            ),
        ];
        return SizedBox(
          height: 44,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: widget.balik ? batang.reversed.toList() : batang,
          ),
        );
      },
    );
  }
}
