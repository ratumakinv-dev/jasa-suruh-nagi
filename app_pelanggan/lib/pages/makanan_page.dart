import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../services/api.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/makanan_ui.dart';
import 'toko_page.dart';

/// Beranda JSN Makan: kategori, pintasan, pesan ulang, promo, daftar toko.
class MakananPage extends StatefulWidget {
  const MakananPage({super.key});

  @override
  State<MakananPage> createState() => _MakananPageState();
}

enum _Urut { terdekat, rating, terlaris, termurah }

class _MakananPageState extends State<MakananPage> {
  LatLng? _posisi;
  List<Toko> _toko = [];
  List<String> _pernah = [];
  Set<String> _favorit = {};
  bool _memuat = true;
  String? _galat;

  final _cari = TextEditingController();
  String? _jenis; // filter jenis masakan
  String? _pintasan; // promo | ambil | favorit
  _Urut _urut = _Urut.terdekat;
  bool _hanyaBuka = false;

  @override
  void initState() {
    super.initState();
    _muat();
  }

  @override
  void dispose() {
    _cari.dispose();
    super.dispose();
  }

  Future<void> _muat() async {
    setState(() {
      _memuat = true;
      _galat = null;
    });
    try {
      final p = _posisi ?? await posisiSaya();
      final hasil = await Future.wait([
        Api.tokoSekitar(p),
        Api.tokoPernahDipesan().catchError((_) => <String>[]),
        Api.tokoFavorit().catchError((_) => <String>{}),
      ]);
      if (!mounted) return;
      setState(() {
        _posisi = p;
        _toko = hasil[0] as List<Toko>;
        _pernah = hasil[1] as List<String>;
        _favorit = hasil[2] as Set<String>;
      });
    } catch (e) {
      if (mounted) setState(() => _galat = '$e');
    } finally {
      if (mounted) setState(() => _memuat = false);
    }
  }

  Future<void> _buka(Toko t, {bool ambil = false}) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => TokoPage(toko: t, favorit: _favorit.contains(t.id), ambilSendiri: ambil),
    ));
    Api.tokoFavorit().then((f) {
      if (mounted) setState(() => _favorit = f);
    }).catchError((_) {});
  }

  List<Toko> get _daftar {
    final q = _cari.text.trim().toLowerCase();
    final d = _toko.where((t) {
      if (_hanyaBuka && !t.buka) return false;
      if (_jenis != null && !t.jenisMasakan.contains(_jenis)) return false;
      if (_pintasan == 'promo' && !t.adaPromo) return false;
      if (_pintasan == 'ambil' && !t.bisaAmbil) return false;
      if (_pintasan == 'favorit' && !_favorit.contains(t.id)) return false;
      if (q.isNotEmpty &&
          !t.nama.toLowerCase().contains(q) &&
          !(t.deskripsi ?? '').toLowerCase().contains(q) &&
          !t.menuUnggulan.any((m) => m.nama.toLowerCase().contains(q)) &&
          !t.jenisMasakan.any((j) => (jenisMasakan[j] ?? j).toLowerCase().contains(q))) {
        return false;
      }
      return true;
    }).toList();
    int banding(Toko a, Toko b) => switch (_urut) {
          _Urut.terdekat => a.jarakM.compareTo(b.jarakM),
          _Urut.rating => (b.ratingRata ?? 0).compareTo(a.ratingRata ?? 0),
          _Urut.terlaris => b.jumlahPesanan.compareTo(a.jumlahPesanan),
          _Urut.termurah => (a.hargaMin ?? 1 << 30).compareTo(b.hargaMin ?? 1 << 30),
        };
    d.sort((a, b) {
      if (a.buka != b.buka) return a.buka ? -1 : 1; // toko buka di atas
      return banding(a, b);
    });
    return d;
  }

  bool get _sedangSaring => _jenis != null || _pintasan != null || _cari.text.trim().isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final atas = MediaQuery.paddingOf(context).top;
    final daftar = _daftar;
    final pernah = [
      for (final id in _pernah)
        if (_toko.any((t) => t.id == id)) _toko.firstWhere((t) => t.id == id),
    ];
    final promo = _toko.where((t) => t.buka && t.adaPromo).toList();
    final jenisAda = jenisMasakan.keys.where((j) => _toko.any((t) => t.jenisMasakan.contains(j))).toList();
    final jenisTampil = jenisAda.isEmpty ? jenisMasakan.keys.toList() : jenisAda;

    return Scaffold(
      backgroundColor: Warna.pasir,
      body: RefreshIndicator(
        onRefresh: _muat,
        child: CustomScrollView(slivers: [
          // ---------- Header: alamat + cari ----------
          SliverToBoxAdapter(
            child: Container(
              padding: EdgeInsets.fromLTRB(4, atas + 2, 16, 16),
              decoration: const BoxDecoration(
                gradient: LinearGradient(colors: [Color(0xFFFF7A6B), merahMakan]),
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(26)),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  IconButton(
                    onPressed: () => Navigator.maybePop(context),
                    icon: const Icon(Symbols.arrow_back_rounded, color: Colors.white),
                  ),
                  Expanded(
                    child: InkWell(
                      onTap: () {
                        setState(() => _posisi = null);
                        _muat();
                      },
                      child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Antar ke', style: TextStyle(color: Colors.white70, fontSize: 12)),
                        Row(children: [
                          Icon(Symbols.location_on_rounded, color: Colors.white, size: 18, fill: 1),
                          SizedBox(width: 2),
                          Flexible(
                            child: Text('Lokasi saya sekarang',
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
                          ),
                          Icon(Symbols.refresh_rounded, color: Colors.white70, size: 18),
                        ]),
                      ]),
                    ),
                  ),
                  const Text('JSN Makan', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
                ]),
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.only(left: 12),
                  child: TextField(
                    controller: _cari,
                    onChanged: (_) => setState(() {}),
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: 'Kamu mau makan apa?',
                      prefixIcon: const Icon(Symbols.search_rounded),
                      suffixIcon: _cari.text.isEmpty
                          ? null
                          : IconButton(
                              icon: const Icon(Symbols.close_rounded),
                              onPressed: () => setState(_cari.clear),
                            ),
                      filled: true,
                      fillColor: Colors.white,
                      contentPadding: const EdgeInsets.symmetric(vertical: 12),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                    ),
                  ),
                ),
              ]),
            ),
          ),

          // ---------- Kategori bergambar ----------
          SliverToBoxAdapter(
            child: SizedBox(
              height: 96,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(12, 14, 12, 0),
                children: [for (final j in jenisTampil) _ikonJenis(j)],
              ),
            ),
          ),

          // ---------- Pintasan ----------
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: Row(children: [
                _pintas('dekat', Symbols.near_me_rounded, 'Dekat\nSaya', const Color(0xFF1E9BD6)),
                _pintas('promo', Symbols.sell_rounded, 'Promo\nHemat', merahMakan),
                _pintas('ambil', Symbols.shopping_bag_rounded, 'Ambil\nSendiri', hijauMakan),
                _pintas('favorit', Symbols.favorite_rounded, 'Toko\nFavorit', const Color(0xFFC2185B)),
              ]),
            ),
          ),

          if (_memuat)
            const SliverFillRemaining(hasScrollBody: false, child: Center(child: CircularProgressIndicator()))
          else if (_galat != null)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Symbols.wifi_off_rounded, size: 46, color: Warna.redup),
                  const SizedBox(height: 8),
                  const Text('Daftar toko belum bisa dimuat.'),
                  TextButton(onPressed: _muat, child: const Text('Coba lagi')),
                ]),
              ),
            )
          else ...[
            // ---------- Pesan ulang ----------
            if (pernah.isNotEmpty && !_sedangSaring) ...[
              _judul('Pesan Ulang', 'Toko langganan Anda'),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 150,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    children: [for (final t in pernah.take(10)) _kartuKecil(t)],
                  ),
                ),
              ),
            ],
            // ---------- Promo ----------
            if (promo.isNotEmpty && !_sedangSaring) ...[
              _judul('Promo Hari Ini', 'Diskon dari toko pilihan'),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 112,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    children: [for (final t in promo.take(10)) _kartuPromo(t)],
                  ),
                ),
              ),
            ],
            // ---------- Filter & urutan ----------
            SliverToBoxAdapter(
              child: SizedBox(
                height: 50,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 2),
                  children: [
                    _chipUrut(),
                    const SizedBox(width: 8),
                    FilterChip(
                      label: const Text('Buka sekarang'),
                      selected: _hanyaBuka,
                      showCheckmark: false,
                      selectedColor: merahMuda,
                      side: BorderSide(color: _hanyaBuka ? merahMakan : Warna.garis),
                      labelStyle: TextStyle(fontWeight: FontWeight.w700, color: _hanyaBuka ? merahMakan : Warna.teks),
                      onSelected: (v) => setState(() => _hanyaBuka = v),
                    ),
                    if (_sedangSaring) ...[
                      const SizedBox(width: 8),
                      ActionChip(
                        avatar: const Icon(Symbols.filter_alt_off_rounded, size: 18),
                        label: const Text('Hapus filter'),
                        onPressed: () => setState(() {
                          _jenis = null;
                          _pintasan = null;
                          _cari.clear();
                        }),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            _judul(
              _pintasan == 'promo'
                  ? 'Toko dengan promo'
                  : _pintasan == 'ambil'
                      ? 'Bisa ambil sendiri — tanpa ongkir'
                      : _pintasan == 'favorit'
                          ? 'Toko favorit Anda'
                          : _jenis != null
                              ? jenisMasakan[_jenis]!
                              : 'Semua toko di sekitar Anda',
              '${daftar.length} toko',
            ),
            if (daftar.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 30, 24, 40),
                  child: Column(children: [
                    const Icon(Symbols.storefront_rounded, size: 52, color: merahMakan, fill: 1),
                    const SizedBox(height: 10),
                    Text(
                      _toko.isEmpty ? 'Belum ada toko di sekitar Anda' : 'Tidak ada toko yang cocok',
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _toko.isEmpty ? 'Warung dan restoran lokal segera bergabung dengan JSN.' : 'Coba kata kunci atau filter lain.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Warna.redup),
                    ),
                  ]),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                sliver: SliverList.builder(itemCount: daftar.length, itemBuilder: (_, i) => _kartuToko(daftar[i])),
              ),
          ],
        ]),
      ),
    );
  }

  Widget _judul(String judul, String sub) => SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(child: Text(judul, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Warna.teks))),
            Text(sub, style: const TextStyle(color: Warna.redup, fontSize: 12.5)),
          ]),
        ),
      );

  Widget _ikonJenis(String j) {
    final (ikon, warna) = ikonMasakan[j] ?? (Symbols.restaurant_rounded, merahMakan);
    final pilih = _jenis == j;
    return GestureDetector(
      onTap: () => setState(() => _jenis = pilih ? null : j),
      child: Container(
        width: 76,
        margin: const EdgeInsets.symmetric(horizontal: 2),
        child: Column(children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: pilih ? warna : warna.withValues(alpha: .12),
              shape: BoxShape.circle,
              border: Border.all(color: pilih ? warna : Colors.transparent, width: 2),
            ),
            child: Icon(ikon, color: pilih ? Colors.white : warna, size: 28, fill: 1),
          ),
          const SizedBox(height: 4),
          Text(jenisMasakan[j] ?? j,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, fontWeight: pilih ? FontWeight.w800 : FontWeight.w600, color: Warna.teks)),
        ]),
      ),
    );
  }

  Widget _pintas(String kode, IconData ikon, String label, Color warna) {
    final pilih = kode == 'dekat' ? _urut == _Urut.terdekat && _pintasan == null : _pintasan == kode;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Material(
          color: pilih ? warna.withValues(alpha: .12) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => setState(() {
              if (kode == 'dekat') {
                _pintasan = null;
                _urut = _Urut.terdekat;
              } else {
                _pintasan = _pintasan == kode ? null : kode;
              }
            }),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: pilih ? warna : Warna.garis),
              ),
              child: Column(children: [
                Icon(ikon, color: warna, fill: 1),
                const SizedBox(height: 4),
                Text(label,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, height: 1.15, color: Warna.teks)),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _chipUrut() {
    const label = {
      _Urut.terdekat: 'Terdekat',
      _Urut.rating: 'Rating tertinggi',
      _Urut.terlaris: 'Terlaris',
      _Urut.termurah: 'Termurah',
    };
    return PopupMenuButton<_Urut>(
      initialValue: _urut,
      onSelected: (u) => setState(() => _urut = u),
      itemBuilder: (_) => [for (final e in label.entries) PopupMenuItem(value: e.key, child: Text(e.value))],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Warna.garis),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Symbols.swap_vert_rounded, size: 18),
          const SizedBox(width: 4),
          Text('Urutkan: ${label[_urut]}', style: const TextStyle(fontWeight: FontWeight.w700)),
          const Icon(Symbols.expand_more_rounded, size: 18),
        ]),
      ),
    );
  }

  Widget _kartuKecil(Toko t) => GestureDetector(
        onTap: () => _buka(t),
        child: Container(
          width: 128,
          margin: const EdgeInsets.symmetric(horizontal: 4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Stack(children: [
              FotoBulat(t.foto, lebar: 128, tinggi: 90, ikon: Symbols.storefront_rounded, redup: !t.buka),
              if (!t.buka)
                const Positioned(left: 6, top: 6, child: Label('Tutup', warna: Colors.white, latar: Color(0xCC000000))),
            ]),
            const SizedBox(height: 4),
            Text(t.nama, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
            Row(children: [
              BarisRating(nilai: t.ratingRata, jumlah: 0, ukuran: 11.5),
              const Text(' · ', style: TextStyle(color: Warna.redup)),
              Text(teksKm(t.jarakM), style: const TextStyle(fontSize: 11.5, color: Warna.redup)),
            ]),
          ]),
        ),
      );

  Widget _kartuPromo(Toko t) => GestureDetector(
        onTap: () => _buka(t),
        child: Container(
          width: 250,
          margin: const EdgeInsets.symmetric(horizontal: 4),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFFFFF1E6), Color(0xFFFFE0E0)]),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFFFD0C8)),
          ),
          child: Row(children: [
            FotoBulat(t.foto, lebar: 72, tinggi: 90, ikon: Symbols.storefront_rounded),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                if (t.diskonPersen > 0)
                  Text('Diskon ${t.diskonPersen}%',
                      style: const TextStyle(color: merahMakan, fontWeight: FontWeight.w800, fontSize: 18)),
                if ((t.promoTeks ?? '').isNotEmpty)
                  Text(t.promoTeks!, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5)),
                const SizedBox(height: 4),
                Text(t.nama,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, color: Warna.teks)),
              ]),
            ),
          ]),
        ),
      );

  Widget _kartuToko(Toko t) {
    final jenis = t.jenisMasakan.map((j) => jenisMasakan[j] ?? j).join(' · ');
    return GestureDetector(
      onTap: () => _buka(t, ambil: _pintasan == 'ambil'),
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          boxShadow: [BoxShadow(color: Warna.navy.withValues(alpha: .05), blurRadius: 10, offset: const Offset(0, 3))],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Stack(children: [
              FotoBulat(t.foto, lebar: 78, tinggi: 78, ikon: Symbols.storefront_rounded, redup: !t.buka),
              if (_favorit.contains(t.id))
                const Positioned(
                  right: 4,
                  top: 4,
                  child: Icon(Symbols.favorite_rounded, color: merahMakan, fill: 1, size: 18,
                      shadows: [Shadow(color: Colors.white, blurRadius: 4)]),
                ),
            ]),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t.nama, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: Warna.teks)),
                const SizedBox(height: 2),
                Row(children: [
                  BarisRating(nilai: t.ratingRata, jumlah: t.jumlahUlasan),
                  if (jenis.isNotEmpty) ...[
                    const Text('  ·  ', style: TextStyle(color: Warna.redup)),
                    Flexible(
                      child: Text(jenis, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Warna.redup, fontSize: 12.5)),
                    ),
                  ],
                ]),
                const SizedBox(height: 3),
                Text(
                  t.buka
                      ? '${teksKm(t.jarakM)} · ± ${t.menitAntar} mnt${t.hargaMin == null ? '' : ' · mulai ${rupiah(t.hargaMin)}'}'
                      : 'Tutup · ${t.jamBuka ?? 'buka lagi nanti'}',
                  style: TextStyle(color: t.buka ? Warna.redup : merahMakan, fontSize: 12.5, fontWeight: t.buka ? null : FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Wrap(spacing: 6, runSpacing: 4, children: [
                  if (t.diskonPersen > 0) Label('Diskon ${t.diskonPersen}%', ikon: Symbols.sell_rounded),
                  if ((t.promoTeks ?? '').isNotEmpty && t.diskonPersen == 0) Label(t.promoTeks!, ikon: Symbols.sell_rounded),
                  if (t.bisaAmbil)
                    const Label('Bisa ambil sendiri', warna: hijauMakan, latar: Color(0xFFE3F7EE), ikon: Symbols.shopping_bag_rounded),
                  if (t.jumlahPesanan >= 20)
                    const Label('Terlaris', warna: Color(0xFFB86E00), latar: Warna.kuningMuda, ikon: Symbols.local_fire_department_rounded),
                ]),
              ]),
            ),
          ]),
          if (t.menuUnggulan.isNotEmpty) ...[
            const SizedBox(height: 10),
            SizedBox(
              height: 112,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final m in t.menuUnggulan)
                    Container(
                      width: 92,
                      margin: const EdgeInsets.only(right: 8),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        FotoBulat(m.foto, lebar: 92, tinggi: 70, radius: 12, redup: !t.buka),
                        const SizedBox(height: 3),
                        Text(rupiah(m.harga), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                        Text(m.nama, maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11.5, color: Warna.redup)),
                      ]),
                    ),
                ],
              ),
            ),
          ],
        ]),
      ),
    );
  }
}
