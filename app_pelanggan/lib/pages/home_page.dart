import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../services/api.dart';
import '../services/notif.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/ui.dart';
import 'pesan_page.dart';
import 'profil_page.dart';
import 'riwayat_page.dart';
import 'status_page.dart';

/// Tampilan tiap layanan. Kode harus sama dengan tabel `layanan`.
const _tampilan = {
  'ojek': (Icons.two_wheeler_rounded, 'Ojek', Color(0xFF1E74D6), Color(0xFFE8F1FC)),
  'antar': (Icons.inventory_2_rounded, 'Antar Barang', Color(0xFFE09A00), Color(0xFFFFF4D1)),
  'beli': (Icons.shopping_basket_rounded, 'Titip Beli', Color(0xFF1F9D61), Color(0xFFE3F6EC)),
  'suruh': (Icons.handshake_rounded, 'Suruh Bebas', Color(0xFF7B4FD6), Color(0xFFEFE8FC)),
};

/// Kerangka utama dengan menu bawah.
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _tab = 0;
  final _kunciBeranda = GlobalKey<_BerandaTabState>();

  @override
  void initState() {
    super.initState();
    _cekProfil();
    Notif.mulai();
    Notif.saatDiketuk((data) {
      final id = data['order_id'] as String?;
      if (id == null || !mounted) return;
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => StatusPage(orderId: id)));
    });
  }

  /// Minta nomor HP kalau belum ada.
  Future<void> _cekProfil() async {
    final p = await Api.profilSaya();
    if (!mounted) return;
    final noHp = p?['no_hp'] as String?;
    if (noHp == null || noHp.isEmpty) {
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const ProfilPage(wajib: true)),
      );
      _kunciBeranda.currentState?.muat();
      _cekProfil();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _tab,
        children: [
          BerandaTab(key: _kunciBeranda, keRiwayat: () => setState(() => _tab = 1)),
          const RiwayatPage(),
          const _BantuanTab(),
          const ProfilPage(diTab: true),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home_rounded), label: 'Beranda'),
          NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined),
              selectedIcon: Icon(Icons.receipt_long_rounded),
              label: 'Pesanan'),
          NavigationDestination(
              icon: Icon(Icons.support_agent_outlined),
              selectedIcon: Icon(Icons.support_agent_rounded),
              label: 'Bantuan'),
          NavigationDestination(
              icon: Icon(Icons.person_outline_rounded), selectedIcon: Icon(Icons.person_rounded), label: 'Profil'),
        ],
      ),
    );
  }
}

// ======================= BERANDA =======================

class BerandaTab extends StatefulWidget {
  final VoidCallback keRiwayat;
  const BerandaTab({super.key, required this.keRiwayat});

  @override
  State<BerandaTab> createState() => _BerandaTabState();
}

class _BerandaTabState extends State<BerandaTab> {
  List<Layanan> _layanan = [];
  List<Map<String, dynamic>> _terakhir = [];
  String _nama = '';
  bool _memuat = true;
  String? _galat;

  @override
  void initState() {
    super.initState();
    muat();
  }

  Future<void> muat() async {
    try {
      final hasil = await Future.wait([
        Api.daftarLayanan(),
        Api.riwayatOrder(),
        Api.profilSaya(),
      ]);
      if (!mounted) return;
      setState(() {
        _layanan = hasil[0] as List<Layanan>;
        _terakhir = (hasil[1] as List<Map<String, dynamic>>)
            .where((o) => o['status'] == 'selesai')
            .take(6)
            .toList();
        final p = hasil[2] as Map<String, dynamic>?;
        _nama = ((p?['nama'] as String?) ?? '').split(' ').first;
        _memuat = false;
        _galat = null;
      });
    } catch (e) {
      if (mounted) setState(() {
        _memuat = false;
        _galat = '$e';
      });
    }
  }

  void _pesan(Layanan l) => Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => PesanPage(layanan: l)))
      .then((_) => muat());

  Layanan? _cari(String kode) {
    for (final l in _layanan) {
      if (l.kode == kode) return l;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final atas = MediaQuery.of(context).padding.top;
    return RefreshIndicator(
      onRefresh: muat,
      child: ListView(
        padding: EdgeInsets.only(top: atas + 12, bottom: 24),
        children: [
          _kepala(),
          const SizedBox(height: 18),
          Muncul(child: _banner()),
          if (_galat != null)
            Padding(
              padding: const EdgeInsets.all(20),
              child: Text('Tidak bisa memuat data. Tarik ke bawah untuk mencoba lagi.\n$_galat',
                  style: const TextStyle(color: Warna.tenun)),
            ),
          const JudulBagian('Layanan'),
          _memuat ? const _Kerangka(tinggi: 96) : Muncul(tunda: const Duration(milliseconds: 80), child: _layananBaris()),
          if (_terakhir.isNotEmpty) ...[
            JudulBagian('Pesan lagi', aksi: 'Lihat semua', onAksi: widget.keRiwayat),
            Muncul(tunda: const Duration(milliseconds: 140), child: _pesanLagi()),
          ],
          const JudulBagian('Kenapa JSN?'),
          Muncul(tunda: const Duration(milliseconds: 200), child: _alasan()),
        ],
      ),
    );
  }

  Widget _kepala() {
    final inisial = _nama.isEmpty ? '?' : _nama[0].toUpperCase();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: Warna.lautMuda,
            child: Text(inisial, style: const TextStyle(color: Warna.laut, fontWeight: FontWeight.w800, fontSize: 18)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: const [
                  Icon(Icons.location_on_rounded, size: 14, color: Warna.kuning),
                  SizedBox(width: 3),
                  Text('Layanan di', style: TextStyle(color: Warna.redup, fontSize: 12)),
                ]),
                const Text('Flores Timur, NTT',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
              ],
            ),
          ),
          const MerekJsn(ukuran: 22, warna: Warna.navy),
        ],
      ),
    );
  }

  Widget _banner() {
    final ojek = _cari('ojek');
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Container(
        height: 172,
        decoration: BoxDecoration(
          gradient: Warna.gradasi,
          borderRadius: BorderRadius.circular(26),
          boxShadow: [BoxShadow(color: Warna.navy.withValues(alpha: 0.25), blurRadius: 18, offset: const Offset(0, 8))],
        ),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              right: -30,
              top: -30,
              child: Container(
                width: 160, height: 160,
                decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.07)),
              ),
            ),
            Positioned(
              right: -18,
              bottom: 6,
              child: Image.asset('assets/splash_motor.png', width: 190),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 150, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(color: Warna.kuning, borderRadius: BorderRadius.circular(20)),
                    child: const Text('CEPAT & AMAN',
                        style: TextStyle(color: Warna.navy, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 0.5)),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _nama.isEmpty ? 'Mau ke mana hari ini?' : 'Halo $_nama,\nmau ke mana hari ini?',
                    style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800, height: 1.2),
                  ),
                  const Spacer(),
                  SizedBox(
                    height: 36,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 36),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        backgroundColor: Colors.white,
                        foregroundColor: Warna.navy,
                        textStyle: const TextStyle(fontFamily: 'DMSans', fontWeight: FontWeight.w800, fontSize: 13),
                      ),
                      onPressed: ojek == null ? null : () => _pesan(ojek),
                      child: const Text('Pesan ojek →'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _layananBaris() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          for (final l in _layanan)
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => _pesan(l),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    children: [
                      Container(
                        width: 62,
                        height: 62,
                        decoration: BoxDecoration(
                          color: (_tampilan[l.kode]?.$4) ?? Warna.lautMuda,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Icon(_tampilan[l.kode]?.$1 ?? Icons.miscellaneous_services,
                            color: _tampilan[l.kode]?.$3 ?? Warna.laut, size: 30),
                      ),
                      const SizedBox(height: 8),
                      Text(l.nama,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _pesanLagi() {
    return SizedBox(
      height: 118,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        itemCount: _terakhir.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (context, i) {
          final o = _terakhir[i];
          final t = _tampilan[o['layanan']];
          final l = _cari(o['layanan'] as String);
          return InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: l == null ? null : () => _pesan(l),
            child: Container(
              width: 220,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Warna.garis),
              ),
              child: Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(color: t?.$4 ?? Warna.lautMuda, borderRadius: BorderRadius.circular(14)),
                    child: Icon(t?.$1 ?? Icons.history, color: t?.$3 ?? Warna.laut),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(t?.$2 ?? namaLayanan[o['layanan']] ?? '',
                            style: const TextStyle(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 2),
                        Text(
                          (o['alamat_tujuan'] as String?)?.isNotEmpty == true
                              ? 'Ke ${o['alamat_tujuan']}'
                              : 'Pesan lagi',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Warna.redup, fontSize: 12.5),
                        ),
                        const SizedBox(height: 4),
                        Text(rupiah(o['tarif'] as num?),
                            style: const TextStyle(fontWeight: FontWeight.w700, color: Warna.laut)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _alasan() {
    const isi = [
      (Icons.payments_rounded, 'Bayar tunai', 'Bayar langsung ke mitra setelah sampai.', Color(0xFFFFF4D1), Color(0xFFE09A00)),
      (Icons.verified_user_rounded, 'Mitra terverifikasi', 'Setiap mitra diperiksa admin JSN.', Color(0xFFE3F6EC), Color(0xFF1F9D61)),
      (Icons.my_location_rounded, 'Lacak langsung', 'Lihat posisi mitra di peta.', Color(0xFFE8F1FC), Color(0xFF1E74D6)),
    ];
    return SizedBox(
      height: 132,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        itemCount: isi.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (_, i) {
          final (ikon, judul, teks, latar, warna) = isi[i];
          return Container(
            width: 180,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: latar, borderRadius: BorderRadius.circular(20)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(ikon, color: warna, size: 28),
                const Spacer(),
                Text(judul, style: const TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(teks, style: const TextStyle(color: Warna.teks, fontSize: 12.5)),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Kerangka extends StatelessWidget {
  final double tinggi;
  const _Kerangka({required this.tinggi});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Container(
          height: tinggi,
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
        ),
      );
}

// ======================= BANTUAN =======================

class _BantuanTab extends StatelessWidget {
  const _BantuanTab();

  Future<void> _wa() async {
    if (AppConfig.waAdmin.isEmpty) return;
    final teks = Uri.encodeComponent('Halo admin Jasa Suruh Nagi, saya butuh bantuan.');
    await launchUrl(Uri.parse('https://wa.me/${AppConfig.waAdmin}?text=$teks'),
        mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    const tanya = [
      ('Bagaimana cara memesan?', 'Pilih layanan, geser peta ke titik jemput dan tujuan, periksa tarif, lalu tekan Pesan sekarang.'),
      ('Bagaimana cara membayar?', 'Bayar tunai langsung ke mitra setelah sampai. Untuk Titip Beli, harga barang dibayar terpisah.'),
      ('Bisakah saya membatalkan pesanan?', 'Bisa, selama mitra belum menjemput. Buka pesanan lalu tekan Batalkan pesanan.'),
      ('Mitra tidak kunjung datang?', 'Hubungi mitra lewat tombol telepon/WhatsApp di layar pesanan, atau hubungi admin.'),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Bantuan')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(gradient: Warna.gradasi, borderRadius: BorderRadius.circular(22)),
            child: Row(
              children: [
                const Icon(Icons.support_agent_rounded, color: Colors.white, size: 40),
                const SizedBox(width: 14),
                const Expanded(
                  child: Text('Butuh bantuan?\nAdmin JSN siap membantu.',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, height: 1.3)),
                ),
                if (AppConfig.waAdmin.isNotEmpty)
                  FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 40),
                      backgroundColor: Warna.kuning,
                      foregroundColor: Warna.navy,
                    ),
                    onPressed: _wa,
                    child: const Text('WhatsApp'),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const Text('Pertanyaan umum', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          for (final (q, a) in tanya)
            Card(
              elevation: 0,
              color: Colors.white,
              margin: const EdgeInsets.only(bottom: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: const BorderSide(color: Warna.garis),
              ),
              child: ExpansionTile(
                shape: const Border(),
                title: Text(q, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                children: [Text(a, style: const TextStyle(color: Warna.redup))],
              ),
            ),
        ],
      ),
    );
  }
}
