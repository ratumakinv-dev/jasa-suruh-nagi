import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/api.dart';
import '../services/keranjang.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/makanan_ui.dart';
import 'checkout_makanan_page.dart';

/// Halaman satu toko: info, diantar/ambil sendiri, rekomendasi & terlaris, ulasan, menu per kategori.
class TokoPage extends StatefulWidget {
  final Toko toko;
  final bool favorit;
  final bool ambilSendiri;
  const TokoPage({super.key, required this.toko, this.favorit = false, this.ambilSendiri = false});

  @override
  State<TokoPage> createState() => _TokoPageState();
}

class _TokoPageState extends State<TokoPage> {
  late final Keranjang _keranjang = Keranjang(widget.toko);
  late bool _favorit = widget.favorit;
  late bool _ambil = widget.ambilSendiri && widget.toko.bisaAmbil;
  List<MenuToko> _menu = [];
  List<UlasanToko> _ulasan = [];
  bool _memuat = true;
  String? _galat;
  bool _cariAktif = false;
  final _cari = TextEditingController();
  final _gulir = ScrollController();
  final Map<String, GlobalKey> _kunciKategori = {};

  Toko get t => widget.toko;

  @override
  void initState() {
    super.initState();
    _keranjang.addListener(_berubah);
    _muat();
  }

  void _berubah() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _keranjang.removeListener(_berubah);
    _cari.dispose();
    _gulir.dispose();
    super.dispose();
  }

  Future<void> _muat() async {
    if (!_memuat || _galat != null) {
      setState(() {
        _memuat = true;
        _galat = null;
      });
    }
    try {
      final hasil = await Future.wait([
        Api.menuToko(t.id),
        Api.ulasanToko(t.id, batas: 20).catchError((_) => <UlasanToko>[]),
      ]);
      if (!mounted) return;
      setState(() {
        _menu = hasil[0] as List<MenuToko>;
        _ulasan = hasil[1] as List<UlasanToko>;
      });
    } catch (e) {
      if (mounted) setState(() => _galat = '$e');
    } finally {
      if (mounted) setState(() => _memuat = false);
    }
  }

  void _pesan(String s) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(s), duration: const Duration(seconds: 2)));

  Future<void> _gantiFavorit() async {
    final baru = !_favorit;
    setState(() => _favorit = baru);
    HapticFeedback.selectionClick();
    try {
      await Api.setFavorit(t.id, baru);
      _pesan(baru ? 'Ditambahkan ke favorit' : 'Dihapus dari favorit');
    } catch (_) {
      if (mounted) setState(() => _favorit = !baru);
      _pesan('Gagal menyimpan favorit');
    }
  }

  void _bagikan() {
    final teks = 'Coba pesan di ${t.nama} lewat aplikasi Jasa Suruh Nagi (menu Makanan).'
        '${(t.alamat ?? '').isEmpty ? '' : '\nAlamat: ${t.alamat}'}';
    launchUrl(Uri.parse('https://wa.me/?text=${Uri.encodeComponent(teks)}'), mode: LaunchMode.externalApplication);
  }

  /// Tambah menu: langsung bila tanpa varian, atau buka lembar detail.
  Future<void> _tambah(MenuToko m, {bool paksaDetail = false}) async {
    if (!t.buka) {
      _pesan('Toko sedang tutup');
      return;
    }
    if (m.opsi.isEmpty && !paksaDetail) {
      HapticFeedback.selectionClick();
      _keranjang.tambah(m);
      return;
    }
    final h = await bukaDetailMenu(context, m, bisaPesan: t.buka);
    if (h == null) return;
    _keranjang.tambah(m, opsi: h.opsi, jumlah: h.jumlah, catatan: h.catatan);
  }

  Future<void> _keCheckout() async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => CheckoutMakananPage(keranjang: _keranjang, menu: _menu, ambilSendiri: _ambil),
    ));
  }

  /// Gulir ke kategori. Bagian yang jauh belum dibangun Flutter, jadi gulir bertahap sampai ketemu.
  Future<void> _lompat(String kategori) async {
    final k = _kunciKategori[kategori];
    if (k == null) return;
    if (k.currentContext == null) {
      _gulir.jumpTo(0); // kategori di atas yang sudah tergulir lewat
      await Future<void>.delayed(const Duration(milliseconds: 16));
    }
    for (var i = 0; i < 25 && k.currentContext == null; i++) {
      final pos = _gulir.position;
      final ke = (pos.pixels + 500).clamp(0.0, pos.maxScrollExtent);
      if (ke == pos.pixels) break;
      _gulir.jumpTo(ke);
      await Future<void>.delayed(const Duration(milliseconds: 16));
    }
    final c = k.currentContext;
    if (c != null && c.mounted) {
      await Scrollable.ensureVisible(c, duration: const Duration(milliseconds: 350), alignment: .02);
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _cari.text.trim().toLowerCase();
    final menu = q.isEmpty
        ? _menu
        : _menu.where((m) => m.nama.toLowerCase().contains(q) || (m.deskripsi ?? '').toLowerCase().contains(q)).toList();
    final kelompok = <String, List<MenuToko>>{};
    for (final m in menu) {
      (kelompok[m.kategori ?? 'Menu'] ??= []).add(m);
    }
    for (final k in kelompok.keys) {
      _kunciKategori.putIfAbsent(k, GlobalKey.new);
    }
    // 3 menu terlaris (yang benar-benar pernah terjual)
    final urutLaris = [..._menu.where((m) => m.terjual > 0)]..sort((a, b) => b.terjual.compareTo(a.terjual));
    final terlaris = urutLaris.take(3).map((m) => m.id).toSet();
    final untukmu = [
      ..._menu.where((m) => m.rekomendasi && m.tersedia),
      ...urutLaris.where((m) => !m.rekomendasi && m.tersedia),
    ].take(4).toList();

    return Scaffold(
      backgroundColor: Warna.pasir,
      body: CustomScrollView(controller: _gulir, slivers: [
        SliverAppBar(
          pinned: true,
          expandedHeight: 200,
          backgroundColor: merahMakan,
          foregroundColor: Colors.white,
          title: _cariAktif
              ? TextField(
                  controller: _cari,
                  autofocus: true,
                  onChanged: (_) => setState(() {}),
                  style: const TextStyle(color: Colors.white),
                  cursorColor: Colors.white,
                  decoration: const InputDecoration(
                    hintText: 'Cari menu di toko ini…',
                    hintStyle: TextStyle(color: Colors.white70),
                    border: InputBorder.none,
                  ),
                )
              : null,
          actions: [
            IconButton(
              tooltip: 'Cari menu',
              onPressed: () => setState(() {
                _cariAktif = !_cariAktif;
                if (!_cariAktif) _cari.clear();
              }),
              icon: Icon(_cariAktif ? Symbols.close_rounded : Symbols.search_rounded),
            ),
            IconButton(
              tooltip: _favorit ? 'Hapus dari favorit' : 'Tambah ke favorit',
              onPressed: _gantiFavorit,
              icon: Icon(Symbols.favorite_rounded, fill: _favorit ? 1 : 0, color: _favorit ? const Color(0xFFFFD6D6) : Colors.white),
            ),
            IconButton(tooltip: 'Bagikan', onPressed: _bagikan, icon: const Icon(Symbols.share_rounded)),
          ],
          flexibleSpace: FlexibleSpaceBar(
            background: Stack(fit: StackFit.expand, children: [
              t.foto == null
                  ? const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(colors: [Color(0xFFFF7A6B), merahMakan])))
                  : Image.network(t.foto!, fit: BoxFit.cover),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                      begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x55000000), Color(0x22000000)]),
                ),
              ),
            ]),
          ),
        ),
        SliverToBoxAdapter(child: _kartuInfo()),
        if (_memuat)
          const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.only(top: 60), child: Center(child: CircularProgressIndicator())))
        else if (_galat != null)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 40, 24, 0),
              child: Column(children: [
                const Icon(Symbols.wifi_off_rounded, size: 44, color: Warna.redup),
                const SizedBox(height: 8),
                const Text('Menu gagal dimuat', style: TextStyle(fontWeight: FontWeight.w800)),
                Text(_galat!, textAlign: TextAlign.center, style: const TextStyle(color: Warna.redup, fontSize: 12)),
                TextButton(onPressed: _muat, child: const Text('Coba lagi')),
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
        else ...[
          if (kelompok.length > 1 && q.isEmpty)
            SliverPersistentHeader(pinned: true, delegate: _BarKategori(kategori: kelompok.keys.toList(), onPilih: _lompat)),
          if (untukmu.isNotEmpty && q.isEmpty) ...[
            _judul('Untukmu'),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverGrid.count(
                crossAxisCount: 2,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: .74,
                children: [for (final m in untukmu) _kotakMenu(m, terlaris.contains(m.id))],
              ),
            ),
          ],
          if (_ulasan.isNotEmpty && q.isEmpty) ...[
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 20, 6, 6),
                child: Row(children: [
                  const Expanded(
                    child: Text('Apa kata orang-orang', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                  ),
                  TextButton(onPressed: _semuaUlasan, child: const Text('Lihat semua')),
                ]),
              ),
            ),
            SliverToBoxAdapter(
              child: SizedBox(
                height: 118,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [for (final u in _ulasan.where((u) => (u.komentar ?? '').isNotEmpty).take(8)) _kartuUlasan(u)],
                ),
              ),
            ),
          ],
          for (final e in kelompok.entries) ...[
            SliverToBoxAdapter(
              child: Padding(
                key: _kunciKategori[e.key],
                padding: const EdgeInsets.fromLTRB(18, 20, 18, 8),
                child: Text(e.key.toUpperCase(),
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, letterSpacing: .5, color: Warna.teks)),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverList.list(children: [for (final m in e.value) _barisMenu(m, terlaris.contains(m.id))]),
            ),
          ],
          const SliverToBoxAdapter(child: SizedBox(height: 110)),
        ],
      ]),
      bottomNavigationBar: _keranjang.kosong ? null : _barKeranjang(),
    );
  }

  Widget _judul(String s) => SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 10),
          child: Text(s, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        ),
      );

  Widget _kartuInfo() {
    final rating = _ulasan.isEmpty ? t.ratingRata : _ulasan.fold<int>(0, (s, u) => s + u.nilai) / _ulasan.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t.nama, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: Warna.teks)),
          if (t.jenisMasakan.isNotEmpty)
            Text(t.jenisMasakan.map((j) => jenisMasakan[j] ?? j).join(' · '), style: const TextStyle(color: Warna.redup)),
          const SizedBox(height: 8),
          Row(children: [
            InkWell(
              onTap: _ulasan.isEmpty ? null : _semuaUlasan,
              child: BarisRating(nilai: rating == null ? null : (rating * 10).round() / 10, jumlah: t.jumlahUlasan, ukuran: 14),
            ),
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: t.buka ? const Color(0xFFE3F7EE) : merahMuda,
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text(t.buka ? 'Buka' : 'Tutup',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: t.buka ? hijauMakan : merahMakan)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(t.jamBuka ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Warna.redup)),
            ),
            const Icon(Symbols.near_me_rounded, size: 15, color: Warna.laut, fill: 1),
            Text(' ${teksKm(t.jarakM)}', style: const TextStyle(fontWeight: FontWeight.w800)),
          ]),
          if ((t.deskripsi ?? '').isNotEmpty) ...[const SizedBox(height: 8), Text(t.deskripsi!)],
          const SizedBox(height: 12),
          // Diantar / Ambil sendiri
          if (t.bisaAmbil)
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(color: Warna.pasir, borderRadius: BorderRadius.circular(12)),
              child: Row(children: [
                _pilihMetode(false, Symbols.two_wheeler_rounded, 'Diantar', '± ${t.menitAntar} mnt'),
                _pilihMetode(true, Symbols.shopping_bag_rounded, 'Ambil sendiri', 'Tanpa ongkir'),
              ]),
            )
          else
            Row(children: [
              const Icon(Symbols.two_wheeler_rounded, color: Warna.laut, size: 18, fill: 1),
              const SizedBox(width: 6),
              Text('Diantar mitra JSN · ± ${t.menitAntar} mnt', style: const TextStyle(fontWeight: FontWeight.w600)),
            ]),
          if (t.adaPromo) ...[
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 6, children: [
              if (t.diskonPersen > 0) Label('Diskon ${t.diskonPersen}% semua menu', ikon: Symbols.sell_rounded),
              if ((t.promoTeks ?? '').isNotEmpty)
                Label(t.promoTeks!, warna: const Color(0xFFB86E00), latar: Warna.kuningMuda, ikon: Symbols.campaign_rounded),
            ]),
          ],
          if ((t.alamat ?? '').isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(children: [
              const Icon(Symbols.location_on_rounded, size: 16, color: Warna.redup, fill: 1),
              const SizedBox(width: 4),
              Expanded(child: Text(t.alamat!, style: const TextStyle(color: Warna.redup, fontSize: 12.5))),
            ]),
          ],
        ]),
      ),
    );
  }

  Widget _pilihMetode(bool ambil, IconData ikon, String judul, String sub) {
    final pilih = _ambil == ambil;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _ambil = ambil),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
          decoration: BoxDecoration(
            color: pilih ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            boxShadow: pilih ? [const BoxShadow(color: Color(0x14000000), blurRadius: 6)] : null,
          ),
          child: Row(children: [
            Icon(ikon, color: pilih ? hijauMakan : Warna.redup, fill: 1, size: 20),
            const SizedBox(width: 6),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(judul, style: TextStyle(fontWeight: FontWeight.w800, color: pilih ? Warna.teks : Warna.redup)),
                Text(sub, style: const TextStyle(fontSize: 11.5, color: Warna.redup)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _tombolTambah(MenuToko m) {
    final n = _keranjang.jumlahMenu(m.id);
    final bisa = m.tersedia && t.buka;
    if (!m.tersedia) return const Text('Habis', style: TextStyle(color: merahMakan, fontWeight: FontWeight.w800));
    if (n == 0 || m.opsi.isNotEmpty) {
      return Row(mainAxisSize: MainAxisSize.min, children: [
        if (n > 0)
          Container(
            margin: const EdgeInsets.only(right: 6),
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(color: hijauMakan, borderRadius: BorderRadius.circular(99)),
            child: Text('$n', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12)),
          ),
        _bulat(Symbols.add_rounded, bisa ? () => _tambah(m) : null),
      ]);
    }
    return Row(mainAxisSize: MainAxisSize.min, children: [
      _bulat(Symbols.remove_rounded, () => _keranjang.kurangiMenu(m.id), garis: true),
      SizedBox(width: 30, child: Text('$n', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800))),
      _bulat(Symbols.add_rounded, bisa ? () => _tambah(m) : null),
    ]);
  }

  Widget _bulat(IconData ikon, VoidCallback? onTap, {bool garis = false}) => Material(
        color: onTap == null ? Warna.garis : (garis ? Colors.white : hijauMakan),
        shape: CircleBorder(side: BorderSide(color: onTap == null ? Warna.garis : hijauMakan, width: 1.5)),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(5),
            child: Icon(ikon, color: onTap == null ? Warna.redup : (garis ? hijauMakan : Colors.white), size: 20),
          ),
        ),
      );

  Widget _kotakMenu(MenuToko m, bool laris) => GestureDetector(
        onTap: () => _tambah(m, paksaDetail: true),
        child: Container(
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
          clipBehavior: Clip.antiAlias,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Stack(fit: StackFit.expand, children: [
                FotoBulat(m.foto, lebar: double.infinity, tinggi: double.infinity, radius: 0, redup: !m.tersedia),
                if (laris)
                  const Positioned(
                    left: 6,
                    bottom: 6,
                    child: Label('Terlaris', warna: Colors.white, latar: hijauMakan, ikon: Symbols.local_fire_department_rounded),
                  )
                else if (m.rekomendasi)
                  const Positioned(
                    left: 6,
                    bottom: 6,
                    child: Label('Rekomendasi', warna: Colors.white, latar: merahMakan, ikon: Symbols.thumb_up_rounded),
                  ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(m.nama, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, height: 1.2)),
                const SizedBox(height: 4),
                Row(children: [
                  Expanded(child: TeksHarga(harga: m.harga, coret: m.hargaCoret, ukuran: 14)),
                  _tombolTambah(m),
                ]),
              ]),
            ),
          ]),
        ),
      );

  Widget _barisMenu(MenuToko m, bool laris) {
    final n = _keranjang.jumlahMenu(m.id);
    return GestureDetector(
      onTap: () => _tambah(m, paksaDetail: true),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: n > 0 ? Border.all(color: hijauMakan, width: 1.5) : null,
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (laris || m.rekomendasi)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: laris
                      ? const Label('Terlaris', warna: hijauMakan, latar: Color(0xFFE3F7EE), ikon: Symbols.local_fire_department_rounded)
                      : const Label('Rekomendasi', ikon: Symbols.thumb_up_rounded),
                ),
              Text(m.nama, maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: m.tersedia ? Warna.teks : Warna.redup)),
              if ((m.deskripsi ?? '').isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(m.deskripsi!, maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5, color: Warna.redup, height: 1.3)),
                ),
              if (m.opsi.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text('Bisa pilih: ${m.opsi.map((g) => g.nama).join(', ')}',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: Warna.laut)),
                ),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: TeksHarga(harga: m.harga, coret: m.hargaCoret)),
                _tombolTambah(m),
              ]),
            ]),
          ),
          const SizedBox(width: 12),
          FotoBulat(m.foto, lebar: 92, tinggi: 92, redup: !m.tersedia),
        ]),
      ),
    );
  }

  Widget _kartuUlasan(UlasanToko u) => Container(
        width: 240,
        margin: const EdgeInsets.symmetric(horizontal: 4),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(u.komentar ?? '', maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(height: 1.3)),
          const Spacer(),
          Row(children: [
            for (var i = 0; i < 5; i++)
              Icon(Symbols.star_rounded, size: 14, color: i < u.nilai ? Warna.kuning : Warna.garis, fill: 1),
            const SizedBox(width: 6),
            Expanded(
              child: Text(u.nama, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Warna.redup, fontSize: 12)),
            ),
          ]),
        ]),
      );

  void _semuaUlasan() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: .8,
        builder: (_, ctl) => ListView(controller: ctl, padding: const EdgeInsets.fromLTRB(18, 0, 18, 24), children: [
          Text('Ulasan ${t.nama}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          BarisRating(nilai: t.ratingRata, jumlah: t.jumlahUlasan, ukuran: 15),
          const SizedBox(height: 12),
          for (final u in _ulasan) ...[
            Row(children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: merahMuda,
                child: Text(u.nama.characters.first.toUpperCase(),
                    style: const TextStyle(color: merahMakan, fontWeight: FontWeight.w800)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(u.nama, style: const TextStyle(fontWeight: FontWeight.w700)),
                  Row(children: [
                    for (var i = 0; i < 5; i++)
                      Icon(Symbols.star_rounded, size: 14, color: i < u.nilai ? Warna.kuning : Warna.garis, fill: 1),
                    const SizedBox(width: 6),
                    Text('${u.dibuat.day}/${u.dibuat.month}/${u.dibuat.year}',
                        style: const TextStyle(color: Warna.redup, fontSize: 11.5)),
                  ]),
                ]),
              ),
            ]),
            if ((u.komentar ?? '').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(u.komentar!)),
            if ((u.item ?? '').isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('Memesan: ${u.item}', style: const TextStyle(color: Warna.redup, fontSize: 12)),
              ),
            if ((u.balasan ?? '').isNotEmpty)
              Container(
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: Warna.pasir, borderRadius: BorderRadius.circular(10)),
                child: Text('Balasan toko: ${u.balasan}', style: const TextStyle(fontSize: 13)),
              ),
            const Divider(height: 26),
          ],
        ]),
      ),
    );
  }

  Widget _barKeranjang() => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Material(
            color: hijauMakan,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: _keCheckout,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Row(children: [
                  const Icon(Symbols.shopping_basket_rounded, color: Colors.white, fill: 1),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text('${_keranjang.totalItem} pesanan · ${_ambil ? 'Ambil sendiri' : 'Diantar'}',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                  ),
                  Text(rupiah(_keranjang.totalHarga),
                      style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
                  const Icon(Symbols.chevron_right_rounded, color: Colors.white),
                ]),
              ),
            ),
          ),
        ),
      );
}

/// Baris kategori yang menempel di atas saat digulir.
class _BarKategori extends SliverPersistentHeaderDelegate {
  final List<String> kategori;
  final void Function(String) onPilih;
  _BarKategori({required this.kategori, required this.onPilih});

  @override
  double get minExtent => 52;
  @override
  double get maxExtent => 52;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) => Container(
        color: Warna.pasir,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          children: [
            for (final k in kategori)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ActionChip(
                  label: Text(k),
                  backgroundColor: Colors.white,
                  side: const BorderSide(color: Warna.garis),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(99)),
                  labelStyle: const TextStyle(fontWeight: FontWeight.w700),
                  onPressed: () => onPilih(k),
                ),
              ),
          ],
        ),
      );

  @override
  bool shouldRebuild(_BarKategori old) => old.kategori.join() != kategori.join();
}
