import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../services/api.dart';
import '../theme.dart';
import '../widgets/hapus_akun.dart';
import '../widgets/ui.dart';
import 'daftar_toko_page.dart';

/// Toko sudah didaftarkan dan sedang diperiksa admin.
class MenungguPage extends StatelessWidget {
  final Toko toko;
  final VoidCallback onMuatUlang;
  const MenungguPage({super.key, required this.toko, required this.onMuatUlang});

  @override
  Widget build(BuildContext context) {
    final atas = MediaQuery.paddingOf(context).top;
    return Scaffold(
      backgroundColor: Warna.pasir,
      body: RefreshIndicator(
        onRefresh: () async => onMuatUlang(),
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            Container(
              padding: EdgeInsets.fromLTRB(24, atas + 8, 8, 30),
              decoration: const BoxDecoration(
                gradient: Warna.gradasi,
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
              ),
              child: Column(children: [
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
                Container(
                  width: 96,
                  height: 96,
                  padding: const EdgeInsets.all(4),
                  decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                  child: CircleAvatar(
                    backgroundColor: Warna.lautMuda,
                    backgroundImage: toko.foto == null ? null : NetworkImage(toko.foto!),
                    child: toko.foto == null ? const Icon(Symbols.storefront_rounded, color: Warna.laut, size: 40) : null,
                  ),
                ),
                const SizedBox(height: 14),
                Text(toko.nama, style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                const Text('Toko sedang diperiksa admin JSN',
                    style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                  child: const Column(children: [
                    _Tahap(ikon: Symbols.send_rounded, judul: 'Pendaftaran terkirim', sub: 'Data & lokasi toko', status: 2),
                    _Tahap(ikon: Symbols.fact_check_rounded, judul: 'Diperiksa admin', sub: 'Biasanya 1×24 jam kerja', status: 1),
                    _Tahap(
                        ikon: Symbols.storefront_rounded,
                        judul: 'Toko aktif',
                        sub: 'Isi menu lalu tekan "Buka toko"',
                        status: 0,
                        terakhir: true),
                  ]),
                ),
                const SizedBox(height: 20),
                TombolGradasi(label: 'Periksa status', ikon: Symbols.refresh_rounded, onPressed: onMuatUlang),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
                  ),
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => DaftarTokoPage(
                      awal: toko,
                      onSelesai: () {
                        Navigator.of(context).pop();
                        onMuatUlang();
                      },
                    ),
                  )),
                  icon: const Icon(Symbols.edit_rounded),
                  label: const Text('Ubah data toko'),
                ),
                if (AppConfig.waAdmin.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  TextButton.icon(
                    onPressed: () => launchUrl(
                      Uri.parse('https://wa.me/${AppConfig.waAdmin}?text='
                          '${Uri.encodeComponent('Halo admin JSN, saya sudah mendaftarkan toko ${toko.nama}.')}'),
                      mode: LaunchMode.externalApplication,
                    ),
                    icon: const Icon(Symbols.chat_rounded),
                    label: const Text('Tanya admin lewat WhatsApp'),
                  ),
                ],
              ]),
            ),
          ],
        ),
      ),
    );
  }
}

class _Tahap extends StatelessWidget {
  final IconData ikon;
  final String judul;
  final String sub;
  final int status; // 2 selesai, 1 sedang, 0 belum
  final bool terakhir;
  const _Tahap({required this.ikon, required this.judul, required this.sub, required this.status, this.terakhir = false});

  @override
  Widget build(BuildContext context) {
    final warna = switch (status) { 2 => const Color(0xFF12A16B), 1 => Warna.laut, _ => Warna.garis };
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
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
            Expanded(child: Container(width: 2, margin: const EdgeInsets.symmetric(vertical: 2), color: warna)),
        ]),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(top: 6, bottom: terakhir ? 0 : 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(judul, style: TextStyle(fontWeight: FontWeight.w800, color: status == 0 ? Warna.redup : Warna.teks)),
              Text(sub, style: const TextStyle(fontSize: 12.5, color: Warna.redup)),
            ]),
          ),
        ),
      ]),
    );
  }
}
