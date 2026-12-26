import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../services/api.dart';
import '../services/notif.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/pengumuman.dart';
import '../widgets/ui.dart';
import 'makanan_page.dart';
import 'pesan_page.dart';
import 'profil_page.dart';
import 'riwayat_page.dart';
import 'status_page.dart';

/// Tampilan tiap layanan. Kode harus sama dengan tabel `layanan`.
const _tampilan = {
  'makan': (Symbols.restaurant_rounded, 'Makanan', Color(0xFFD64545), Color(0xFFFBE7E7)),
  'ojek': (Symbols.two_wheeler_rounded, 'Motor', Color(0xFF1E74D6), Color(0xFFE8F1FC)),
  'mobil': (Symbols.directions_car_rounded, 'Mobil', Color(0xFF0B2545), Color(0xFFE3E8F0)),
  'pickup': (Symbols.local_shipping_rounded, 'Pick-up', Color(0xFF8A5A00), Color(0xFFFFF1D6)),
  'sewa': (Symbols.car_rental_rounded, 'Sewa Kendaraan', Color(0xFF0E7C86), Color(0xFFE0F4F5)),
  'antar': (Symbols.package_2_rounded, 'Antar Barang', Color(0xFFE09A00), Color(0xFFFFF4D1)),
  'beli': (Symbols.shopping_basket_rounded, 'Titip Beli', Color(0xFF1F9D61), Color(0xFFE3F6EC)),
  'suruh': (Symbols.handshake_rounded, 'Suruh Bebas', Color(0xFF7B4FD6), Color(0xFFEFE8FC)),
};

/// Gradasi kotak ikon tiap layanan (terang → gelap).
const _gradasiLayanan = {
  'makan': [Color(0xFFFF7A6B), Color(0xFFD64545)],
  'ojek': [Color(0xFF5AB0FF), Color(0xFF1E5FD6)],
  'mobil': [Color(0xFF4A6FA5), Color(0xFF0B2545)],
  'pickup': [Color(0xFFFFB347), Color(0xFFB86E00)],
  'sewa': [Color(0xFF3CC8C8), Color(0xFF0E7C86)],
  'antar': [Color(0xFFFFCF4D), Color(0xFFF08C00)],
  'beli': [Color(0xFF3EDC9A), Color(0xFF0F9A5E)],
  'suruh': [Color(0xFFB596FF), Color(0xFF6A3BD9)],
};

/// Kotak ikon modern: gradasi, sudut membulat, kilau tipis, bayangan berwarna.
class IkonLayanan extends StatelessWidget {
  final String kode;
  final double ukuran;
  const IkonLayanan(this.kode, {super.key, this.ukuran = 62});

  @override
  Widget build(BuildContext context) {
    final g = _gradasiLayanan[kode] ?? const [Warna.lautTerang, Warna.laut];
    final ikon = _tampilan[kode]?.$1 ?? Symbols.home_repair_service_rounded;
    return Container(
      width: ukuran,
      height: ukuran,
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: g),
        borderRadius: BorderRadius.circular(ukuran * 0.34),
        boxShadow: [BoxShadow(color: g.last.withValues(alpha: 0.35), blurRadius: 14, offset: const Offset(0, 6))],
      ),
      child: Stack(
        children: [
          // kilau di sudut kiri atas
          Positioned(
            left: ukuran * 0.10,
            top: ukuran * 0.08,
            child: Container(
              width: ukuran * 0.42,
              height: ukuran * 0.22,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.22),
                borderRadius: BorderRadius.circular(ukuran),
              ),
            ),
          ),
          Center(
            child: Icon(ikon, fill: 1, weight: 500, color: Colors.white, size: ukuran * 0.50),
          ),
        ],
      ),
    );
  }
}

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
              icon: Icon(Symbols.home_rounded), selectedIcon: Icon(Symbols.home_rounded, fill: 1, weight: 600), label: 'Beranda'),
          NavigationDestination(
              icon: Icon(Symbols.receipt_long_rounded),
              selectedIcon: Icon(Symbols.receipt_long_rounded, fill: 1, weight: 600),
              label: 'Pesanan'),
          NavigationDestination(
              icon: Icon(Symbols.support_agent_rounded),
              selectedIcon: Icon(Symbols.support_agent_rounded, fill: 1, weight: 600),
              label: 'Bantuan'),
          NavigationDestination(
              icon: Icon(Symbols.person_rounded), selectedIcon: Icon(Symbols.person_rounded, fill: 1, weight: 600), label: 'Profil'),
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
  int _muatPengumuman = 0;

  @override
  void initState() {
    super.initState();
    muat();
  }

  Future<void> muat() async {
    _muatPengumuman++; // dipakai saat setState berikutnya
    try {
      final hasil = await Future.wait([
        Api.daftarLayanan(),
        Api.riwayatOrder(),
        Api.profilSaya(),
      ]);
      if (!mounted) return;
      setState(() {
        const urutan = ['makan', 'ojek', 'mobil', 'pickup', 'antar', 'beli', 'suruh'];
        int posisi(String k) => urutan.contains(k) ? urutan.indexOf(k) : 99;
        _layanan = (hasil[0] as List<Layanan>)..sort((a, b) => posisi(a.kode).compareTo(posisi(b.kode)));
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

  /// Menu beranda: "Mobil" membuka pilihan Mobil (penumpang) / Pick-up (barang).
  /// "Sewa Kendaraan" belum ada di database — menu sementara (segera hadir).
  List<Layanan> get _menu => [
        for (final l in _layanan) if (l.kode != 'pickup' || _cari('mobil') == null) l,
        if (_layanan.isNotEmpty) Layanan('sewa', 'Sewa Kendaraan'),
      ];

  void _infoSewa() => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (c) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('Sewa Kendaraan', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              const Text('Segera hadir — sewa langsung dari mitra JSN di sekitar Anda.',
                  style: TextStyle(color: Warna.redup)),
              const SizedBox(height: 14),
              for (final (ikon, judul, sub) in const [
                (Symbols.moped_rounded, 'Sewa Motor', 'Harian / mingguan, dengan atau tanpa helm'),
                (Symbols.directions_car_rounded, 'Sewa Mobil', 'Lepas kunci atau dengan sopir'),
              ])
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: Warna.garis)),
                  child: Row(children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(color: const Color(0xFFE0F4F5), borderRadius: BorderRadius.circular(14)),
                      child: Icon(ikon, color: const Color(0xFF0E7C86), fill: 1),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(judul, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                        Text(sub, style: const TextStyle(color: Warna.redup, fontSize: 12.5)),
                      ]),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(color: Warna.kuningMuda, borderRadius: BorderRadius.circular(99)),
                      child: const Text('Segera', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFF8A6500))),
                    ),
                  ]),
                ),
              const SizedBox(height: 4),
              FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Mengerti')),
            ]),
          ),
        ),
      );

  Future<void> _pilihMobil(Layanan mobil) async {
    final pickup = _cari('pickup');
    if (pickup == null) return _pesan(mobil);
    final l = await showModalBottomSheet<Layanan>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Pilih kendaraan', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            for (final (lay, sub) in [(mobil, 'Antar penumpang & belanjaan'), (pickup, 'Angkut barang besar & pindahan')])
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Material(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => Navigator.pop(c, lay),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: Warna.garis),
                      ),
                      child: Row(children: [
                        IkonLayanan(lay.kode, ukuran: 52),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(lay.nama, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                            Text(sub, style: const TextStyle(color: Warna.redup)),
                          ]),
                        ),
                        const Icon(Symbols.chevron_right_rounded, color: Warna.redup),
                      ]),
                    ),
                  ),
                ),
              ),
          ]),
        ),
      ),
    );
    if (l != null) _pesan(l);
  }

  void _pesan(Layanan l) => Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => l.kode == 'makan' ? const MakananPage() : PesanPage(layanan: l)))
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
          BannerPengumuman(app: 'pelanggan', muatUlang: _muatPengumuman),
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
                  Icon(Symbols.location_on_rounded, fill: 1, size: 15, color: Warna.kuning),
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
      child: GridView.count(
        crossAxisCount: _menu.length > 6 ? 4 : (_menu.length > 4 ? 3 : (_menu.isEmpty ? 1 : _menu.length)),
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        childAspectRatio: _menu.length > 6 ? .8 : (_menu.length > 4 ? 1.15 : .9),
        children: [
          for (final l in _menu)
            InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () {
                  if (l.kode == 'mobil') {
                    _pilihMobil(l);
                  } else if (l.kode == 'sewa') {
                    _infoSewa();
                  } else {
                    _pesan(l);
                  }
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    children: [
                      IkonLayanan(l.kode, ukuran: _menu.length > 4 ? 54 : 62),
                      const SizedBox(height: 8),
                      Text(l.nama,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                    ],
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
                  IkonLayanan(o['layanan'] as String, ukuran: 46),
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
      (Symbols.payments_rounded, 'Bayar tunai', 'Bayar langsung ke mitra setelah sampai.', Color(0xFFFFF4D1), Color(0xFFE09A00)),
      (Symbols.verified_user_rounded, 'Mitra terverifikasi', 'Setiap mitra diperiksa admin JSN.', Color(0xFFE3F6EC), Color(0xFF1F9D61)),
      (Symbols.my_location_rounded, 'Lacak langsung', 'Lihat posisi mitra di peta.', Color(0xFFE8F1FC), Color(0xFF1E74D6)),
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
                Container(
                  width: 42,
                  height: 42,
                  decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                  child: Icon(ikon, fill: 1, color: warna, size: 24),
                ),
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
                const Icon(Symbols.support_agent_rounded, fill: 1, color: Colors.white, size: 40),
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
