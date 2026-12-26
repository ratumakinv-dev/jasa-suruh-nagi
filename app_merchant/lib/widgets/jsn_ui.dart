import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../services/api.dart';
import '../theme.dart';
import 'ui.dart';

const hijau = Color(0xFF22B573);
const hijauTua = Color(0xFF0F9A5E);

/// Tombol utama biru (gaya desain JSN Merchant).
class TombolBiru extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool memuat;
  final IconData? ikon;
  final Color warna;
  const TombolBiru({super.key, required this.label, this.onPressed, this.memuat = false, this.ikon, this.warna = Warna.laut});

  @override
  Widget build(BuildContext context) {
    final aktif = onPressed != null && !memuat;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: aktif ? 1 : .6,
      child: Material(
        color: warna,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: aktif ? onPressed : null,
          child: SizedBox(
            height: 52,
            child: Center(
              child: memuat
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                  : Row(mainAxisSize: MainAxisSize.min, children: [
                      if (ikon != null) ...[Icon(ikon, color: Colors.white, size: 20, fill: 1), const SizedBox(width: 8)],
                      Flexible(
                        child: Text(label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800, letterSpacing: .3)),
                      ),
                    ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Kartu putih bersudut 16 dengan bayangan halus.
class Kartu extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final Color warna;
  final VoidCallback? onTap;
  const Kartu({super.key, required this.child, this.padding = const EdgeInsets.all(14), this.margin, this.warna = Colors.white, this.onTap});

  @override
  Widget build(BuildContext context) => Container(
        margin: margin,
        decoration: BoxDecoration(
          color: warna,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [BoxShadow(color: Warna.navy.withValues(alpha: .07), blurRadius: 14, offset: const Offset(0, 4))],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Padding(padding: padding, child: child),
          ),
        ),
      );
}

/// Logo "MITRA JSN RESTO".
class LogoResto extends StatelessWidget {
  const LogoResto({super.key});

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: .12), borderRadius: BorderRadius.circular(10)),
          child: const Icon(Symbols.storefront_rounded, color: Warna.kuning, fill: 1, size: 21),
        ),
        const SizedBox(width: 8),
        const Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text('MITRA',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12, letterSpacing: 1.5, height: 1)),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            MerekJsn(ukuran: 21),
            SizedBox(width: 4),
            Padding(
              padding: EdgeInsets.only(bottom: 2),
              child: Text('RESTO',
                  style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w800, fontSize: 8.5, letterSpacing: 1)),
            ),
          ]),
        ]),
      ]);
}

/// Label status berwarna kecil.
class Lencana extends StatelessWidget {
  final String teks;
  final Color warna;
  const Lencana(this.teks, this.warna, {super.key});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: warna, borderRadius: BorderRadius.circular(8)),
        child: Text(teks, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12)),
      );
}

/// Status pesanan untuk tampilan: (teks, warna).
(String, Color) statusPesanan(String status, String? statusMerchant) => switch ((status, statusMerchant)) {
      ('batal', 'ditolak') => ('Ditolak', Warna.tenun),
      ('batal', _) => ('Dibatalkan', Warna.tenun),
      ('selesai', _) => ('Selesai', hijau),
      ('dijemput' || 'dalam_perjalanan', _) => ('Diantar kurir', const Color(0xFF6A3BD9)),
      (_, 'baru') => ('Pesanan baru', const Color(0xFFE07A00)),
      (_, 'diproses') => ('Disiapkan', Warna.laut),
      (_, 'siap') => ('Siap diambil', const Color(0xFF0F8F86)),
      _ => (status, Warna.redup),
    };

/// Cincin hitung mundur bergradasi biru → kuning.
class CincinHitung extends StatelessWidget {
  final double nilai; // 0..1
  final String teks;
  final String atas;
  final bool genting;
  final double ukuran;
  const CincinHitung({super.key, required this.nilai, required this.teks, this.atas = 'TERIMA DALAM', this.genting = false, this.ukuran = 124});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: ukuran,
        height: ukuran,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: nilai.clamp(0.0, 1.0)),
          duration: const Duration(milliseconds: 900),
          builder: (_, v, _) => CustomPaint(
            painter: _CatCincin(v),
            child: Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(atas, style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Warna.navy, letterSpacing: .5)),
                FittedBox(
                  child: Text(teks,
                      style: TextStyle(
                          fontSize: ukuran * .26,
                          height: 1.05,
                          fontWeight: FontWeight.w800,
                          color: genting ? Warna.tenun : Warna.navy)),
                ),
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
    canvas.drawCircle(pusat, r - 12, Paint()..color = Warna.kuningMuda.withValues(alpha: .7));
    final busur = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9
      ..strokeCap = StrokeCap.round
      ..shader = const SweepGradient(
        colors: [Warna.kuning, Color(0xFFFFD84D), Warna.laut, Warna.kuning],
        transform: GradientRotation(-math.pi / 2),
      ).createShader(kotak);
    canvas.drawArc(kotak, -math.pi / 2, 2 * math.pi * nilai, false, busur);
  }

  @override
  bool shouldRepaint(_CatCincin old) => old.nilai != nilai;
}

/// Gelombang sinyal (lengkung) di kiri/kanan cincin.
class Sinyal extends StatefulWidget {
  final bool kanan;
  const Sinyal({super.key, this.kanan = false});

  @override
  State<Sinyal> createState() => _SinyalState();
}

class _SinyalState extends State<Sinyal> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, _) => CustomPaint(size: const Size(26, 56), painter: _CatSinyal(_c.value, widget.kanan)),
      );
}

class _CatSinyal extends CustomPainter {
  final double t;
  final bool kanan;
  _CatSinyal(this.t, this.kanan);

  @override
  void paint(Canvas canvas, Size s) {
    for (var i = 0; i < 2; i++) {
      final a = (1 - ((t + i * .5) % 1)).clamp(.15, 1.0);
      final p = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5
        ..strokeCap = StrokeCap.round
        ..color = Warna.kuning.withValues(alpha: a);
      final r = 14.0 + i * 10;
      final pusat = Offset(kanan ? -4 : s.width + 4, s.height / 2);
      final kotak = Rect.fromCircle(center: pusat, radius: r);
      canvas.drawArc(kotak, kanan ? -.7 : math.pi - .7, 1.4, false, p);
    }
  }

  @override
  bool shouldRepaint(_CatSinyal old) => old.t != t;
}

String duaAngka(int n) => n.toString().padLeft(2, '0');
String jamMenit(DateTime d) => '${duaAngka(d.hour)}:${duaAngka(d.minute)}';

const namaBulan = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];
const namaBulanPanjang = [
  'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'
];

/// "Hari ini, 14:20" / "Kemarin, 12:15" / "3 Des, 09:10".
String waktuSingkat(DateTime d) {
  final k = DateTime.now();
  final hari = DateTime(d.year, d.month, d.day);
  final ini = DateTime(k.year, k.month, k.day);
  final selisih = ini.difference(hari).inDays;
  final tgl = selisih == 0 ? 'Hari ini' : selisih == 1 ? 'Kemarin' : '${d.day} ${namaBulan[d.month - 1]}';
  return '$tgl, ${jamMenit(d)}';
}

String singkatNama(String n) {
  final b = n.trim().split(RegExp(r'\s+'));
  if (b.length < 2) return n.trim();
  return '${b.first} ${b[1].characters.first}.';
}

/// Ringkasan isi pesanan, mis. "2x Kopi Susu, 1x Roti Bakar".
String ringkasItem(List<ItemPesanan> items, {int maks = 2}) {
  final teks = [for (final i in items.take(maks)) '${i.jumlah}x ${i.nama}'].join(', ');
  return items.length > maks ? '$teks, +${items.length - maks} lagi' : teks;
}
