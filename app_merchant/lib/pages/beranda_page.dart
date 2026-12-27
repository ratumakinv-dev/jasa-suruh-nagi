import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../services/api.dart';
import '../services/notif.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/foto_profil.dart';
import '../widgets/hapus_akun.dart';
import '../widgets/jsn_ui.dart';
import '../widgets/kartu_pesanan_baru.dart';
import 'daftar_toko_page.dart';
import 'detail_pesanan_page.dart';
import 'laporan_page.dart';
import 'menu_form_page.dart';
import 'promo_page.dart';
import 'ulasan_page.dart';

/// Beranda JSN Merchant: Beranda · Pesanan · Menu · Profil.
class BerandaPage extends StatefulWidget {
  final Toko awal;
  final VoidCallback onMuatUlang;
  const BerandaPage({super.key, required this.awal, required this.onMuatUlang});

  @override
  State<BerandaPage> createState() => _BerandaPageState();
}

class _BerandaPageState extends State<BerandaPage> with WidgetsBindingObserver {
  late Toko _toko = widget.awal;
  late bool _buka = widget.awal.buka;
  String _namaPemilik = '';
  String? _fotoPemilik;
  bool _gantiFoto = false;
  bool _ubahBuka = false;
  ({double? rata, int jumlah, List<int> per})? _rating;
  int _tab = 0;

  /// Pesanan aktif + 2 hari terakhir (realtime). Dipakai juga oleh halaman detail.
  final _data = ValueNotifier<List<Pesanan>>([]);
  List<Pesanan> get _pesanan => _data.value;

  // Riwayat (tab Pesanan)
  int _filter = 0; // 0 aktif, 1 semua, 2 selesai, 3 dibatalkan
  List<Pesanan> _riwayat = [];
  bool _muatRiwayat = false;

  // Menu
  List<Menu> _menu = [];
  bool _memuatMenu = true;
  final _cariMenu = TextEditingController();
  String? _kategoriMenu;

  final Set<String> _ditunda = {}; // pesanan baru yang kartunya ditutup sementara
  bool _prosesBaru = false;

  RealtimeChannel? _channel;
  StreamSubscription<dynamic>? _subNotif;
  Timer? _poll;
  Timer? _detik;
  final _bunyi = AudioPlayer();
  bool _berbunyi = false;
  bool _suara = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _bunyi.setReleaseMode(ReleaseMode.loop);
    _channel = Api.dengarkan(_toko.id, _muatPesanan);
    _poll = Timer.periodic(const Duration(seconds: 12), (_) => _muatPesanan());
    _detik = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _baruTampil != null) setState(() {}); // hitung mundur
    });
    Notif.mulai();
    _subNotif = Notif.pesanMasuk.listen((_) => _muatPesanan());
    Notif.saatDiketuk((_) {
      setState(() {
        _tab = 0;
        _ditunda.clear();
      });
      _muatPesanan();
    });
    SharedPreferences.getInstance().then((p) {
      if (mounted) setState(() => _suara = p.getBool('suara_pesanan') ?? true);
    }).catchError((_) {});
    _muatPesanan();
    _muatMenu();
    _muatRating();
    Api.profilSaya().then((p) {
      if (p == null || !mounted) return;
      setState(() {
        _namaPemilik = (p['nama'] as String?) ?? '';
        _fotoPemilik = p['foto_url'] as String?;
      });
    }).catchError((_) {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_channel != null) supabase.removeChannel(_channel!);
    _subNotif?.cancel();
    _poll?.cancel();
    _detik?.cancel();
    _bunyi.dispose();
    _data.dispose();
    _cariMenu.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _muatPesanan();
  }

  // ---------------- Data ----------------
  Future<void> _muatPesanan() async {
    try {
      final p = await Api.pesanan();
      if (!mounted) return;
      _data.value = p;
      _ditunda.removeWhere((id) => !p.any((x) => x.id == id && x.baru));
      setState(() {});
      _aturBunyi();
    } catch (_) {}
  }

  Future<void> _muatRiwayatPesanan() async {
    setState(() => _muatRiwayat = true);
    try {
      final k = DateTime.now();
      final r = await Api.riwayat(k.subtract(const Duration(days: 30)), k.add(const Duration(minutes: 1)));
      if (mounted) setState(() => _riwayat = r);
    } catch (e) {
      _pesan('Riwayat gagal dimuat: $e');
    } finally {
      if (mounted) setState(() => _muatRiwayat = false);
    }
  }

  Future<void> _muatMenu() async {
    try {
      final m = await Api.daftarMenu(_toko.id);
      if (mounted) setState(() => _menu = m);
    } catch (_) {
    } finally {
      if (mounted) setState(() => _memuatMenu = false);
    }
  }

  Future<void> _muatRating() async {
    try {
      final r = await Api.ratingToko(_toko.id);
      if (mounted) setState(() => _rating = r);
    } catch (_) {}
  }

  void _bukaUlasan() => Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => UlasanPage(toko: _toko)))
      .then((_) => _muatRating());

  Future<void> _bukaPromo() async {
    final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => PromoPage(toko: _toko)));
    if (ok == true) {
      await _muatToko();
      _pesan('Promo & tampilan toko disimpan.');
    }
  }

  Future<void> _muatToko() async {
    final t = await Api.tokoSaya();
    if (t != null && mounted) {
      setState(() {
        _toko = t;
        _buka = t.buka;
      });
    }
  }

  Pesanan? get _baruTampil {
    for (final p in _pesanan) {
      if (p.baru && !_ditunda.contains(p.id)) return p;
    }
    return null;
  }

  void _aturBunyi() {
    final adaBaru = _pesanan.any((p) => p.baru);
    if (adaBaru && !_berbunyi && _suara) {
      _berbunyi = true;
      _bunyi.play(AssetSource('tawaran.wav'));
      HapticFeedback.heavyImpact();
    } else if ((!adaBaru || !_suara) && _berbunyi) {
      _berbunyi = false;
      _bunyi.stop();
    }
  }

  void _pesan(String s) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));
  }

  Future<void> _gantiBuka(bool v) async {
    if (v && _menu.where((m) => m.tersedia).isEmpty) {
      _pesan('Tambahkan minimal satu menu yang tersedia dulu.');
      setState(() => _tab = 2);
      return;
    }
    HapticFeedback.mediumImpact();
    setState(() => _ubahBuka = true);
    try {
      await Api.setBuka(_toko.id, v);
      setState(() => _buka = v);
    } catch (e) {
      _pesan('Gagal: $e');
    } finally {
      if (mounted) setState(() => _ubahBuka = false);
    }
  }

  Future<void> _terima(Pesanan p) async {
    final menit = await pilihEstimasi(context);
    if (menit == null) return;
    setState(() => _prosesBaru = true);
    try {
      await Api.proses(p.id, menit: menit);
      HapticFeedback.mediumImpact();
      await _muatPesanan();
      if (mounted) _bukaDetail(_pesanan.firstWhere((x) => x.id == p.id, orElse: () => p));
    } on PostgrestException catch (e) {
      _pesan(e.message);
      _muatPesanan();
    } catch (e) {
      _pesan('Gagal: $e');
    } finally {
      if (mounted) setState(() => _prosesBaru = false);
    }
  }

  Future<void> _tolak(Pesanan p) async {
    final alasan = TextEditingController();
    final pilihan = ['Bahan habis', 'Toko segera tutup', 'Pesanan terlalu banyak'];
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: const Text('Tolak pesanan?'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final a in pilihan) ActionChip(label: Text(a), onPressed: () => set(() => alasan.text = a)),
            ]),
            const SizedBox(height: 8),
            TextField(controller: alasan, decoration: const InputDecoration(hintText: 'Alasan untuk pelanggan')),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Warna.tenun),
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Tolak'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    setState(() => _prosesBaru = true);
    try {
      await Api.tolak(p.id, alasan.text);
      _pesan('Pesanan ditolak.');
    } on PostgrestException catch (e) {
      _pesan(e.message);
    } catch (e) {
      _pesan('Gagal: $e');
    } finally {
      if (mounted) setState(() => _prosesBaru = false);
      _muatPesanan();
    }
  }

  void _bukaDetail(Pesanan p) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => DetailPesananPage(awal: p, toko: _toko, data: _data, muatUlang: _muatPesanan),
    ));
  }

  Future<void> _bukaUrl(String url) => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

  void _keTabPesanan(int filter) {
    setState(() {
      _tab = 1;
      _filter = filter;
    });
    if (filter != 0) _muatRiwayatPesanan();
  }

  // ---------------- Tampilan ----------------
  @override
  Widget build(BuildContext context) {
    final aktif = _pesanan.where((p) => p.aktif).length;
    final baru = _baruTampil;
    return Scaffold(
      backgroundColor: Warna.pasir,
      body: Stack(children: [
        IndexedStack(index: _tab, children: [_tabBeranda(), _tabPesanan(), _tabMenu(), _tabProfil()]),
        if (baru != null)
          KartuPesananBaru(
            pesanan: baru,
            jumlahBaru: _pesanan.where((p) => p.baru).length,
            proses: _prosesBaru,
            onTolak: () => _tolak(baru),
            onTerima: () => _terima(baru),
            onTutup: () => setState(() => _ditunda.add(baru.id)),
          ),
      ]),
      bottomNavigationBar: NavigationBar(
        height: 66,
        selectedIndex: _tab,
        onDestinationSelected: (i) {
          setState(() => _tab = i);
          if (i == 0) _muatPesanan();
          if (i == 1 && _filter != 0) _muatRiwayatPesanan();
        },
        destinations: [
          const NavigationDestination(
            icon: Icon(Symbols.home_rounded),
            selectedIcon: Icon(Symbols.home_rounded, fill: 1, weight: 600),
            label: 'Beranda',
          ),
          NavigationDestination(
            icon: Badge(isLabelVisible: aktif > 0, label: Text('$aktif'), child: const Icon(Symbols.receipt_long_rounded)),
            selectedIcon: Badge(
                isLabelVisible: aktif > 0,
                label: Text('$aktif'),
                child: const Icon(Symbols.receipt_long_rounded, fill: 1, weight: 600)),
            label: 'Pesanan',
          ),
          const NavigationDestination(
            icon: Icon(Symbols.menu_book_rounded),
            selectedIcon: Icon(Symbols.menu_book_rounded, fill: 1, weight: 600),
            label: 'Menu',
          ),
          const NavigationDestination(
            icon: Icon(Symbols.person_rounded),
            selectedIcon: Icon(Symbols.person_rounded, fill: 1, weight: 600),
            label: 'Profil',
          ),
        ],
      ),
    );
  }

  // ================= TAB BERANDA =================
  Widget _tabBeranda() {
    final atas = MediaQuery.paddingOf(context).top;
    final k = DateTime.now();
    bool hariIni(DateTime d) => d.year == k.year && d.month == k.month && d.day == k.day;
    final terjualHariIni = _pesanan.where((p) => p.diambil && hariIni(p.diambilAt ?? p.dibuat)).toList();
    final penjualan = terjualHariIni.fold<int>(0, (s, p) => s + p.totalMakanan - komisiAplikasi(p.totalMakanan));
    final aktif = _pesanan.where((p) => p.aktif && !p.diambil).toList();
    final selesai = _pesanan.where((p) => p.status == 'selesai' && hariIni(p.selesai ?? p.dibuat)).length;

    return RefreshIndicator(
      onRefresh: () async {
        await Future.wait([_muatPesanan(), _muatToko(), _muatMenu(), _muatRating()]);
      },
      child: ListView(padding: EdgeInsets.zero, children: [
        Container(
          padding: EdgeInsets.fromLTRB(18, atas + 12, 12, 64),
          decoration: const BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Warna.navy, Color(0xFF1A4F9C)]),
          ),
          child: Row(children: [
            const LogoResto(),
            const Spacer(),
            _saklarBuka(),
            IconButton(
              onPressed: () => _keTabPesanan(0),
              icon: Badge(
                isLabelVisible: aktif.isNotEmpty,
                label: Text('${aktif.length}'),
                child: const Icon(Symbols.notifications_rounded, color: Colors.white, fill: 1),
              ),
            ),
          ]),
        ),
        Transform.translate(
          offset: const Offset(0, -48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Kartu(
                onTap: () => setState(() => _tab = 3),
                child: Row(children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(
                      width: 56,
                      height: 56,
                      child: _toko.foto == null
                          ? Container(color: Warna.lautMuda, child: const Icon(Symbols.storefront_rounded, color: Warna.laut, fill: 1))
                          : Image.network(_toko.foto!, fit: BoxFit.cover),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(_toko.nama,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: Warna.teks)),
                      Text('${kategoriToko[_toko.kategori] ?? 'Toko'} · ${_toko.jamBuka ?? 'jam buka belum diisi'}',
                          style: const TextStyle(color: Warna.redup, fontSize: 12.5)),
                    ]),
                  ),
                ]),
              ),
              const SizedBox(height: 12),
              Kartu(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Penjualan Hari Ini:', style: TextStyle(color: Warna.redup, fontWeight: FontWeight.w600)),
                  Text(rupiah(penjualan), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, height: 1.15)),
                  const Divider(height: 18, color: Warna.garis),
                  IntrinsicHeight(
                    child: Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          const Text('Total Pesanan:', style: TextStyle(color: Warna.redup, fontSize: 12.5)),
                          Text('${terjualHariIni.length}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                        ]),
                      ),
                      const VerticalDivider(width: 20, color: Warna.garis),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          const Text('Rating Toko:', style: TextStyle(color: Warna.redup, fontSize: 12.5)),
                          InkWell(
                            onTap: _bukaUlasan,
                            child: Row(children: [
                              const Icon(Symbols.star_rounded, color: Warna.kuning, fill: 1, size: 22),
                              const SizedBox(width: 4),
                              Text(_rating?.rata?.toStringAsFixed(1) ?? '-',
                                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                              const SizedBox(width: 4),
                              Text('(${_rating?.jumlah ?? 0})', style: const TextStyle(color: Warna.redup, fontSize: 12.5)),
                            ]),
                          ),
                        ]),
                      ),
                    ]),
                  ),
                ]),
              ),
              const SizedBox(height: 12),
              GridView.count(
                crossAxisCount: 3,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.35,
                children: [
                  _ubin(Symbols.restaurant_rounded, 'Kelola Menu', () => setState(() => _tab = 2)),
                  _ubin(Symbols.history_rounded, 'Riwayat', () => _keTabPesanan(1)),
                  _ubin(Symbols.bar_chart_rounded, 'Laporan',
                      () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => LaporanPage(toko: _toko)))),
                  _ubin(Symbols.sell_rounded, 'Promo', _bukaPromo),
                  _ubin(Symbols.reviews_rounded, 'Ulasan', _bukaUlasan),
                  _ubin(Symbols.settings_rounded, 'Pengaturan', () => setState(() => _tab = 3)),
                ],
              ),
              if (_toko.diskonPersen > 0 || (_toko.promoTeks ?? '').isNotEmpty) ...[
                const SizedBox(height: 10),
                Kartu(
                  onTap: _bukaPromo,
                  warna: const Color(0xFFFFEFEF),
                  child: Row(children: [
                    const Icon(Symbols.sell_rounded, color: Warna.tenun, fill: 1),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        [
                          if (_toko.diskonPersen > 0) 'Diskon ${_toko.diskonPersen}% aktif',
                          if ((_toko.promoTeks ?? '').isNotEmpty) _toko.promoTeks!,
                        ].join(' · '),
                        style: const TextStyle(fontWeight: FontWeight.w700, color: Warna.tenun),
                      ),
                    ),
                    const Icon(Symbols.chevron_right_rounded, color: Warna.tenun),
                  ]),
                ),
              ],
              const SizedBox(height: 12),
              Kartu(
                padding: EdgeInsets.zero,
                child: Column(children: [
                  ListTile(
                    leading: const Icon(Symbols.assignment_rounded, color: Warna.laut, fill: 1),
                    title: const Text('Pesanan Aktif', style: TextStyle(fontWeight: FontWeight.w700)),
                    trailing: Text('${aktif.length}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    onTap: () => _keTabPesanan(0),
                  ),
                  const Divider(height: 1, indent: 16, endIndent: 16, color: Warna.garis),
                  ListTile(
                    leading: const Icon(Symbols.check_circle_rounded, color: hijau, fill: 1),
                    title: const Text('Selesai hari ini', style: TextStyle(fontWeight: FontWeight.w700)),
                    trailing: Text('$selesai', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    onTap: () => _keTabPesanan(2),
                  ),
                ]),
              ),
              if (!_buka) ...[
                const SizedBox(height: 12),
                Kartu(
                  warna: Warna.kuningMuda,
                  child: const Row(children: [
                    Icon(Symbols.door_front_rounded, color: Color(0xFF8A6200), fill: 1),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text('Toko sedang tutup. Nyalakan "TOKO BUKA" di atas agar pelanggan bisa memesan.',
                          style: TextStyle(color: Color(0xFF8A6200), fontWeight: FontWeight.w600)),
                    ),
                  ]),
                ),
              ],
              if (aktif.isNotEmpty) ...[
                const SizedBox(height: 16),
                const Text('Pesanan berjalan', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                for (final p in aktif) _kartuRingkas(p),
              ],
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _saklarBuka() => GestureDetector(
        onTap: _ubahBuka ? null : () => _gantiBuka(!_buka),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          padding: const EdgeInsets.fromLTRB(10, 4, 4, 4),
          decoration: BoxDecoration(
            color: _buka ? hijau : Colors.white24,
            borderRadius: BorderRadius.circular(99),
            border: Border.all(color: Colors.white54),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(_buka ? 'TOKO BUKA' : 'TOKO TUTUP',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 11.5)),
            const SizedBox(width: 6),
            Container(
              width: 22,
              height: 22,
              decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
              child: _ubahBuka ? const Padding(padding: EdgeInsets.all(5), child: CircularProgressIndicator(strokeWidth: 2)) : null,
            ),
          ]),
        ),
      );

  Widget _ubin(IconData ikon, String label, VoidCallback onTap) => Kartu(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(ikon, color: Warna.navy, size: 24),
          const SizedBox(height: 4),
          Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w700, color: Warna.teks, fontSize: 13)),
        ]),
      );

  Widget _kartuRingkas(Pesanan p) {
    final (teks, warna) = statusPesanan(p.status, p.statusMerchant);
    return Kartu(
      margin: const EdgeInsets.only(bottom: 10),
      onTap: () => _bukaDetail(p),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('#${p.kode} • ${singkatNama(p.pelangganNama)}', style: const TextStyle(fontWeight: FontWeight.w800)),
            Text(ringkasItem(p.items), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Warna.redup)),
          ]),
        ),
        const SizedBox(width: 8),
        Lencana(teks, warna),
        const Icon(Symbols.chevron_right_rounded, color: Warna.redup),
      ]),
    );
  }

  // ================= TAB PESANAN (riwayat) =================
  Widget _tabPesanan() {
    final aktif = _pesanan.where((p) => p.aktif).toList();
    final semua = {for (final p in [..._pesanan, ..._riwayat]) p.id: p}.values.toList()
      ..sort((a, b) => b.dibuat.compareTo(a.dibuat));
    final daftar = switch (_filter) {
      0 => aktif,
      2 => semua.where((p) => p.diambil).toList(),
      3 => semua.where((p) => p.status == 'batal').toList(),
      _ => semua,
    };
    const label = ['Aktif', 'Semua', 'Selesai', 'Dibatalkan'];
    final atas = MediaQuery.paddingOf(context).top;
    return Column(children: [
      Container(
        color: Colors.white,
        padding: EdgeInsets.fromLTRB(16, atas + 12, 16, 12),
        child: Column(children: [
          const Text('Riwayat Pesanan', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(color: Warna.pasir, borderRadius: BorderRadius.circular(99), border: Border.all(color: Warna.garis)),
            child: Row(children: [
              for (var i = 0; i < 4; i++)
                Expanded(
                  child: GestureDetector(
                    onTap: () {
                      setState(() => _filter = i);
                      if (i != 0 && _riwayat.isEmpty) _muatRiwayatPesanan();
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: _filter == i ? Warna.laut : Colors.transparent,
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        i == 0 && aktif.isNotEmpty ? '${label[i]} (${aktif.length})' : label[i],
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 12.5, color: _filter == i ? Colors.white : Warna.teks),
                      ),
                    ),
                  ),
                ),
            ]),
          ),
        ]),
      ),
      Expanded(
        child: RefreshIndicator(
          onRefresh: () => Future.wait([_muatPesanan(), if (_filter != 0) _muatRiwayatPesanan()]),
          child: _muatRiwayat && _filter != 0 && _riwayat.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : daftar.isEmpty
                  ? ListView(children: [
                      const SizedBox(height: 90),
                      const Icon(Symbols.receipt_long_rounded, size: 52, color: Warna.laut, fill: 1),
                      const SizedBox(height: 8),
                      Text(
                        _filter == 0 ? 'Tidak ada pesanan aktif.' : 'Belum ada pesanan 30 hari terakhir.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Warna.redup),
                      ),
                    ])
                  : ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
                      for (final p in daftar) _kartuRiwayat(p),
                      if (_filter != 0)
                        const Padding(
                          padding: EdgeInsets.only(top: 6),
                          child: Text('Menampilkan 30 hari terakhir. Lihat Laporan untuk bulan lain.',
                              textAlign: TextAlign.center, style: TextStyle(color: Warna.redup, fontSize: 12)),
                        ),
                    ]),
        ),
      ),
    ]);
  }

  Widget _kartuRiwayat(Pesanan p) {
    final (teks, warna) = statusPesanan(p.status, p.statusMerchant);
    return Kartu(
      margin: const EdgeInsets.only(bottom: 10),
      onTap: () => _bukaDetail(p),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text.rich(TextSpan(children: [
          TextSpan(text: '#${p.kode}', style: const TextStyle(fontWeight: FontWeight.w800)),
          TextSpan(
              text: ' • ${waktuSingkat(p.dibuat)} • ${singkatNama(p.pelangganNama)}',
              style: const TextStyle(color: Warna.redup, fontSize: 12.5)),
        ])),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: Text(ringkasItem(p.items), maxLines: 1, overflow: TextOverflow.ellipsis)),
          const SizedBox(width: 8),
          Text(rupiah(p.totalMakanan), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          Lencana(teks, warna),
          const Spacer(),
          const Text('Lihat Detail', style: TextStyle(color: Warna.laut, fontWeight: FontWeight.w700)),
        ]),
      ]),
    );
  }

  // ================= TAB MENU =================
  Future<void> _bukaFormMenu([Menu? m]) async {
    final kategori = _menu.map((e) => e.kategori).whereType<String>().toSet().toList();
    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => MenuFormPage(tokoId: _toko.id, awal: m, kategoriAda: kategori)),
    );
    if (ok == true) _muatMenu();
  }

  Widget _tabMenu() {
    final atas = MediaQuery.paddingOf(context).top;
    final kategori = _menu.map((e) => e.kategori).whereType<String>().toSet().toList()..sort();
    final cari = _cariMenu.text.trim().toLowerCase();
    final daftar = _menu
        .where((m) => _kategoriMenu == null || m.kategori == _kategoriMenu)
        .where((m) => cari.isEmpty || m.nama.toLowerCase().contains(cari))
        .toList();
    return Column(children: [
      Container(
        color: Colors.white,
        padding: EdgeInsets.fromLTRB(16, atas + 12, 16, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('Kelola Menu', textAlign: TextAlign.center, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          TextField(
            controller: _cariMenu,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              isDense: true,
              hintText: 'Cari menu...',
              prefixIcon: const Icon(Symbols.search_rounded),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Warna.garis)),
              enabledBorder:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Warna.garis)),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 34,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              _chipKategori(null, 'Semua'),
              for (final k in kategori) _chipKategori(k, k),
            ]),
          ),
        ]),
      ),
      Expanded(
        child: RefreshIndicator(
          onRefresh: _muatMenu,
          child: _memuatMenu
              ? const Center(child: CircularProgressIndicator())
              : daftar.isEmpty
                  ? ListView(children: [
                      const SizedBox(height: 80),
                      const Icon(Symbols.restaurant_menu_rounded, size: 52, color: Warna.laut, fill: 1),
                      const SizedBox(height: 8),
                      Text(_menu.isEmpty ? 'Belum ada menu. Tambahkan menu pertama Anda.' : 'Menu tidak ditemukan.',
                          textAlign: TextAlign.center, style: const TextStyle(color: Warna.redup)),
                    ])
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      children: [for (final m in daftar) _kartuMenu(m)],
                    ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
        child: TombolBiru(label: 'Tambah Menu Baru', ikon: Symbols.add_rounded, onPressed: () => _bukaFormMenu()),
      ),
    ]);
  }

  Widget _chipKategori(String? nilai, String label) {
    final pilih = _kategoriMenu == nilai;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: pilih,
        showCheckmark: false,
        visualDensity: VisualDensity.compact,
        selectedColor: Warna.laut,
        labelStyle: TextStyle(fontWeight: FontWeight.w700, color: pilih ? Colors.white : Warna.teks),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(99)),
        onSelected: (_) => setState(() => _kategoriMenu = nilai),
      ),
    );
  }

  Widget _kartuMenu(Menu m) {
    final status = !m.tersedia
        ? 'Habis'
        : m.stok == null
            ? 'Tersedia'
            : 'Tersedia · stok ${m.stok}';
    return Kartu(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      onTap: () => _bukaFormMenu(m),
      child: GestureDetector(
        onLongPress: () => _hapusMenu(m),
        child: Row(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: 68,
              height: 68,
              child: m.foto == null
                  ? Container(color: Warna.lautMuda, child: const Icon(Symbols.restaurant_rounded, color: Warna.laut))
                  : ColorFiltered(
                      colorFilter: m.tersedia
                          ? const ColorFilter.mode(Colors.transparent, BlendMode.dst)
                          : const ColorFilter.mode(Colors.grey, BlendMode.saturation),
                      child: Image.network(m.foto!, fit: BoxFit.cover),
                    ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                  child: Text(m.nama, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                ),
                const Icon(Symbols.edit_rounded, size: 18, color: Warna.redup),
              ]),
              Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Text(rupiah(m.harga), style: const TextStyle(fontWeight: FontWeight.w700)),
                if (m.hargaCoret != null && m.hargaCoret! > m.harga)
                  Text(rupiah(m.hargaCoret),
                      style: const TextStyle(fontSize: 12, color: Warna.redup, decoration: TextDecoration.lineThrough)),
                if (m.rekomendasi) const Icon(Symbols.thumb_up_rounded, size: 15, color: Warna.tenun, fill: 1),
                if (m.opsi.isNotEmpty)
                  Text('${m.opsi.length} varian', style: const TextStyle(fontSize: 11.5, color: Warna.laut, fontWeight: FontWeight.w700)),
              ]),
              const SizedBox(height: 4),
              Row(children: [
                Expanded(
                  child: Text(status,
                      style: TextStyle(
                          fontSize: 12.5, fontWeight: FontWeight.w700, color: m.tersedia ? hijauTua : Warna.tenun)),
                ),
                SizedBox(
                  height: 28,
                  child: FittedBox(
                    child: Switch(
                      value: m.tersedia,
                      activeThumbColor: Colors.white,
                      activeTrackColor: hijau,
                      onChanged: (v) async {
                        if (v && m.stok == 0) {
                          _pesan('Stok 0. Ubah stok menu dulu.');
                          _bukaFormMenu(m);
                          return;
                        }
                        try {
                          await Api.setTersedia(m.id, v);
                          _muatMenu();
                        } catch (e) {
                          _pesan('Gagal: $e');
                        }
                      },
                    ),
                  ),
                ),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }

  Future<void> _hapusMenu(Menu m) async {
    final ya = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Hapus "${m.nama}"?'),
        content: const Text('Menu dihapus dari toko. Riwayat pesanan lama tetap tersimpan.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Warna.tenun),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (ya != true) return;
    try {
      await Api.hapusMenu(m.id);
      _muatMenu();
    } catch (e) {
      _pesan('Gagal menghapus: $e');
    }
  }

  // ================= TAB PROFIL (pengaturan toko) =================
  Future<void> _ubahFotoPemilik() async {
    final bytes = await pilihFotoProfil(context);
    if (bytes == null) return;
    setState(() => _gantiFoto = true);
    try {
      final url = await Api.unggahFotoProfil(bytes);
      if (mounted) setState(() => _fotoPemilik = url);
    } catch (e) {
      _pesan('Gagal mengganti foto: $e');
    } finally {
      if (mounted) setState(() => _gantiFoto = false);
    }
  }

  void _ubahDataToko() => Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => DaftarTokoPage(
          awal: _toko,
          onSelesai: () {
            Navigator.of(context).pop();
            _muatToko();
          },
        ),
      ));

  Future<void> _ubahJam() async {
    final c = TextEditingController(text: _toko.jamBuka ?? '');
    final jam = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Jam operasional'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: c, maxLength: 40, decoration: const InputDecoration(hintText: 'mis. 08.00 – 22.00')),
          Wrap(spacing: 6, children: [
            for (final s in const ['08.00 – 22.00', '10.00 – 21.00', '06.00 – 18.00', '24 jam'])
              ActionChip(label: Text(s), onPressed: () => c.text = s),
          ]),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(d, c.text), child: const Text('Simpan')),
        ],
      ),
    );
    if (jam == null) return;
    try {
      await Api.ubahJamBuka(_toko.id, jam);
      await _muatToko();
      _pesan('Jam operasional disimpan.');
    } catch (e) {
      _pesan('Gagal: $e');
    }
  }

  Widget _tabProfil() {
    final atas = MediaQuery.paddingOf(context).top;
    return ListView(padding: EdgeInsets.fromLTRB(16, atas + 12, 16, 24), children: [
      const Text('Pengaturan Toko', textAlign: TextAlign.center, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
      const SizedBox(height: 14),
      Kartu(
        child: Row(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: 64,
              height: 64,
              child: _toko.foto == null
                  ? Container(color: Warna.lautMuda, child: const Icon(Symbols.storefront_rounded, color: Warna.laut, fill: 1))
                  : Image.network(_toko.foto!, fit: BoxFit.cover),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_toko.nama, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              Text((_toko.alamat ?? '').isEmpty ? 'Flores Timur, NTT' : _toko.alamat!,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Warna.redup, fontSize: 12.5)),
              const SizedBox(height: 6),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 32),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  visualDensity: VisualDensity.compact,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                onPressed: _ubahDataToko,
                icon: const Icon(Symbols.edit_rounded, size: 16),
                label: const Text('Edit Profil', style: TextStyle(fontSize: 12.5)),
              ),
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 12),
      Kartu(
        padding: EdgeInsets.zero,
        child: Column(children: [
          _menuSetel(Symbols.schedule_rounded, 'Jam Operasional', sub: _toko.jamBuka ?? 'Belum diisi', onTap: _ubahJam),
          _garis(),
          _menuSetel(Symbols.sell_rounded, 'Promo, Jenis Masakan & Ambil Sendiri',
              sub: [
                _toko.diskonPersen > 0 ? 'Diskon ${_toko.diskonPersen}%' : 'Tanpa diskon',
                _toko.bisaAmbil ? 'ambil sendiri aktif' : 'hanya diantar',
              ].join(' · '),
              onTap: _bukaPromo),
          _garis(),
          _menuSetel(Symbols.reviews_rounded, 'Ulasan Pelanggan',
              sub: _rating == null || _rating!.jumlah == 0
                  ? 'Belum ada ulasan'
                  : '★ ${_rating!.rata?.toStringAsFixed(1)} dari ${_rating!.jumlah} ulasan',
              onTap: _bukaUlasan),
          _garis(),
          _menuSetel(Symbols.location_on_rounded, 'Alamat & Pin Lokasi Peta', sub: _toko.alamat, onTap: _ubahDataToko),
          _garis(),
          _menuSetel(Symbols.account_balance_rounded, 'Rekening Bank / Pencairan Saldo',
              sub: 'Segera hadir — saat ini dibayar tunai oleh kurir',
              onTap: () => _pesan('Pencairan saldo segera hadir. Saat ini pembayaran tunai dari kurir.')),
          _garis(),
          ListTile(
            leading: const Icon(Symbols.notifications_rounded, color: Warna.laut, fill: 1),
            title: const Text('Notifikasi & Suara Pesanan', style: TextStyle(fontWeight: FontWeight.w600)),
            trailing: Switch(
              value: _suara,
              activeThumbColor: Colors.white,
              activeTrackColor: hijau,
              onChanged: (v) async {
                setState(() => _suara = v);
                _aturBunyi();
                try {
                  (await SharedPreferences.getInstance()).setBool('suara_pesanan', v);
                } catch (_) {}
              },
            ),
          ),
          _garis(),
          _menuSetel(Symbols.help_rounded, 'Bantuan & Pusat Mitra',
              onTap: AppConfig.waAdmin.isEmpty
                  ? () => _pesan('Kontak admin belum diatur.')
                  : () => _bukaUrl('https://wa.me/${AppConfig.waAdmin}?text='
                      '${Uri.encodeComponent('Halo admin JSN, saya pemilik toko ${_toko.nama}.')}')),
        ]),
      ),
      const SizedBox(height: 12),
      Kartu(
        child: Row(children: [
          AvatarUbah(foto: _fotoPemilik, nama: _namaPemilik, ukuran: 52, memuat: _gantiFoto, onTap: _ubahFotoPemilik),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Pemilik toko', style: TextStyle(fontSize: 12, color: Warna.redup)),
              Text(_namaPemilik.isEmpty ? '-' : _namaPemilik, style: const TextStyle(fontWeight: FontWeight.w800)),
              Text(Api.caraMasuk, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: Warna.redup)),
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 16),
      OutlinedButton(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          foregroundColor: Warna.tenun,
          side: const BorderSide(color: Warna.tenun),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        onPressed: () async {
          if (_buka) await Api.setBuka(_toko.id, false).catchError((_) {});
          await Api.keluar();
        },
        child: const Text('Keluar Akun', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      const SizedBox(height: 6),
      TextButton.icon(
        style: TextButton.styleFrom(foregroundColor: Warna.redup),
        onPressed: () => konfirmasiHapusAkun(context, sebelum: () => Api.setBuka(_toko.id, false)),
        icon: const Icon(Symbols.person_remove_rounded, size: 18),
        label: const Text('Hapus akun'),
      ),
    ]);
  }

  Widget _garis() => const Divider(height: 1, indent: 16, endIndent: 16, color: Warna.garis);

  Widget _menuSetel(IconData ikon, String judul, {String? sub, VoidCallback? onTap}) => ListTile(
        leading: Icon(ikon, color: Warna.laut, fill: 1),
        title: Text(judul, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: (sub ?? '').isEmpty
            ? null
            : Text(sub!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5)),
        trailing: const Icon(Symbols.chevron_right_rounded, color: Warna.redup),
        onTap: onTap,
      );
}
