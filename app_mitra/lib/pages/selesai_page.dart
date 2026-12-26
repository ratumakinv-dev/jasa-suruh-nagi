import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../services/api.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/kartu_tawaran.dart' show TombolUtama;

/// Layar "Pesanan Selesai!" + rincian pendapatan + rating untuk pelanggan.
class SelesaiPage extends StatefulWidget {
  final OrderAktif order;
  const SelesaiPage({super.key, required this.order});

  @override
  State<SelesaiPage> createState() => _SelesaiPageState();
}

class _SelesaiPageState extends State<SelesaiPage> {
  int _bintang = 0;
  bool _kirim = false;

  OrderAktif get o => widget.order;

  /// Komisi aplikasi per order. Saat ini 0 (gratis selama masa uji coba).
  static const _komisi = 0;

  Future<void> _kembali() async {
    if (_bintang > 0) {
      setState(() => _kirim = true);
      try {
        await Api.nilaiPelanggan(o.id, _bintang, '');
      } catch (_) {
        // rating opsional: tetap kembali walau gagal
      }
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final ongkir = o.tarif ?? 0;
    final bersih = ongkir - _komisi;
    final kode = 'JSN-${o.id.replaceAll('-', '').substring(0, 6).toUpperCase()}';
    final depan = o.pelangganNama.trim().split(' ').first;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (sudah, _) {
        if (!sudah) _kembali();
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 36, 20, 24),
            children: [
              Center(
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: .4, end: 1),
                  duration: const Duration(milliseconds: 600),
                  curve: Curves.elasticOut,
                  builder: (_, v, c) => Transform.scale(scale: v, child: c),
                  child: Container(
                    width: 96,
                    height: 96,
                    decoration: BoxDecoration(
                      color: const Color(0xFF22B573),
                      shape: BoxShape.circle,
                      boxShadow: [BoxShadow(color: const Color(0xFF22B573).withValues(alpha: .35), blurRadius: 24)],
                    ),
                    child: const Icon(Symbols.check_rounded, color: Colors.white, size: 58, weight: 700),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              const Text('Pesanan Selesai!',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: Warna.teks)),
              const SizedBox(height: 26),
              const Text('Rincian Pendapatan',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Warna.teks)),
              Text('Order #$kode', textAlign: TextAlign.center, style: const TextStyle(color: Warna.redup)),
              const SizedBox(height: 14),
              _kartu(Column(children: [
                _baris('Pendapatan Bersih:', '+${rupiah(bersih)}',
                    warna: const Color(0xFF0F9A5E), besar: true),
                _pisah(),
                _baris('Tunai Diterima:', rupiah(o.totalBayar)),
                if (o.makan) ...[
                  _pisah(),
                  _baris('Talangan makanan (ke toko):', '-${rupiah(o.totalMakanan)}'),
                ],
                _pisah(),
                _baris('Komisi Sistem:', rupiah(_komisi), catatan: _komisi == 0 ? 'Gratis selama masa uji coba' : null),
              ])),
              const SizedBox(height: 16),
              _kartu(Column(children: [
                Text('Beri rating untuk $depan',
                    style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: Warna.teks)),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 1; i <= 5; i++)
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          setState(() => _bintang = i);
                        },
                        icon: Icon(Symbols.star_rounded,
                            size: 38, fill: i <= _bintang ? 1 : 0, color: i <= _bintang ? Warna.kuning : Warna.redup),
                      ),
                  ],
                ),
                if (_bintang == 0)
                  const Text('Ketuk bintang (opsional)', style: TextStyle(fontSize: 12, color: Warna.redup)),
              ])),
              const SizedBox(height: 28),
              TombolUtama(
                label: 'KEMBALI KE DASHBOARD / SIAP TERIMA ORDER',
                memuat: _kirim,
                onPressed: _kirim ? null : _kembali,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _kartu(Widget child) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Warna.garis),
          boxShadow: [BoxShadow(color: Warna.navy.withValues(alpha: .05), blurRadius: 12, offset: const Offset(0, 4))],
        ),
        child: child,
      );

  Widget _pisah() => const Divider(height: 20, color: Warna.garis);

  Widget _baris(String label, String nilai, {Color warna = Warna.teks, bool besar = false, String? catatan}) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: const TextStyle(fontWeight: FontWeight.w700, color: Warna.teks)),
              if (catatan != null) Text(catatan, style: const TextStyle(fontSize: 11.5, color: Warna.redup)),
            ]),
          ),
          Text(nilai, style: TextStyle(fontSize: besar ? 18 : 15, fontWeight: FontWeight.w800, color: warna)),
        ],
      );
}
