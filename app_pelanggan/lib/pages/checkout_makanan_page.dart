import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../services/api.dart';
import '../services/keranjang.dart';
import '../services/rute.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/makanan_ui.dart';
import '../widgets/peta_jsn.dart';
import 'status_page.dart';

/// Periksa pesanan makanan: ringkasan, saran pelengkap, diantar / ambil sendiri, alat makan, pembayaran.
class CheckoutMakananPage extends StatefulWidget {
  final Keranjang keranjang;
  final List<MenuToko> menu;
  final bool ambilSendiri;
  const CheckoutMakananPage({super.key, required this.keranjang, required this.menu, this.ambilSendiri = false});

  @override
  State<CheckoutMakananPage> createState() => _CheckoutMakananPageState();
}

class _CheckoutMakananPageState extends State<CheckoutMakananPage> {
  final _peta = MapController();
  final _patokan = TextEditingController();
  final _catatanToko = TextEditingController();
  LatLng _tujuan = const LatLng(AppConfig.awalLat, AppConfig.awalLng);
  PerkiraanTarif? _ongkir;
  bool _hitung = true;
  bool _kirim = false;
  Timer? _tunda;
  late bool _ambil = widget.ambilSendiri && widget.keranjang.toko.bisaAmbil;
  bool _alatMakan = false;
  String _jikaHabis = 'hubungi';

  Keranjang get k => widget.keranjang;
  Toko get t => k.toko;

  @override
  void initState() {
    super.initState();
    k.addListener(_berubah);
    posisiSaya().then((p) {
      if (!mounted) return;
      setState(() => _tujuan = p);
      try {
        _peta.move(p, 16);
      } catch (_) {}
      _hitungOngkir();
    });
  }

  void _berubah() {
    if (!mounted) return;
    if (k.kosong) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {});
  }

  @override
  void dispose() {
    k.removeListener(_berubah);
    _tunda?.cancel();
    _patokan.dispose();
    _catatanToko.dispose();
    super.dispose();
  }

  Future<void> _hitungOngkir() async {
    setState(() => _hitung = true);
    try {
      final r = await Api.hitungTarif('makan', t.lokasi, _tujuan);
      if (mounted) setState(() => _ongkir = r);
    } catch (_) {
    } finally {
      if (mounted) setState(() => _hitung = false);
    }
  }

  Future<void> _pesan() async {
    setState(() => _kirim = true);
    try {
      final id = await Api.pesanMakanan(
        tokoId: t.id,
        items: [
          for (final b in k.baris)
            (
              menuId: b.menu.id,
              jumlah: b.jumlah,
              catatan: b.catatan,
              opsi: [for (final o in b.opsi) (grup: o.grup, nama: o.nama)],
            ),
        ],
        tujuan: _ambil ? null : _tujuan,
        alamatTujuan: _ambil ? null : _patokan.text.trim(),
        catatanAlamat: _ambil ? null : _patokan.text.trim(),
        catatan: _catatanToko.text.trim(),
        metode: _ambil ? 'ambil' : 'antar',
        alatMakan: _alatMakan,
        jikaHabis: _jikaHabis,
      );
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      final nav = Navigator.of(context);
      nav.popUntil((r) => r.isFirst);
      nav.push(MaterialPageRoute(builder: (_) => StatusPage(orderId: id)));
    } on PostgrestException catch (e) {
      _galat(e.message);
    } catch (e) {
      _galat('$e');
    } finally {
      if (mounted) setState(() => _kirim = false);
    }
  }

  void _galat(String s) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Pesanan gagal: $s')));
  }

  /// Saran pelengkap: minuman / tambahan / terlaris yang belum ada di keranjang.
  List<MenuToko> get _saran {
    final ada = k.baris.map((b) => b.menu.id).toSet();
    bool pelengkap(MenuToko m) {
      final kat = (m.kategori ?? '').toLowerCase();
      return kat.contains('minum') || kat.contains('pelengkap') || kat.contains('tambah') || kat.contains('snack') ||
          kat.contains('camilan') || kat.contains('jajan');
    }

    final calon = widget.menu.where((m) => m.tersedia && !ada.contains(m.id)).toList()
      ..sort((a, b) {
        final p = (pelengkap(b) ? 1 : 0) - (pelengkap(a) ? 1 : 0);
        return p != 0 ? p : b.terjual.compareTo(a.terjual);
      });
    return calon.take(8).toList();
  }

  Future<void> _ubahCatatan(BarisKeranjang b) async {
    final c = TextEditingController(text: b.catatan ?? '');
    final hasil = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(ctx).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Catatan untuk ${b.menu.nama}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          TextField(
            controller: c,
            autofocus: true,
            maxLength: 120,
            decoration: const InputDecoration(hintText: 'mis. tidak pedas, sambal dipisah'),
          ),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Simpan catatan')),
        ]),
      ),
    );
    if (hasil != null) k.ubahCatatan(b, hasil);
  }

  @override
  Widget build(BuildContext context) {
    final ongkir = _ambil ? 0 : _ongkir?.tarif;
    final total = k.totalHarga + (ongkir ?? 0);
    final saran = _saran;
    return Scaffold(
      backgroundColor: Warna.pasir,
      appBar: AppBar(
        backgroundColor: Colors.white,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t.nama, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          Text('Jaraknya ${teksKm(t.jarakM)} dari Anda', style: const TextStyle(fontSize: 12, color: Warna.redup)),
        ]),
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
        // ---------- Metode ----------
        if (t.bisaAmbil) ...[
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
            child: Row(children: [
              _metode(false, Symbols.two_wheeler_rounded, 'Diantar', _hitung ? '…' : '${rupiah(_ongkir?.tarif)} · ± ${t.menitAntar} mnt'),
              _metode(true, Symbols.shopping_bag_rounded, 'Ambil sendiri', 'Gratis · siap ± 15 mnt'),
            ]),
          ),
          const SizedBox(height: 12),
        ],

        // ---------- Ringkasan ----------
        _kartu(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Expanded(child: Text('Ringkasan pesanan', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Tambah pesanan')),
          ]),
          for (final b in k.baris) ...[
            const Divider(height: 18, color: Warna.garis),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              FotoBulat(b.menu.foto, lebar: 52, tinggi: 52, radius: 10),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(b.menu.nama, style: const TextStyle(fontWeight: FontWeight.w700)),
                  if (b.opsi.isNotEmpty) Text(b.teksOpsi, style: const TextStyle(fontSize: 12.5, color: Warna.redup)),
                  GestureDetector(
                    onTap: () => _ubahCatatan(b),
                    child: Text(
                      b.catatan == null ? '+ Catatan' : 'Catatan: ${b.catatan}',
                      style: const TextStyle(fontSize: 12.5, color: Warna.laut, fontWeight: FontWeight.w700),
                    ),
                  ),
                ]),
              ),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(rupiah(b.subtotal), style: const TextStyle(fontWeight: FontWeight.w800)),
                if (b.hematSatuan > 0)
                  Text(rupiah((b.hematSatuan + b.hargaSatuan) * b.jumlah),
                      style: const TextStyle(fontSize: 11.5, color: Warna.redup, decoration: TextDecoration.lineThrough)),
                const SizedBox(height: 6),
                Row(mainAxisSize: MainAxisSize.min, children: [
                  _bulat(b.jumlah == 1 ? Symbols.delete_rounded : Symbols.remove_rounded, () => k.ubah(b, -1)),
                  SizedBox(width: 28, child: Text('${b.jumlah}', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800))),
                  _bulat(Symbols.add_rounded, () => k.ubah(b, 1)),
                ]),
              ]),
            ]),
          ],
        ])),

        // ---------- Saran ----------
        if (saran.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 18, 4, 8),
            child: Text('Orang lain juga memesan', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          ),
          SizedBox(
            height: 160,
            child: ListView(scrollDirection: Axis.horizontal, children: [for (final m in saran) _kartuSaran(m)]),
          ),
        ],
        const SizedBox(height: 14),

        // ---------- Tujuan / lokasi ambil ----------
        if (_ambil) _kartuAmbil() else ..._bagianAntar(),
        const SizedBox(height: 12),

        // ---------- Lainnya ----------
        _kartu(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          InkWell(
            onTap: () => setState(() => _alatMakan = !_alatMakan),
            child: Row(children: [
              const Icon(Symbols.restaurant_rounded, color: Warna.laut),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Minta alat makan', style: TextStyle(fontWeight: FontWeight.w700)),
                  Text('Sendok, garpu, sedotan. Kurangi sampah plastik bila tidak perlu.',
                      style: TextStyle(fontSize: 12, color: Warna.redup)),
                ]),
              ),
              Checkbox(value: _alatMakan, activeColor: hijauMakan, onChanged: (v) => setState(() => _alatMakan = v ?? false)),
            ]),
          ),
          const Divider(height: 22, color: Warna.garis),
          const Text('Jika ada menu yang habis', style: TextStyle(fontWeight: FontWeight.w700)),
          for (final (nilai, teks) in const [
            ('hubungi', 'Hubungi saya untuk penggantinya'),
            ('batalkan', 'Batalkan menu yang habis saja'),
          ])
            InkWell(
              onTap: () => setState(() => _jikaHabis = nilai),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(children: [
                  Icon(
                    _jikaHabis == nilai ? Symbols.radio_button_checked_rounded : Symbols.radio_button_unchecked_rounded,
                    color: _jikaHabis == nilai ? hijauMakan : Warna.redup,
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Text(teks)),
                ]),
              ),
            ),
          const Divider(height: 14, color: Warna.garis),
          TextField(
            controller: _catatanToko,
            maxLength: 200,
            decoration: const InputDecoration(
              prefixIcon: Icon(Symbols.sticky_note_2_rounded, color: Warna.laut),
              hintText: 'Catatan untuk toko (boleh kosong)',
              border: InputBorder.none,
              counterText: '',
            ),
          ),
        ])),
        const SizedBox(height: 12),

        // ---------- Pembayaran ----------
        _kartu(Column(children: [
          _baris('Harga makanan', rupiah(k.totalHarga)),
          if (k.totalHemat > 0) _baris('Hemat dari promo', '-${rupiah(k.totalHemat)}', warna: hijauMakan),
          _baris(
            _ambil ? 'Ongkos kirim (ambil sendiri)' : 'Ongkos kirim${_ongkir == null ? '' : ' (${teksJarak(_ongkir!.jarakKm)})'}',
            _ambil ? 'Gratis' : (_hitung ? 'menghitung…' : rupiah(ongkir)),
          ),
          const Divider(height: 20, color: Warna.garis),
          Row(children: [
            const Expanded(child: Text('Total bayar tunai', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
            Text(rupiah(total), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 22, color: Warna.navy)),
          ]),
          const SizedBox(height: 6),
          Row(children: [
            const Icon(Symbols.payments_rounded, size: 16, color: Warna.redup, fill: 1),
            const SizedBox(width: 6),
            Expanded(
              child: Text(_ambil ? 'Bayar tunai di kasir saat mengambil pesanan.' : 'Bayar tunai ke mitra saat pesanan tiba.',
                  style: const TextStyle(fontSize: 12, color: Warna.redup)),
            ),
          ]),
        ])),
      ]),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          decoration: const BoxDecoration(
            color: Colors.white,
            boxShadow: [BoxShadow(color: Color(0x14000000), blurRadius: 12, offset: Offset(0, -3))],
          ),
          child: Row(children: [
            Expanded(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Total Harga', style: TextStyle(color: Warna.redup, fontSize: 12)),
                Text(rupiah(total), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 19)),
              ]),
            ),
            SizedBox(
              width: 190,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 52),
                  backgroundColor: hijauMakan,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: (_kirim || (!_ambil && _hitung) || !t.buka) ? null : _pesan,
                child: _kirim
                    ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                    : Text(!t.buka ? 'Toko tutup' : (_ambil ? 'Pesan · Ambil' : 'Pesan · Antar'),
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _kartu(Widget child) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
        child: child,
      );

  Widget _metode(bool ambil, IconData ikon, String judul, String sub) {
    final pilih = _ambil == ambil;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _ambil = ambil),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: pilih ? const Color(0xFFE3F7EE) : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: pilih ? hijauMakan : Colors.transparent),
          ),
          child: Row(children: [
            Icon(ikon, color: pilih ? hijauMakan : Warna.redup, fill: 1),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(judul, style: TextStyle(fontWeight: FontWeight.w800, color: pilih ? Warna.teks : Warna.redup)),
                Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: Warna.redup)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  List<Widget> _bagianAntar() => [
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 0, 4, 8),
          child: Text('Antar ke mana?', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        ),
        ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: SizedBox(
            height: 200,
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
                    markerPin(t.lokasi, warna: merahMakan, ikon: Symbols.storefront_rounded, label: 'Toko'),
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
              Positioned(
                right: 8,
                bottom: 8,
                child: Material(
                  color: Colors.white,
                  shape: const CircleBorder(),
                  elevation: 2,
                  child: IconButton(
                    tooltip: 'Lokasi saya',
                    onPressed: () async {
                      final p = await posisiSaya();
                      _tujuan = p;
                      try {
                        _peta.move(p, 16);
                      } catch (_) {}
                      _hitungOngkir();
                    },
                    icon: const Icon(Symbols.my_location_rounded, color: Warna.laut),
                  ),
                ),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _patokan,
          maxLength: 120,
          decoration: InputDecoration(
            prefixIcon: const Icon(Symbols.signpost_rounded, color: Warna.laut),
            hintText: 'Catatan alamat, mis. rumah pagar hijau depan kios',
            counterText: '',
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
          ),
        ),
      ];

  Widget _kartuAmbil() => _kartu(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Ambil di toko', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        const SizedBox(height: 8),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Symbols.storefront_rounded, color: merahMakan, fill: 1),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t.nama, style: const TextStyle(fontWeight: FontWeight.w700)),
              Text((t.alamat ?? '').isEmpty ? 'Lihat lokasi di peta' : t.alamat!,
                  style: const TextStyle(color: Warna.redup, fontSize: 12.5)),
              Text('${teksKm(t.jarakM)} dari Anda', style: const TextStyle(color: Warna.redup, fontSize: 12.5)),
            ]),
          ),
          TextButton.icon(
            style: TextButton.styleFrom(minimumSize: const Size(0, 36)),
            onPressed: () => launchUrl(
              Uri.parse('https://www.google.com/maps/dir/?api=1&destination=${t.lokasi.latitude},${t.lokasi.longitude}'),
              mode: LaunchMode.externalApplication,
            ),
            icon: const Icon(Symbols.directions_rounded, size: 18),
            label: const Text('Rute'),
          ),
        ]),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: Warna.kuningMuda, borderRadius: BorderRadius.circular(10)),
          child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Symbols.info_rounded, color: Color(0xFF8A6200), size: 18, fill: 1),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Datang setelah toko menandai pesanan "siap". Tunjukkan kode pengambilan 4 digit di aplikasi ke kasir.',
                style: TextStyle(color: Color(0xFF8A6200), fontSize: 12.5),
              ),
            ),
          ]),
        ),
      ]));

  Widget _kartuSaran(MenuToko m) => Container(
        width: 116,
        margin: const EdgeInsets.only(right: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Stack(children: [
            FotoBulat(m.foto, lebar: 116, tinggi: 90, radius: 12),
            Positioned(
              right: 4,
              bottom: 4,
              child: Material(
                color: hijauMakan,
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () async {
                    if (m.opsi.isEmpty) {
                      HapticFeedback.selectionClick();
                      k.tambah(m);
                    } else {
                      final h = await bukaDetailMenu(context, m, bisaPesan: t.buka);
                      if (h != null) k.tambah(m, opsi: h.opsi, jumlah: h.jumlah, catatan: h.catatan);
                    }
                  },
                  child: const Padding(padding: EdgeInsets.all(5), child: Icon(Symbols.add_rounded, color: Colors.white, size: 20)),
                ),
              ),
            ),
          ]),
          const SizedBox(height: 4),
          Text(m.nama, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
          TeksHarga(harga: m.harga, coret: m.hargaCoret, ukuran: 12.5),
        ]),
      );

  Widget _bulat(IconData ikon, VoidCallback onTap) => Material(
        color: Colors.white,
        shape: const CircleBorder(side: BorderSide(color: hijauMakan)),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Padding(padding: const EdgeInsets.all(4), child: Icon(ikon, color: hijauMakan, size: 18)),
        ),
      );

  Widget _baris(String kiri, String kanan, {Color? warna}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Expanded(child: Text(kiri, style: const TextStyle(color: Warna.redup))),
          Text(kanan, style: TextStyle(fontWeight: FontWeight.w700, color: warna)),
        ]),
      );
}
