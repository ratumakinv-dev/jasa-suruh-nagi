import 'package:flutter/material.dart';

import '../theme.dart';
import 'ui.dart';

/// Header bergradasi untuk halaman masuk/daftar: merek, slogan, gambar motor.
/// [masuk] 0→1 menggerakkan header turun dari atas lalu motor masuk dari kanan.
class HeaderMasuk extends StatelessWidget {
  final double tinggi;
  final Animation<double> masuk;
  final String slogan;
  final Widget? kiriAtas;
  /// Keterangan aplikasi di bawah merek, mis. 'MITRA' / 'MERCHANT'.
  final String? peran;
  final IconData? ikonPeran;
  const HeaderMasuk({
    super.key,
    required this.tinggi,
    required this.masuk,
    required this.slogan,
    this.kiriAtas,
    this.peran,
    this.ikonPeran,
  });

  @override
  Widget build(BuildContext context) {
    final atas = MediaQuery.of(context).padding.top;
    final lebarMotor = (MediaQuery.of(context).size.width * 0.54).clamp(170.0, 300.0);
    return AnimatedBuilder(
      animation: masuk,
      builder: (context, _) {
        final t = masuk.value;
        double cl(double v) => v.clamp(0.0, 1.0);
        final turun = Curves.easeOutCubic.transform(cl(t / 0.55));
        final motor = Curves.easeOutBack.transform(cl((t - 0.40) / 0.45));
        final teks = Curves.easeOutCubic.transform(cl((t - 0.30) / 0.40));
        return Transform.translate(
          offset: Offset(0, -tinggi * (1 - turun)),
          child: Container(
            height: tinggi,
            width: double.infinity,
            decoration: const BoxDecoration(
              gradient: Warna.gradasi,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(36)),
            ),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // lingkaran hiasan
                Positioned(
                  right: -60,
                  top: -40,
                  child: Container(
                    width: 220,
                    height: 220,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.06)),
                  ),
                ),
                Positioned(
                  right: 30,
                  bottom: 10,
                  child: Container(
                    width: 150,
                    height: 150,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(colors: [
                        Warna.kuning.withValues(alpha: 0.35),
                        Warna.kuning.withValues(alpha: 0),
                      ]),
                    ),
                  ),
                ),
                Positioned(
                  left: 24,
                  top: atas + 18,
                  right: lebarMotor * 0.62,
                  child: Opacity(
                    opacity: teks,
                    child: Transform.translate(
                      offset: Offset(0, 12 * (1 - teks)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (kiriAtas != null) ...[kiriAtas!, const SizedBox(height: 8)],
                          const MerekJsn(ukuran: 34),
                          if (peran != null) ...[
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.fromLTRB(10, 5, 12, 5),
                              decoration: BoxDecoration(
                                color: Warna.kuning,
                                borderRadius: BorderRadius.circular(30),
                              ),
                              child: Row(mainAxisSize: MainAxisSize.min, children: [
                                if (ikonPeran != null) ...[
                                  Icon(ikonPeran, size: 16, color: Warna.navy),
                                  const SizedBox(width: 5),
                                ],
                                Text(peran!,
                                    style: const TextStyle(
                                        color: Warna.navy,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 1.2)),
                              ]),
                            ),
                          ],
                          const SizedBox(height: 10),
                          Text(
                            slogan,
                            style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.85), fontSize: 14, height: 1.35),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: -10 - 240 * (1 - motor),
                  bottom: 8,
                  child: Opacity(
                    opacity: cl(motor),
                    child: Image.asset('assets/splash_motor.png', width: lebarMotor),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
