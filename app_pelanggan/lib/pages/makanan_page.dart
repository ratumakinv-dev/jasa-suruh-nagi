import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../config.dart';
import '../services/api.dart';
import '../services/rute.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/peta_jsn.dart';
import '../widgets/ui.dart';
import 'status_page.dart';

const _namaKategori = {'makanan': 'Makanan', 'minuman': 'Minuman', 'kue': 'Kue & jajanan', 'lainnya': 'Lainnya'};

Future<LatLng> _posisiSaya() async {
  try {
    if (!await Geolocator.isLocationServiceEnabled()) throw Exception();
    var izin = await Geolocator.checkPermission();
    if (izin == LocationPermission.denied) izin = await Geolocator.requestPermission();
    if (izin == LocationPermission.denied || izin == LocationPermission.deniedForever) throw Exception();
    final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high));
    return LatLng(p.latitude, p.longitude);
  } catch (_) {
    return const LatLng(AppConfig.awalLat, AppConfig.awalLng);
  }
}

// ======================================================================
// Daftar toko
// ======================================================================
class MakananPage extends StatefulWidget {
  const MakananPage({super.key});

  @override
  State<MakananPage> createState() => _MakananPageState();
}

class _MakananPageState extends State<MakananPage> {
  LatLng? _posisi;
  List<Toko> _toko = [];
  bool _memuat = true;
  String? _galat;
  String _cari = '';
  String? _kategori;

  @override
  void initState() {
    super.initState();
    _muat();
  }

  Future<void> _muat() async {
    setState(() {
      _memuat = true;
      _galat = null;
    });
    try {
      final p = _posisi ?? await _posisiSaya();
      final t = await Api.tokoSekitar(p);
      if (!mounted) return;
      setState(() {
        _posisi = p;
        _toko = t;
      });
    } catch (e) {
      if (mounted) setState(() => _galat = '$e');
    } finally {
      if (mounted) setState(() => _memuat = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final atas = MediaQuery.paddingOf(context).top;
    final q = _cari.trim().toLowerCase();
    final daftar = _toko
        .where((t) => _kategori == null || t.kategori == _kategori)
        .where((t) => q.isEmpty || t.nama.toLowerCase().contains(q) || (t.deskripsi ?? '').toLowerCase().contains(q))
        .toList();
    return Scaffold(
      backgroundColor: Warna.pasir,
      body: RefreshIndicator(
        onRefresh: _muat,
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            Container(
              padding: EdgeInsets.fromLTRB(8, atas + 4, 20, 22),
              decoration: const BoxDecoration(
                gradient: LinearGradient(colors: [Color(0xFFFF7A6B), Color(0xFFD64545)]),
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(30)),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Symbols.arrow_back_rounded, color: Colors.white),
                  ),
                  const Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('JSN Makan', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                      Text('Pesan dari warung lokal, diantar mitra JSN',
                          style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
                    ]),
                  ),
                  const Icon(Symbols.restaurant_rounded, color: Colors.white, size: 34, fill: 1),
                ]),
                const SizedBox(height: 14),
                Padding(
                  padding: const EdgeInsets.only(left: 12),
                  child: TextField(
                    onChanged: (v) => setState(() => _cari = v),
                    decoration: InputDecoration(
                      hintText: 'Cari warung atau makanan…',
                      prefixIcon: const Icon(Symbols.search_rounded),
                      filled: true,
                      fillColor: Colors.white,
                      contentPadding: EdgeInsets.zero,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(99), borderSide: BorderSide.none),
                    ),
                  ),
                ),
              ]),
            ),
            SizedBox(
              height: 52,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                children: [
                  _chip(null, 'Semua'),
                  for (final e in _namaKategori.entries) _chip(e.key, e.value),
                ],
              ),
            ),
            if (_memuat)
              const Padding(padding: EdgeInsets.only(top: 80), child: Center(child: CircularProgressIndicator()))
            else if (_galat != null)
              Padding(
                padding: const EdgeInsets.all(30),
                child: Column(children: [
                  const Icon(Symbols.wifi_off_rounded, size: 48, color: Warna.redup),
                  const SizedBox(height: 8),
                  const Text('Daftar toko belum bisa dimuat.'),
                  TextButton(onPressed: _muat, child: const Text('Coba lagi')),
                ]),
              )
            else if (daftar.isEmpty)
              const Padding(
                padding: EdgeInsets.fromLTRB(30, 60, 30, 30),
                child: Column(children: [
                  Icon(Symbols.storefront_rounded, size: 56, color: Warna.tenun, fill: 1),
                  SizedBox(height: 10),
                  Text('Belum ada toko di sekitar Anda', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                  SizedBox(height: 4),
                  Text('Warung dan restoran lokal segera bergabung dengan JSN.',
                      textAlign: TextAlign.center, style: TextStyle(color: Warna.redup)),
                ]),
              )
            else
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                child: Column(children: [for (final t in daftar) _kartuToko(t)]),
              ),
          ],
        ),
      ),
    );
  }

  Widget _chip(String? k, String label) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          selected: _kategori == k,
          onSelected: (_) => setState(() => _kategori = k),
          label: Text(label),
          showCheckmark: false,
          selectedColor: Warna.tenun,
          labelStyle: TextStyle(fontWeight: FontWeight.w700, color: _kategori == k ? Colors.white : Warna.teks),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(99)),
        ),
      );

  Widget _kartuToko(Toko t) {
    return GestureDetector(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => TokoPage(toko: t))),
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          boxShadow: [BoxShadow(color: Warna.navy.withValues(alpha: .06), blurRadius: 14, offset: const Offset(0, 6))],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AspectRatio(
            aspectRatio: 16 / 7,
            child: Stack(fit: StackFit.expand, children: [
              t.foto == null
                  ? Container(color: const Color(0xFFFBE7E7), child: const Icon(Symbols.restaurant_rounded, size: 46, color: Warna.tenun))
                  : ColorFiltered(
                      colorFilter: t.buka
                          ? const ColorFilter.mode(Colors.transparent, BlendMode.dst)
                          : const ColorFilter.mode(Colors.grey, BlendMode.saturation),
                      child: Image.network(t.foto!, fit: BoxFit.cover),
                    ),
              Positioned(
                left: 10,
                top: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: t.buka ? const Color(0xFF12A16B) : Colors.black54,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(t.buka ? 'BUKA' : 'TUTUP',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 11.5)),
                ),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t.nama, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Warna.teks)),
                  const SizedBox(height: 2),
                  Text(
                    [
                      _namaKategori[t.kategori] ?? 'Toko',
                      if ((t.deskripsi ?? '').isNotEmpty) t.deskripsi!,
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Warna.redup),
                  ),
                ]),
              ),
              const SizedBox(width: 8),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Row(children: [
                  const Icon(Symbols.near_me_rounded, size: 15, color: Warna.laut, fill: 1),
                  const SizedBox(width: 3),
                  Text(teksJarak(t.jarakM / 1000), style: const TextStyle(fontWeight: FontWeight.w800)),
                ]),
                if (t.jumlahPesanan > 0)
                  Text('${t.jumlahPesanan} pesanan', style: const TextStyle(fontSize: 11.5, color: Warna.redup)),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

// ======================================================================
// Halaman toko + keranjang
// ======================================================================
class TokoPage extends StatefulWidget {
  final Toko toko;
  const TokoPage({super.key, required this.toko});

  @override
  State<TokoPage> createState() => _TokoPageState();
}

class _TokoPageState extends State<TokoPage> {
  List<MenuToko> _menu = [];
  bool _memuat = true;
  final Map<int, int> _jumlah = {};
  final Map<int, String> _catatan = {};

  @override
  void initState() {
    super.initState();
    _muatMenu();
  }

  String? _galat;

  Future<void> _muatMenu() async {
    // (di initState _memuat sudah true; setState di sana tidak diizinkan)
    if (!_memuat || _galat != null) {
      setState(() {
        _memuat = true;
        _galat = null;
      });
    }
    try {
      final m = await Api.menuToko(widget.toko.id);
      if (mounted) setState(() => _menu = m);
    } catch (e) {
      if (mounted) setState(() => _galat = '$e');
    } finally {
      if (mounted) setState(() => _memuat = false);
    }
  }

  int get _totalItem => _jumlah.values.fold(0, (a, b) => a + b);
  int get _totalHarga => _menu.fold(0, (s, m) => s + m.harga * (_jumlah[m.id] ?? 0));

  void _ubah(MenuToko m, int d) {
    HapticFeedback.selectionClick();
    setState(() {
      final n = (_jumlah[m.id] ?? 0) + d;
      if (n <= 0) {
        _jumlah.remove(m.id);
        _catatan.remove(m.id);
      } else {
        _jumlah[m.id] = n.clamp(1, 50);
      }
    });
  }

  Future<void> _ubahCatatan(MenuToko m) async {
    final c = TextEditingController(text: _catatan[m.id] ?? '');
    final hasil = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Catatan untuk ${m.nama}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          TextField(
            controller: c,
            autofocus: true,
            maxLength: 120,
            decoration: const InputDecoration(hintText: 'mis. tidak pedas, sambal dipisah'),
          ),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Simpan catatan')),
        ]),
      ),
    );
    if (hasil != null) setState(() => hasil.isEmpty ? _catatan.remove(m.id) : _catatan[m.id] = hasil);
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.toko;
    final kelompok = <String, List<MenuToko>>{};
    for (final m in _menu) {
      (kelompok[m.kategori ?? 'Menu'] ??= []).add(m);
    }
    return Scaffold(
      backgroundColor: Warna.pasir,
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            expandedHeight: 210,
            backgroundColor: Warna.tenun,
            foregroundColor: Colors.white,
            flexibleSpace: FlexibleSpaceBar(
              title: Text(t.nama, style: const TextStyle(fontWeight: FontWeight.w800)),
              background: Stack(fit: StackFit.expand, children: [
                t.foto == null
                    ? const DecoratedBox(
                        decoration: BoxDecoration(gradient: LinearGradient(colors: [Color(0xFFFF7A6B), Color(0xFFD64545)])))
                    : Image.network(t.foto!, fit: BoxFit.cover),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x33000000), Color(0xCC000000)],
                    ),
                  ),
                ),
              ]),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: t.buka ? const Color(0xFFE3F7EE) : const Color(0xFFFBE7E7),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(t.buka ? 'Buka' : 'Tutup',
                          style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                              color: t.buka ? const Color(0xFF0B6B47) : Warna.tenun)),
                    ),
                    const SizedBox(width: 8),
                    Text(t.jamBuka ?? '', style: const TextStyle(color: Warna.redup)),
                    const Spacer(),
                    const Icon(Symbols.near_me_rounded, size: 15, color: Warna.laut, fill: 1),
                    Text(' ${teksJarak(t.jarakM / 1000)}', style: const TextStyle(fontWeight: FontWeight.w800)),
                  ]),
                  if ((t.deskripsi ?? '').isNotEmpty) ...[const SizedBox(height: 8), Text(t.deskripsi!)],
                  if ((t.alamat ?? '').isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Row(children: [
                      const Icon(Symbols.location_on_rounded, size: 16, color: Warna.redup, fill: 1),
                      const SizedBox(width: 4),
                      Expanded(child: Text(t.alamat!, style: const TextStyle(color: Warna.redup, fontSize: 12.5))),
                    ]),
                  ],
                ]),
              ),
            ),
          ),
          if (_memuat)
            const SliverToBoxAdapter(
                child: Padding(padding: EdgeInsets.only(top: 60), child: Center(child: CircularProgressIndicator())))
          else if (_galat != null)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 50, 24, 0),
                child: Column(children: [
                  const Icon(Symbols.wifi_off_rounded, size: 44, color: Warna.redup),
                  const SizedBox(height: 8),
                  const Text('Menu gagal dimuat', style: TextStyle(fontWeight: FontWeight.w800)),
                  Text(_galat!, textAlign: TextAlign.center, style: const TextStyle(color: Warna.redup, fontSize: 12)),
                  TextButton(onPressed: _muatMenu, child: const Text('Coba lagi')),
                ]),
              ),
            )
          else if (_menu.isEmpty)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.only(top: 60),
                child: Center(child: Text('Toko ini belum punya menu.', style: TextStyle(color: Warna.redup))),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 120),
              sliver: SliverList.list(children: [
                for (final e in kelompok.entries) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
                    child: Text(e.key, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  ),
                  for (final m in e.value) _kartuMenu(m, t.buka),
                ],
              ]),
            ),
        ],
      ),
      bottomNavigationBar: _totalItem == 0
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(22),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => CheckoutMakananPage(
                        toko: t,
                        menu: _menu,
                        jumlah: Map.of(_jumlah),
                        catatan: Map.of(_catatan),
                      ),
                    )),
                    child: Ink(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                      decoration: BoxDecoration(
                        gradient: Warna.gradasiTombol,
                        borderRadius: BorderRadius.circular(22),
                        boxShadow: [BoxShadow(color: Warna.laut.withValues(alpha: .35), blurRadius: 16, offset: const Offset(0, 6))],
                      ),
                      child: Row(children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(12)),
                          child: const Icon(Symbols.shopping_bag_rounded, color: Colors.white, fill: 1),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('$_totalItem item', style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
                            Text(rupiah(_totalHarga),
                                style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
                          ]),
                        ),
                        const Text('Lanjut', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
                        const Icon(Symbols.chevron_right_rounded, color: Colors.white),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
    );
  }

  Widget _kartuMenu(MenuToko m, bool tokoBuka) {
    final n = _jumlah[m.id] ?? 0;
    final bisa = m.tersedia && tokoBuka;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: n > 0 ? Border.all(color: Warna.laut, width: 1.6) : null,
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            width: 88,
            height: 88,
            child: m.foto == null
                ? Container(color: const Color(0xFFFBE7E7), child: const Icon(Symbols.restaurant_rounded, color: Warna.tenun))
                : ColorFiltered(
                    colorFilter: bisa
                        ? const ColorFilter.mode(Colors.transparent, BlendMode.dst)
                        : const ColorFilter.mode(Colors.grey, BlendMode.saturation),
                    child: Image.network(m.foto!, fit: BoxFit.cover),
                  ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: SizedBox(
            height: 88,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(m.nama, maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              if ((m.deskripsi ?? '').isNotEmpty)
                Text(m.deskripsi!, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: Warna.redup)),
              if (n > 0)
                GestureDetector(
                  onTap: () => _ubahCatatan(m),
                  child: Text(
                    (_catatan[m.id] ?? '').isEmpty ? '+ catatan' : 'Catatan: ${_catatan[m.id]}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: Warna.laut, fontWeight: FontWeight.w700),
                  ),
                ),
              const Spacer(),
              Row(children: [
                Text(rupiah(m.harga), style: const TextStyle(fontWeight: FontWeight.w800, color: Warna.navy, fontSize: 15)),
                const Spacer(),
                if (!m.tersedia)
                  const Text('Habis', style: TextStyle(color: Warna.tenun, fontWeight: FontWeight.w800))
                else if (n == 0)
                  SizedBox(
                    height: 34,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        // tema memakai lebar penuh (Size.fromHeight); di dalam Row itu membuat lebar tak terhingga
                        minimumSize: const Size(0, 34),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(99)),
                      ),
                      onPressed: bisa ? () => _ubah(m, 1) : null,
                      child: const Text('Tambah'),
                    ),
                  )
                else
                  Row(children: [
                    _tombolJumlah(Symbols.remove_rounded, () => _ubah(m, -1)),
                    SizedBox(
                      width: 32,
                      child: Text('$n', textAlign: TextAlign.center,
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    ),
                    _tombolJumlah(Symbols.add_rounded, () => _ubah(m, 1)),
                  ]),
              ]),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _tombolJumlah(IconData ikon, VoidCallback onTap) => Material(
        color: Warna.laut,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Padding(padding: const EdgeInsets.all(6), child: Icon(ikon, color: Colors.white, size: 18)),
        ),
      );
}

// ======================================================================
// Checkout
// ======================================================================
class CheckoutMakananPage extends StatefulWidget {
  final Toko toko;
  final List<MenuToko> menu;
  final Map<int, int> jumlah;
  final Map<int, String> catatan;
  const CheckoutMakananPage(
      {super.key, required this.toko, required this.menu, required this.jumlah, required this.catatan});

  @override
  State<CheckoutMakananPage> createState() => _CheckoutMakananPageState();
}

class _CheckoutMakananPageState extends State<CheckoutMakananPage> {
  final _peta = MapController();
  final _patokan = TextEditingController();
  final _catatanUmum = TextEditingController();
  LatLng _tujuan = const LatLng(AppConfig.awalLat, AppConfig.awalLng);
  PerkiraanTarif? _ongkir;
  bool _hitung = true;
  bool _kirim = false;
  Timer? _tunda;

  @override
  void initState() {
    super.initState();
    _posisiSaya().then((p) {
      if (!mounted) return;
      setState(() => _tujuan = p);
      try {
        _peta.move(p, 16);
      } catch (_) {}
      _hitungOngkir();
    });
  }

  @override
  void dispose() {
    _tunda?.cancel();
    super.dispose();
  }

  int get _totalMakanan =>
      widget.menu.fold(0, (s, m) => s + m.harga * (widget.jumlah[m.id] ?? 0));

  Future<void> _hitungOngkir() async {
    setState(() => _hitung = true);
    try {
      final t = await Api.hitungTarif('makan', widget.toko.lokasi, _tujuan);
      if (mounted) setState(() => _ongkir = t);
    } catch (_) {
    } finally {
      if (mounted) setState(() => _hitung = false);
    }
  }

  Future<void> _pesan() async {
    setState(() => _kirim = true);
    try {
      final id = await Api.pesanMakanan(
        tokoId: widget.toko.id,
        items: {
          for (final e in widget.jumlah.entries) e.key: (jumlah: e.value, catatan: widget.catatan[e.key]),
        },
        tujuan: _tujuan,
        alamatTujuan: _patokan.text.trim(),
        catatan: _catatanUmum.text.trim(),
      );
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      final nav = Navigator.of(context);
      nav.popUntil((r) => r.isFirst);
      nav.push(MaterialPageRoute(builder: (_) => StatusPage(orderId: id)));
    } on PostgrestException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Pesanan gagal: ${e.message}')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Pesanan gagal: $e')));
    } finally {
      if (mounted) setState(() => _kirim = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ongkir = _ongkir?.tarif;
    final total = _totalMakanan + (ongkir ?? 0);
    return Scaffold(
      backgroundColor: Warna.pasir,
      appBar: AppBar(title: const Text('Periksa pesanan')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 4, 16, 24 + MediaQuery.paddingOf(context).bottom),
        children: [
          // Toko + item
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Icon(Symbols.storefront_rounded, color: Warna.tenun, fill: 1),
                const SizedBox(width: 8),
                Expanded(child: Text(widget.toko.nama, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
              ]),
              const Divider(height: 20),
              for (final m in widget.menu.where((m) => (widget.jumlah[m.id] ?? 0) > 0))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${widget.jumlah[m.id]}x', style: const TextStyle(fontWeight: FontWeight.w800, color: Warna.laut)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(m.nama, style: const TextStyle(fontWeight: FontWeight.w700)),
                        if ((widget.catatan[m.id] ?? '').isNotEmpty)
                          Text(widget.catatan[m.id]!, style: const TextStyle(fontSize: 12, color: Warna.redup)),
                      ]),
                    ),
                    Text(rupiah(m.harga * widget.jumlah[m.id]!)),
                  ]),
                ),
            ]),
          ),
          const SizedBox(height: 12),
          // Tujuan
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 4, 4, 8),
            child: Text('Antar ke mana?', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          ),
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: SizedBox(
              height: 220,
              child: Stack(children: [
                FlutterMap(
                  mapController: _peta,
                  options: MapOptions(
                    initialCenter: _tujuan,
                    initialZoom: 16,
                    onPositionChanged: (camera, gerak) {
                      _tujuan = camera.center;
                      if (gerak) {
                        _tunda?.cancel();
                        _tunda = Timer(const Duration(milliseconds: 700), _hitungOngkir);
                      }
                    },
                  ),
                  children: [
                    lapisanPeta(),
                    MarkerLayer(markers: [
                      markerPin(widget.toko.lokasi, warna: Warna.tenun, ikon: Symbols.storefront_rounded, label: 'Toko'),
                    ]),
                  ],
                ),
                const IgnorePointer(
                  child: Center(
                    child: Padding(
                      padding: EdgeInsets.only(bottom: PinLokasi.tinggi),
                      child: SizedBox(
                        width: PinLokasi.lebar,
                        height: PinLokasi.tinggi,
                        child: PinLokasi(warna: Warna.laut, ikon: Symbols.home_rounded, label: 'Antar ke sini'),
                      ),
                    ),
                  ),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _patokan,
            decoration: InputDecoration(
              prefixIcon: const Icon(Symbols.signpost_rounded, color: Warna.laut),
              hintText: 'Patokan rumah, mis. pagar hijau dekat kios',
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _catatanUmum,
            decoration: InputDecoration(
              prefixIcon: const Icon(Symbols.sticky_note_2_rounded, color: Warna.laut),
              hintText: 'Catatan untuk toko / mitra (boleh kosong)',
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: 14),
          // Rincian bayar
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
            child: Column(children: [
              _baris('Harga makanan', rupiah(_totalMakanan)),
              _baris(
                'Ongkos kirim${_ongkir == null ? '' : ' (${teksJarak(_ongkir!.jarakKm)})'}',
                _hitung ? 'menghitung…' : rupiah(ongkir),
              ),
              const Divider(height: 20),
              Row(children: [
                const Expanded(child: Text('Total bayar tunai', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
                Text(rupiah(total), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 22, color: Warna.navy)),
              ]),
              const SizedBox(height: 6),
              const Row(children: [
                Icon(Symbols.payments_rounded, size: 16, color: Warna.redup, fill: 1),
                SizedBox(width: 6),
                Expanded(
                  child: Text('Bayar ke mitra saat pesanan tiba.', style: TextStyle(fontSize: 12, color: Warna.redup)),
                ),
              ]),
            ]),
          ),
          const SizedBox(height: 18),
          TombolGradasi(
            label: 'Pesan sekarang',
            ikon: Symbols.send_rounded,
            memuat: _kirim,
            onPressed: (_kirim || _hitung || !widget.toko.buka) ? null : _pesan,
          ),
          if (!widget.toko.buka)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('Toko sedang tutup.', textAlign: TextAlign.center, style: TextStyle(color: Warna.tenun)),
            ),
        ],
      ),
    );
  }

  Widget _baris(String kiri, String kanan) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Expanded(child: Text(kiri, style: const TextStyle(color: Warna.redup))),
          Text(kanan, style: const TextStyle(fontWeight: FontWeight.w700)),
        ]),
      );
}
