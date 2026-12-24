import 'dart:async';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

/// Warna banner — sama dengan pilihan di dashboard admin.
const _warna = {
  'laut': [Color(0xFF1E74D6), Color(0xFF0B2545)],
  'navy': [Color(0xFF0B2545), Color(0xFF1E3A66)],
  'kuning': [Color(0xFFF5B700), Color(0xFFE07A00)],
  'tenun': [Color(0xFFD64545), Color(0xFF8E1F2B)],
  'hijau': [Color(0xFF12A16B), Color(0xFF0B6B47)],
  'ungu': [Color(0xFF6A3BD9), Color(0xFF3B1F8E)],
};

class Pengumuman {
  final int id;
  final String judul;
  final String? isi, gambar, tautan;
  final String warna;
  Pengumuman.dari(Map<String, dynamic> r)
      : id = (r['id'] as num).toInt(),
        judul = r['judul'] as String,
        isi = r['isi'] as String?,
        gambar = r['gambar'] as String?,
        tautan = r['tautan'] as String?,
        warna = (r['warna'] as String?) ?? 'laut';
}

/// Carousel pengumuman/promo dari admin. Tidak tampil apa pun bila kosong.
/// [app] = 'pelanggan' atau 'mitra'. Ubah [muatUlang] untuk memuat ulang (mis. saat tarik-segarkan).
class BannerPengumuman extends StatefulWidget {
  final String app;
  final int muatUlang;
  final EdgeInsets padding;
  const BannerPengumuman({
    super.key,
    required this.app,
    this.muatUlang = 0,
    this.padding = const EdgeInsets.fromLTRB(20, 18, 20, 0),
  });

  @override
  State<BannerPengumuman> createState() => _BannerPengumumanState();
}

class _BannerPengumumanState extends State<BannerPengumuman> {
  final _halaman = PageController(viewportFraction: 1);
  List<Pengumuman> _list = [];
  int _aktif = 0;
  Timer? _geser;

  @override
  void initState() {
    super.initState();
    _muat();
  }

  @override
  void didUpdateWidget(covariant BannerPengumuman old) {
    super.didUpdateWidget(old);
    if (old.muatUlang != widget.muatUlang) _muat();
  }

  @override
  void dispose() {
    _geser?.cancel();
    _halaman.dispose();
    super.dispose();
  }

  Future<void> _muat() async {
    try {
      final rows = await Supabase.instance.client
          .from('pengumuman')
          .select('id, judul, isi, gambar, tautan, warna')
          .inFilter('target', [widget.app, 'semua'])
          .eq('aktif', true)
          .order('urutan')
          .order('dibuat_at', ascending: false)
          .limit(8);
      if (!mounted) return;
      setState(() {
        _list = [for (final r in rows) Pengumuman.dari(r)];
        _aktif = 0;
      });
      _mulaiGeser();
    } catch (_) {
      // pengumuman bukan fitur utama: diam saja bila gagal
    }
  }

  void _mulaiGeser() {
    _geser?.cancel();
    if (_list.length < 2) return;
    _geser = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!_halaman.hasClients) return;
      final berikut = (_aktif + 1) % _list.length;
      _halaman.animateToPage(berikut, duration: const Duration(milliseconds: 450), curve: Curves.easeOutCubic);
    });
  }

  Future<void> _buka(Pengumuman p) async {
    final t = p.tautan;
    if (t != null && t.isNotEmpty) {
      final uri = Uri.tryParse(t);
      if (uri != null && await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    }
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (p.gambar != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Image.network(p.gambar!, height: 160, width: double.infinity, fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const SizedBox()),
                ),
              const SizedBox(height: 14),
              Text(p.judul, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              if (p.isi != null) ...[
                const SizedBox(height: 8),
                Text(p.isi!, style: const TextStyle(fontSize: 15, height: 1.4)),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_list.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: widget.padding,
      child: Column(
        children: [
          SizedBox(
            height: 118,
            child: PageView.builder(
              controller: _halaman,
              itemCount: _list.length,
              onPageChanged: (i) => setState(() => _aktif = i),
              itemBuilder: (_, i) => _Kartu(p: _list[i], onTap: () => _buka(_list[i])),
            ),
          ),
          if (_list.length > 1) ...[
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < _list.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == _aktif ? 18 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: i == _aktif ? const Color(0xFF1E74D6) : const Color(0xFFD5DCE6),
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _Kartu extends StatelessWidget {
  final Pengumuman p;
  final VoidCallback onTap;
  const _Kartu({required this.p, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final w = _warna[p.warna] ?? _warna['laut']!;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onTap,
          child: Ink(
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: w, begin: Alignment.topLeft, end: Alignment.bottomRight),
              borderRadius: BorderRadius.circular(22),
              boxShadow: [BoxShadow(color: w.first.withValues(alpha: .28), blurRadius: 14, offset: const Offset(0, 6))],
            ),
            child: Stack(
              children: [
                Positioned(
                  right: -24,
                  top: -24,
                  child: Container(
                    width: 100,
                    height: 100,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: .08)),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Row(children: [
                              const Icon(Symbols.campaign_rounded, color: Colors.white, size: 16, fill: 1),
                              const SizedBox(width: 4),
                              Text('INFO JSN',
                                  style: TextStyle(
                                      color: Colors.white.withValues(alpha: .85),
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: .6)),
                            ]),
                            const SizedBox(height: 4),
                            Text(p.judul,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800, height: 1.15)),
                            if (p.isi != null) ...[
                              const SizedBox(height: 3),
                              Text(p.isi!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: Colors.white.withValues(alpha: .9), fontSize: 12.5)),
                            ],
                          ],
                        ),
                      ),
                      if (p.gambar != null) ...[
                        const SizedBox(width: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: Image.network(p.gambar!, width: 84, height: 84, fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => const SizedBox(width: 0)),
                        ),
                      ] else
                        const Icon(Symbols.chevron_right_rounded, color: Colors.white, size: 26),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
