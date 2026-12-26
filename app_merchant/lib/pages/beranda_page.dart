import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../services/api.dart';
import '../services/notif.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/foto_profil.dart';
import '../widgets/hapus_akun.dart';
import '../widgets/ui.dart';
import 'daftar_toko_page.dart';
import 'menu_form_page.dart';

/// Beranda toko: tab Pesanan · Menu · Toko.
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
  int _tab = 0;
  int _filter = 0; // 0 baru, 1 diproses, 2 siap/diantar, 3 selesai
  List<Pesanan> _pesanan = [];
  List<Menu> _menu = [];
  bool _memuatMenu = true;
  final Set<String> _proses = {};

  RealtimeChannel? _channel;
  StreamSubscription<dynamic>? _subNotif;
  Timer? _poll;
  final _bunyi = AudioPlayer();
  bool _berbunyi = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _bunyi.setReleaseMode(ReleaseMode.loop);
    _channel = Api.dengarkan(_toko.id, _muatPesanan);
    _poll = Timer.periodic(const Duration(seconds: 15), (_) => _muatPesanan());
    Notif.mulai();
    _subNotif = Notif.pesanMasuk.listen((_) => _muatPesanan());
    Notif.saatDiketuk((_) {
      setState(() => _tab = 0);
      _muatPesanan();
    });
    _muatPesanan();
    _muatMenu();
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
    _bunyi.dispose();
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
      setState(() => _pesanan = p);
      _aturBunyi();
    } catch (_) {}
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

  Future<void> _muatToko() async {
    final t = await Api.tokoSaya();
    if (t != null && mounted) {
      setState(() {
        _toko = t;
        _buka = t.buka;
      });
    }
  }

  void _aturBunyi() {
    final adaBaru = _pesanan.any((p) => p.statusMerchant == 'baru' && p.aktif);
    if (adaBaru && !_berbunyi) {
      _berbunyi = true;
      _bunyi.play(AssetSource('tawaran.wav'));
      HapticFeedback.heavyImpact();
    } else if (!adaBaru && _berbunyi) {
      _berbunyi = false;
      _bunyi.stop();
    }
  }

  void _pesan(String s) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));

  Future<void> _gantiBuka(bool v) async {
    if (v && _menu.where((m) => m.tersedia).isEmpty) {
      _pesan('Tambahkan minimal satu menu yang tersedia dulu.');
      setState(() => _tab = 1);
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

  Future<void> _aksi(String id, Future<void> Function() f, {String? berhasil}) async {
    setState(() => _proses.add(id));
    try {
      await f();
      if (berhasil != null) _pesan(berhasil);
    } on PostgrestException catch (e) {
      _pesan(e.message);
    } catch (e) {
      _pesan('Gagal: $e');
    } finally {
      if (mounted) setState(() => _proses.remove(id));
      _muatPesanan();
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
    if (ok == true) await _aksi(p.id, () => Api.tolak(p.id, alasan.text), berhasil: 'Pesanan ditolak.');
  }

  Future<void> _bukaUrl(String url) => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

  // ---------------- Tampilan ----------------
  @override
  Widget build(BuildContext context) {
    final baru = _pesanan.where((p) => p.statusMerchant == 'baru' && p.aktif).length;
    return Scaffold(
      backgroundColor: Warna.pasir,
      body: IndexedStack(index: _tab, children: [_tabPesanan(), _tabMenu(), _tabToko()]),
      floatingActionButton: _tab == 1
          ? FloatingActionButton.extended(
              onPressed: () => _bukaFormMenu(),
              backgroundColor: Warna.laut,
              foregroundColor: Colors.white,
              icon: const Icon(Symbols.add_rounded),
              label: const Text('Tambah menu'),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) {
          setState(() => _tab = i);
          if (i == 0) _muatPesanan();
        },
        destinations: [
          NavigationDestination(
            icon: Badge(isLabelVisible: baru > 0, label: Text('$baru'), child: const Icon(Symbols.receipt_long_rounded)),
            selectedIcon: Badge(
                isLabelVisible: baru > 0,
                label: Text('$baru'),
                child: const Icon(Symbols.receipt_long_rounded, fill: 1, weight: 600)),
            label: 'Pesanan',
          ),
          const NavigationDestination(
            icon: Icon(Symbols.restaurant_menu_rounded),
            selectedIcon: Icon(Symbols.restaurant_menu_rounded, fill: 1, weight: 600),
            label: 'Menu',
          ),
          const NavigationDestination(
            icon: Icon(Symbols.storefront_rounded),
            selectedIcon: Icon(Symbols.storefront_rounded, fill: 1, weight: 600),
            label: 'Toko',
          ),
        ],
      ),
    );
  }

  // ================= TAB PESANAN =================
  Widget _tabPesanan() {
    final hariIni = DateTime.now();
    final selesaiHariIni = _pesanan.where((p) =>
        p.status == 'selesai' &&
        p.dibuat.year == hariIni.year &&
        p.dibuat.month == hariIni.month &&
        p.dibuat.day == hariIni.day);
    final omzet = selesaiHariIni.fold<int>(0, (s, p) => s + p.totalMakanan);

    bool cocokF(Pesanan p, int f) => switch (f) {
          0 => p.aktif && p.statusMerchant == 'baru',
          1 => p.aktif && p.statusMerchant == 'diproses',
          2 => p.aktif && p.statusMerchant == 'siap',
          _ => !p.aktif,
        };
    final daftar = _pesanan.where((p) => cocokF(p, _filter)).toList();
    int hitung(int f) => _pesanan.where((p) => cocokF(p, f)).length;

    final label = ['Baru', 'Diproses', 'Siap', 'Riwayat'];

    return RefreshIndicator(
      onRefresh: _muatPesanan,
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          _header(),
          Transform.translate(
            offset: const Offset(0, -34),
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: _kartuBuka()),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Transform.translate(
                offset: const Offset(0, -20),
                child: Row(children: [
                  Expanded(child: _angka(Symbols.payments_rounded, const Color(0xFF0F9A5E), 'Omzet hari ini', rupiah(omzet))),
                  const SizedBox(width: 10),
                  Expanded(
                      child: _angka(Symbols.task_alt_rounded, Warna.laut, 'Pesanan selesai', '${selesaiHariIni.length}')),
                ]),
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  for (var i = 0; i < 4; i++)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        selected: _filter == i,
                        onSelected: (_) => setState(() => _filter = i),
                        label: Text(i < 3 ? '${label[i]} (${hitung(i)})' : label[i]),
                        selectedColor: Warna.laut,
                        labelStyle: TextStyle(
                            fontWeight: FontWeight.w700, color: _filter == i ? Colors.white : Warna.teks),
                        showCheckmark: false,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(99)),
                      ),
                    ),
                ]),
              ),
              const SizedBox(height: 12),
              if (daftar.isEmpty) _kosong() else for (final p in daftar) _kartuPesanan(p),
            ]),
          ),
        ],
      ),
    );
  }

  Widget _header() {
    final atas = MediaQuery.paddingOf(context).top;
    return Container(
      padding: EdgeInsets.fromLTRB(20, atas + 16, 20, 56),
      decoration: const BoxDecoration(
        gradient: Warna.gradasi,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
      ),
      child: Row(children: [
        Container(
          width: 60,
          height: 60,
          padding: const EdgeInsets.all(3),
          decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
          child: CircleAvatar(
            backgroundColor: Warna.lautMuda,
            backgroundImage: _toko.foto == null ? null : NetworkImage(_toko.foto!),
            child: _toko.foto == null ? const Icon(Symbols.storefront_rounded, color: Warna.laut, fill: 1) : null,
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_toko.nama,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Row(children: [
              const Icon(Symbols.verified_rounded, size: 15, color: Colors.white, fill: 1),
              const SizedBox(width: 4),
              Text('${kategoriToko[_toko.kategori] ?? 'Toko'} · ${_toko.jamBuka ?? 'jam buka -'}',
                  style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w600, fontSize: 12.5)),
            ]),
          ]),
        ),
        const MerekJsn(ukuran: 22),
      ]),
    );
  }

  Widget _kartuBuka() => AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
        decoration: BoxDecoration(
          color: _buka ? null : Colors.white,
          gradient: _buka ? const LinearGradient(colors: [Color(0xFF12A16B), Color(0xFF0B6B47)]) : null,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: (_buka ? const Color(0xFF12A16B) : Warna.navy).withValues(alpha: .22),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Row(children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: _buka ? Colors.white.withValues(alpha: .18) : Warna.lautMuda,
              shape: BoxShape.circle,
            ),
            child: Icon(_buka ? Symbols.storefront_rounded : Symbols.door_front_rounded,
                color: _buka ? Colors.white : Warna.laut, fill: 1),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_buka ? 'TOKO BUKA' : 'Toko tutup',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: _buka ? Colors.white : Warna.teks)),
              Text(_buka ? 'Pelanggan bisa memesan sekarang' : 'Buka toko untuk mulai menerima pesanan',
                  style: TextStyle(fontSize: 12.5, color: _buka ? Colors.white70 : Warna.redup)),
            ]),
          ),
          Transform.scale(
            scale: 1.1,
            child: Switch(
              value: _buka,
              activeThumbColor: Colors.white,
              activeTrackColor: Colors.white.withValues(alpha: .35),
              onChanged: _ubahBuka ? null : _gantiBuka,
            ),
          ),
        ]),
      );

  Widget _angka(IconData ikon, Color warna, String label, String nilai) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
        child: Row(children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: warna.withValues(alpha: .12), borderRadius: BorderRadius.circular(12)),
            child: Icon(ikon, size: 20, color: warna, fill: 1),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(nilai, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Warna.teks)),
              ),
              Text(label, style: const TextStyle(color: Warna.redup, fontSize: 11.5)),
            ]),
          ),
        ]),
      );

  Widget _kosong() {
    final teks = switch (_filter) {
      0 => _buka ? 'Belum ada pesanan baru. Bunyi akan berdering saat pesanan masuk.' : 'Toko sedang tutup.',
      1 => 'Tidak ada pesanan yang sedang disiapkan.',
      2 => 'Tidak ada pesanan yang menunggu diambil.',
      _ => 'Belum ada riwayat 2 hari terakhir.',
    };
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 20),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22)),
      child: Column(children: [
        const Icon(Symbols.room_service_rounded, size: 46, color: Warna.laut, fill: 1),
        const SizedBox(height: 8),
        Text(teks, textAlign: TextAlign.center, style: const TextStyle(color: Warna.redup)),
      ]),
    );
  }

  Widget _kartuPesanan(Pesanan p) {
    final sibuk = _proses.contains(p.id);
    final jam = '${p.dibuat.hour.toString().padLeft(2, '0')}.${p.dibuat.minute.toString().padLeft(2, '0')}';
    final (statusTeks, statusWarna) = switch ((p.status, p.statusMerchant)) {
      ('batal', 'ditolak') => ('Ditolak', Warna.tenun),
      ('batal', _) => ('Dibatalkan', Warna.tenun),
      ('selesai', _) => ('Selesai', const Color(0xFF0F9A5E)),
      (_, 'baru') => ('Pesanan baru', const Color(0xFFE07A00)),
      (_, 'diproses') => ('Sedang disiapkan', Warna.laut),
      (_, 'siap') => (p.status == 'dijemput' || p.status == 'dalam_perjalanan' ? 'Diantar' : 'Siap diambil',
          const Color(0xFF6A3BD9)),
      _ => (p.status, Warna.redup),
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: p.statusMerchant == 'baru' && p.aktif ? Border.all(color: const Color(0xFFF08C00), width: 2) : null,
        boxShadow: [BoxShadow(color: Warna.navy.withValues(alpha: .06), blurRadius: 14, offset: const Offset(0, 6))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: statusWarna.withValues(alpha: .12), borderRadius: BorderRadius.circular(99)),
            child: Text(statusTeks, style: TextStyle(color: statusWarna, fontWeight: FontWeight.w800, fontSize: 12)),
          ),
          const Spacer(),
          Text('#${p.id.substring(0, 6).toUpperCase()} · $jam',
              style: const TextStyle(color: Warna.redup, fontSize: 12, fontWeight: FontWeight.w600)),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          const Icon(Symbols.person_rounded, size: 18, color: Warna.redup, fill: 1),
          const SizedBox(width: 6),
          Expanded(child: Text(p.pelangganNama, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
          Text('${p.jumlahItem} item', style: const TextStyle(color: Warna.redup)),
        ]),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: Warna.pasir, borderRadius: BorderRadius.circular(14)),
          child: Column(children: [
            for (final i in p.items)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(
                    width: 28,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    decoration: BoxDecoration(color: Warna.lautMuda, borderRadius: BorderRadius.circular(8)),
                    child: Text('${i.jumlah}x',
                        style: const TextStyle(fontWeight: FontWeight.w800, color: Warna.laut, fontSize: 12)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(i.nama, style: const TextStyle(fontWeight: FontWeight.w700)),
                      if ((i.catatan ?? '').isNotEmpty)
                        Text('Catatan: ${i.catatan}', style: const TextStyle(fontSize: 12, color: Color(0xFFB98500))),
                    ]),
                  ),
                  Text(rupiah(i.harga * i.jumlah), style: const TextStyle(fontWeight: FontWeight.w600)),
                ]),
              ),
            const Divider(height: 16),
            Row(children: [
              const Text('Total makanan', style: TextStyle(fontWeight: FontWeight.w700)),
              const Spacer(),
              Text(rupiah(p.totalMakanan),
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Warna.navy)),
            ]),
          ]),
        ),
        if ((p.catatan ?? '').isNotEmpty) ...[
          const SizedBox(height: 8),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(Symbols.sticky_note_2_rounded, size: 18, color: Warna.redup),
            const SizedBox(width: 6),
            Expanded(child: Text(p.catatan!)),
          ]),
        ],
        if (p.mitraNama != null && p.aktif) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: Warna.lautMuda, borderRadius: BorderRadius.circular(14)),
            child: Row(children: [
              const Icon(Symbols.two_wheeler_rounded, color: Warna.laut, fill: 1),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${p.mitraNama} · ${p.mitraPlat ?? '-'}\n'
                  '${p.status == 'diterima' ? 'Menuju toko' : 'Sudah mengambil pesanan'} · bayar ${rupiah(p.totalMakanan)} tunai',
                  style: const TextStyle(fontWeight: FontWeight.w600, color: Warna.navy, fontSize: 13),
                ),
              ),
              if (p.mitraHp != null)
                IconButton(
                  onPressed: () => _bukaUrl('https://wa.me/${p.mitraHp}'),
                  icon: const Icon(Symbols.chat_rounded, color: Warna.laut, fill: 1),
                ),
            ]),
          ),
        ] else if (p.aktif && p.statusMerchant != 'baru') ...[
          const SizedBox(height: 10),
          const Row(children: [
            SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
            SizedBox(width: 8),
            Text('Mencari mitra pengantar…', style: TextStyle(color: Warna.redup)),
          ]),
        ],
        if (p.aktif) ...[
          const SizedBox(height: 12),
          if (p.statusMerchant == 'baru')
            Row(children: [
              SizedBox(
                height: 54,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Warna.tenun,
                    side: const BorderSide(color: Warna.tenun),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
                  ),
                  onPressed: sibuk ? null : () => _tolak(p),
                  child: const Text('Tolak'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TombolGradasi(
                  label: 'Terima & siapkan',
                  ikon: Symbols.skillet_rounded,
                  memuat: sibuk,
                  onPressed: sibuk
                      ? null
                      : () => _aksi(p.id, () => Api.proses(p.id), berhasil: 'Pesanan diterima. Mencari mitra pengantar.'),
                ),
              ),
            ])
          else if (p.statusMerchant == 'diproses')
            TombolGradasi(
              label: 'Makanan siap diambil',
              ikon: Symbols.takeout_dining_rounded,
              memuat: sibuk,
              onPressed: sibuk ? null : () => _aksi(p.id, () => Api.siap(p.id), berhasil: 'Ditandai siap diambil.'),
            ),
        ],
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
    final kelompok = <String, List<Menu>>{};
    for (final m in _menu) {
      (kelompok[m.kategori ?? 'Lainnya'] ??= []).add(m);
    }
    return Scaffold(
      backgroundColor: Warna.pasir,
      appBar: AppBar(title: Text('Menu (${_menu.length})'), automaticallyImplyLeading: false),
      body: RefreshIndicator(
        onRefresh: _muatMenu,
        child: _memuatMenu
            ? const Center(child: CircularProgressIndicator())
            : _menu.isEmpty
                ? ListView(children: const [
                    SizedBox(height: 100),
                    Icon(Symbols.restaurant_menu_rounded, size: 56, color: Warna.laut, fill: 1),
                    SizedBox(height: 8),
                    Center(child: Text('Belum ada menu', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
                    Center(child: Text('Tekan "Tambah menu" untuk mulai berjualan.', style: TextStyle(color: Warna.redup))),
                  ])
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                    children: [
                      for (final e in kelompok.entries) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(4, 10, 4, 8),
                          child: Text(e.key, style: const TextStyle(fontWeight: FontWeight.w800, color: Warna.redup)),
                        ),
                        for (final m in e.value) _kartuMenu(m),
                      ],
                    ],
                  ),
      ),
    );
  }

  Widget _kartuMenu(Menu m) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => _bukaFormMenu(m),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                width: 72,
                height: 72,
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
                Text(m.nama, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                if ((m.deskripsi ?? '').isNotEmpty)
                  Text(m.deskripsi!, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: Warna.redup)),
                const SizedBox(height: 4),
                Text(rupiah(m.harga), style: const TextStyle(fontWeight: FontWeight.w800, color: Warna.navy)),
              ]),
            ),
            Column(children: [
              Switch(
                value: m.tersedia,
                onChanged: (v) async {
                  try {
                    await Api.setTersedia(m.id, v);
                    _muatMenu();
                  } catch (e) {
                    _pesan('Gagal: $e');
                  }
                },
              ),
              Text(m.tersedia ? 'Tersedia' : 'Habis',
                  style: TextStyle(fontSize: 11, color: m.tersedia ? const Color(0xFF0F9A5E) : Warna.tenun)),
            ]),
          ]),
        ),
      ),
    );
  }

  // ================= TAB TOKO =================
  Future<void> _ubahFotoPemilik() async {
    final bytes = await pilihFotoProfil(context);
    if (bytes == null) return;
    setState(() => _gantiFoto = true);
    try {
      final url = await Api.unggahFotoProfil(bytes);
      if (mounted) setState(() => _fotoPemilik = url);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal mengganti foto: $e')));
    } finally {
      if (mounted) setState(() => _gantiFoto = false);
    }
  }

  Widget _tabToko() {
    final atas = MediaQuery.paddingOf(context).top;
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        Stack(children: [
          SizedBox(
            height: 200 + atas,
            width: double.infinity,
            child: _toko.foto == null
                ? const DecoratedBox(decoration: BoxDecoration(gradient: Warna.gradasi))
                : Image.network(_toko.foto!, fit: BoxFit.cover),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Warna.navy.withValues(alpha: .85)],
                ),
              ),
            ),
          ),
          Positioned(
            left: 20,
            right: 20,
            bottom: 16,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_toko.nama, style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
              Text(kategoriToko[_toko.kategori] ?? '', style: const TextStyle(color: Colors.white70)),
            ]),
          ),
        ]),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(
              padding: const EdgeInsets.all(14),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
              child: Row(children: [
                AvatarUbah(
                    foto: _fotoPemilik, nama: _namaPemilik, ukuran: 64, memuat: _gantiFoto, onTap: _ubahFotoPemilik),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Pemilik toko', style: TextStyle(fontSize: 12, color: Warna.redup)),
                    Text(_namaPemilik.isEmpty ? '-' : _namaPemilik,
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Warna.teks)),
                    const SizedBox(height: 2),
                    Text(Api.caraMasuk,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12.5, color: Warna.redup)),
                  ]),
                ),
              ]),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
              child: Column(children: [
                _baris(Symbols.verified_rounded, 'Status', 'Disetujui admin'),
                _baris(Symbols.schedule_rounded, 'Jam buka', _toko.jamBuka ?? '-'),
                _baris(Symbols.call_rounded, 'No. HP / WA', _toko.noHp == null ? '-' : '+${_toko.noHp}'),
                _baris(Symbols.signpost_rounded, 'Alamat', _toko.alamat ?? '-'),
                _baris(Symbols.restaurant_menu_rounded, 'Jumlah menu', '${_menu.length}', akhir: true),
              ]),
            ),
            const SizedBox(height: 12),
            Container(
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
              child: Column(children: [
                ListTile(
                  leading: const Icon(Symbols.edit_rounded, color: Warna.laut, fill: 1),
                  title: const Text('Ubah data toko'),
                  subtitle: const Text('Foto, nama, jam buka, lokasi'),
                  trailing: const Icon(Symbols.chevron_right_rounded),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => DaftarTokoPage(
                      awal: _toko,
                      onSelesai: () {
                        Navigator.of(context).pop();
                        _muatToko();
                      },
                    ),
                  )),
                ),
                if (AppConfig.waAdmin.isNotEmpty)
                  ListTile(
                    leading: const Icon(Symbols.support_agent_rounded, color: Warna.laut, fill: 1),
                    title: const Text('Hubungi admin JSN'),
                    trailing: const Icon(Symbols.chevron_right_rounded),
                    onTap: () => _bukaUrl('https://wa.me/${AppConfig.waAdmin}?text='
                        '${Uri.encodeComponent('Halo admin JSN, saya pemilik toko ${_toko.nama}.')}'),
                  ),
                ListTile(
                  leading: const Icon(Symbols.logout_rounded, color: Warna.redup),
                  title: const Text('Keluar'),
                  onTap: () async {
                    if (_buka) await Api.setBuka(_toko.id, false).catchError((_) {});
                    await Api.keluar();
                  },
                ),
              ]),
            ),
            const SizedBox(height: 12),
            TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: Warna.tenun),
              onPressed: () => konfirmasiHapusAkun(context, sebelum: () => Api.setBuka(_toko.id, false)),
              icon: const Icon(Symbols.person_remove_rounded),
              label: const Text('Hapus akun'),
            ),
          ]),
        ),
      ],
    );
  }

  Widget _baris(IconData ikon, String label, String nilai, {bool akhir = false}) => Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(border: akhir ? null : const Border(bottom: BorderSide(color: Warna.garis))),
        child: Row(children: [
          Icon(ikon, size: 20, color: Warna.laut, fill: 1),
          const SizedBox(width: 12),
          Text(label, style: const TextStyle(color: Warna.redup)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(nilai, textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
        ]),
      );
}
