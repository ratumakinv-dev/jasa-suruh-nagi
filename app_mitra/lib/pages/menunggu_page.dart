import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../kendaraan.dart';
import '../services/api.dart';
import '../theme.dart';
import '../widgets/hapus_akun.dart';
import '../widgets/ui.dart';
import 'daftar_page.dart';

/// Pendaftaran sudah lengkap dan sedang diperiksa admin.
class MenungguPage extends StatefulWidget {
  final DataMitra mitra;
  final VoidCallback onMuatUlang;
  const MenungguPage({super.key, required this.mitra, required this.onMuatUlang});

  @override
  State<MenungguPage> createState() => _MenungguPageState();
}

class _MenungguPageState extends State<MenungguPage> with SingleTickerProviderStateMixin {
  late final AnimationController _putar =
      AnimationController(vsync: this, duration: const Duration(seconds: 3))..repeat();
  final Map<String, String> _link = {};

  @override
  void initState() {
    super.initState();
    for (final e in widget.mitra.foto.entries) {
      final p = e.value;
      if (p == null) continue;
      Api.linkDokumen(p).then((l) {
        if (mounted) setState(() => _link[e.key] = l);
      }).catchError((_) {});
    }
  }

  @override
  void dispose() {
    _putar.dispose();
    super.dispose();
  }

  void _ubah() {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => DaftarPage(
        awal: widget.mitra,
        onSelesai: () {
          Navigator.of(context).popUntil((r) => r.isFirst);
          widget.onMuatUlang();
        },
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final atas = MediaQuery.paddingOf(context).top;
    return Scaffold(
      backgroundColor: Warna.pasir,
      body: RefreshIndicator(
        onRefresh: () async => widget.onMuatUlang(),
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            Container(
              padding: EdgeInsets.fromLTRB(24, atas + 8, 8, 30),
              decoration: const BoxDecoration(
                gradient: Warna.gradasi,
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
              ),
              child: Column(
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: PopupMenuButton<String>(
                      icon: const Icon(Symbols.more_vert_rounded, color: Colors.white),
                      onSelected: (v) {
                        if (v == 'keluar') Api.keluar();
                        if (v == 'hapus') konfirmasiHapusAkun(context);
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'keluar', child: Text('Keluar')),
                        PopupMenuItem(value: 'hapus', child: Text('Hapus akun', style: TextStyle(color: Warna.tenun))),
                      ],
                    ),
                  ),
                  RotationTransition(
                    turns: CurvedAnimation(parent: _putar, curve: Curves.easeInOutCubic),
                    child: Container(
                      width: 84,
                      height: 84,
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: .15), shape: BoxShape.circle),
                      child: const Icon(Symbols.hourglass_top_rounded, color: Colors.white, size: 44, fill: 1),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text('Pendaftaran sedang diperiksa',
                      style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 6),
                  const Padding(
                    padding: EdgeInsets.only(right: 16),
                    child: Text(
                      'Admin JSN sedang memeriksa data dan foto dokumen Anda. '
                      'Anda akan mendapat notifikasi setelah selesai.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white70, height: 1.4),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _kartu(Column(children: const [
                    _Tahap(ikon: Symbols.send_rounded, judul: 'Pendaftaran terkirim', sub: 'Data & 4 foto dokumen', status: 2),
                    _Tahap(ikon: Symbols.fact_check_rounded, judul: 'Diperiksa admin', sub: 'Biasanya 1×24 jam kerja', status: 1),
                    _Tahap(
                        ikon: Symbols.verified_rounded,
                        judul: 'Akun aktif',
                        sub: 'Nyalakan "Siap terima order"',
                        status: 0,
                        terakhir: true),
                  ])),
                  const SizedBox(height: 12),
                  _kartu(Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        const Expanded(
                          child: Text('Data yang dikirim',
                              style: TextStyle(fontWeight: FontWeight.w800, color: Warna.redup)),
                        ),
                        TextButton.icon(
                          onPressed: _ubah,
                          icon: const Icon(Symbols.edit_rounded, size: 18),
                          label: const Text('Ubah'),
                        ),
                      ]),
                      Row(children: [
                        Icon(kendaraanDari(widget.mitra.kendaraan).ikon, color: Warna.laut, fill: 1),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                              '${kendaraanDari(widget.mitra.kendaraan).label} · ${widget.mitra.plat ?? '-'}'
                              '${widget.mitra.merk == null ? '' : '\n${widget.mitra.merk}'}',
                              style: const TextStyle(fontWeight: FontWeight.w700, color: Warna.teks)),
                        ),
                      ]),
                      const SizedBox(height: 12),
                      GridView.count(
                        crossAxisCount: 3,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        mainAxisSpacing: 8,
                        crossAxisSpacing: 8,
                        childAspectRatio: .85,
                        children: [for (final d in jenisDokumen) _mini(d.kode, d.label)],
                      ),
                    ],
                  )),
                  const SizedBox(height: 20),
                  TombolGradasi(label: 'Periksa status', ikon: Symbols.refresh_rounded, onPressed: widget.onMuatUlang),
                  if (AppConfig.waAdmin.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(50),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
                      ),
                      onPressed: () => launchUrl(
                        Uri.parse('https://wa.me/${AppConfig.waAdmin}?text='
                            '${Uri.encodeComponent('Halo admin JSN, saya sudah mendaftar sebagai mitra dan menunggu verifikasi.')}'),
                        mode: LaunchMode.externalApplication,
                      ),
                      icon: const Icon(Symbols.chat_rounded),
                      label: const Text('Tanya admin lewat WhatsApp'),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _kartu(Widget isi) => Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 16),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
        child: isi,
      );

  Widget _mini(String kode, String label) {
    final l = _link[kode];
    return Column(children: [
      AspectRatio(
        aspectRatio: 1,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: l == null
              ? Container(color: Warna.lautMuda, child: const Icon(Symbols.image_rounded, color: Warna.laut))
              : Image.network(l, fit: BoxFit.cover, errorBuilder: (_, _, _) => Container(color: Warna.lautMuda)),
        ),
      ),
      const SizedBox(height: 4),
      Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10.5, color: Warna.redup)),
    ]);
  }
}

/// Satu baris garis waktu. status: 2 = selesai, 1 = sedang, 0 = belum.
class _Tahap extends StatelessWidget {
  final IconData ikon;
  final String judul;
  final String sub;
  final int status;
  final bool terakhir;
  const _Tahap({required this.ikon, required this.judul, required this.sub, required this.status, this.terakhir = false});

  @override
  Widget build(BuildContext context) {
    final warna = switch (status) { 2 => const Color(0xFF12A16B), 1 => Warna.laut, _ => Warna.garis };
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: status == 0 ? Colors.white : warna,
                shape: BoxShape.circle,
                border: Border.all(color: warna, width: 2),
              ),
              child: Icon(status == 2 ? Symbols.check_rounded : ikon,
                  size: 19, fill: 1, color: status == 0 ? Warna.redup : Colors.white),
            ),
            if (!terakhir)
              Expanded(
                child: Container(width: 2, margin: const EdgeInsets.symmetric(vertical: 2), color: warna),
              ),
          ]),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: 6, bottom: terakhir ? 0 : 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(judul,
                      style: TextStyle(
                          fontWeight: FontWeight.w800, color: status == 0 ? Warna.redup : Warna.teks)),
                  Text(sub, style: const TextStyle(fontSize: 12.5, color: Warna.redup)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
