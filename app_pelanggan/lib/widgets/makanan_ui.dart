import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../config.dart';
import '../services/api.dart';
import '../theme.dart';
import '../util.dart';

const merahMakan = Color(0xFFD64545);
const merahMuda = Color(0xFFFBE7E7);
const hijauMakan = Color(0xFF0F9A5E);

/// Ikon & warna untuk setiap jenis masakan.
const ikonMasakan = <String, (IconData, Color)>{
  'ayam': (Symbols.egg_alt_rounded, Color(0xFFF08C2E)),
  'ikan': (Symbols.set_meal_rounded, Color(0xFF1E9BD6)),
  'nusantara': (Symbols.rice_bowl_rounded, Color(0xFFB5651D)),
  'bakso': (Symbols.ramen_dining_rounded, Color(0xFFD64545)),
  'mie': (Symbols.dinner_dining_rounded, Color(0xFFE0A100)),
  'sate': (Symbols.kebab_dining_rounded, Color(0xFF9C3D2E)),
  'cepat_saji': (Symbols.lunch_dining_rounded, Color(0xFFEF6C00)),
  'jajanan': (Symbols.bakery_dining_rounded, Color(0xFFC2185B)),
  'kopi': (Symbols.local_cafe_rounded, Color(0xFF6D4C41)),
  'sayur': (Symbols.eco_rounded, Color(0xFF2E7D32)),
};

Future<LatLng> posisiSaya() async {
  try {
    if (!await Geolocator.isLocationServiceEnabled()) throw Exception();
    var izin = await Geolocator.checkPermission();
    if (izin == LocationPermission.denied) izin = await Geolocator.requestPermission();
    if (izin == LocationPermission.denied || izin == LocationPermission.deniedForever) throw Exception();
    final p = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high));
    return LatLng(p.latitude, p.longitude);
  } catch (_) {
    return const LatLng(AppConfig.awalLat, AppConfig.awalLng);
  }
}

String teksKm(double meter) => meter < 1000 ? '${meter.round()} m' : '${(meter / 1000).toStringAsFixed(1)} km';

/// ★ 4.7 (25)
class BarisRating extends StatelessWidget {
  final double? nilai;
  final int jumlah;
  final double ukuran;
  const BarisRating({super.key, required this.nilai, required this.jumlah, this.ukuran = 13});

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Symbols.star_rounded, size: ukuran + 3, color: Warna.kuning, fill: 1),
        const SizedBox(width: 2),
        Text(nilai == null ? 'Baru' : nilai!.toStringAsFixed(1),
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: ukuran, color: Warna.teks)),
        if (jumlah > 0) Text(' ($jumlah)', style: TextStyle(fontSize: ukuran - 1, color: Warna.redup)),
      ]);
}

/// Harga + harga coret.
class TeksHarga extends StatelessWidget {
  final int harga;
  final int? coret;
  final double ukuran;
  const TeksHarga({super.key, required this.harga, this.coret, this.ukuran = 15});

  @override
  Widget build(BuildContext context) => Wrap(crossAxisAlignment: WrapCrossAlignment.end, spacing: 6, children: [
        Text(rupiah(harga), style: TextStyle(fontWeight: FontWeight.w800, color: Warna.navy, fontSize: ukuran)),
        if (coret != null && coret! > harga)
          Text(rupiah(coret),
              style: TextStyle(
                  fontSize: ukuran - 3, color: Warna.redup, decoration: TextDecoration.lineThrough, decorationColor: Warna.redup)),
      ]);
}

/// Label kecil berwarna.
class Label extends StatelessWidget {
  final String teks;
  final Color warna;
  final Color latar;
  final IconData? ikon;
  const Label(this.teks, {super.key, this.warna = merahMakan, this.latar = merahMuda, this.ikon});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(color: latar, borderRadius: BorderRadius.circular(6)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (ikon != null) ...[Icon(ikon, size: 12, color: warna, fill: 1), const SizedBox(width: 3)],
          Text(teks, style: TextStyle(color: warna, fontSize: 11, fontWeight: FontWeight.w800)),
        ]),
      );
}

/// Foto menu/toko dengan cadangan ikon.
class FotoBulat extends StatelessWidget {
  final String? url;
  final double lebar, tinggi;
  final double radius;
  final bool redup;
  final IconData ikon;
  const FotoBulat(this.url,
      {super.key, required this.lebar, required this.tinggi, this.radius = 14, this.redup = false, this.ikon = Symbols.restaurant_rounded});

  @override
  Widget build(BuildContext context) {
    Widget isi = url == null
        ? Container(color: merahMuda, child: Icon(ikon, color: merahMakan))
        : Image.network(url!, fit: BoxFit.cover,
            errorBuilder: (_, _, _) => Container(color: merahMuda, child: Icon(ikon, color: merahMakan)));
    if (redup) isi = ColorFiltered(colorFilter: const ColorFilter.mode(Colors.grey, BlendMode.saturation), child: isi);
    return ClipRRect(borderRadius: BorderRadius.circular(radius), child: SizedBox(width: lebar, height: tinggi, child: isi));
  }
}

/// Lembar detail menu: foto besar, deskripsi, varian, catatan, jumlah.
/// Mengembalikan pilihan pengguna atau null bila ditutup.
Future<({List<({String grup, String nama, int harga})> opsi, int jumlah, String? catatan})?> bukaDetailMenu(
  BuildContext context,
  MenuToko m, {
  required bool bisaPesan,
}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (c) => _DetailMenu(menu: m, bisaPesan: bisaPesan),
  );
}

class _DetailMenu extends StatefulWidget {
  final MenuToko menu;
  final bool bisaPesan;
  const _DetailMenu({required this.menu, required this.bisaPesan});

  @override
  State<_DetailMenu> createState() => _DetailMenuState();
}

class _DetailMenuState extends State<_DetailMenu> {
  final Map<String, Set<String>> _pilih = {};
  final _catatan = TextEditingController();
  int _jumlah = 1;

  MenuToko get m => widget.menu;

  @override
  void initState() {
    super.initState();
    for (final g in m.opsi) {
      _pilih[g.nama] = {};
      // pilihan pertama otomatis untuk grup wajib pilih-satu
      if (g.wajib && g.maks == 1 && g.pilihan.isNotEmpty) _pilih[g.nama]!.add(g.pilihan.first.nama);
    }
  }

  @override
  void dispose() {
    _catatan.dispose();
    super.dispose();
  }

  List<({String grup, String nama, int harga})> get _terpilih => [
        for (final g in m.opsi)
          for (final p in g.pilihan)
            if (_pilih[g.nama]!.contains(p.nama)) (grup: g.nama, nama: p.nama, harga: p.harga),
      ];

  String? get _kurang {
    for (final g in m.opsi) {
      if (g.wajib && _pilih[g.nama]!.isEmpty) return g.nama;
    }
    return null;
  }

  int get _total => (m.harga + _terpilih.fold<int>(0, (s, o) => s + o.harga)) * _jumlah;

  @override
  Widget build(BuildContext context) {
    final bawah = MediaQuery.viewInsetsOf(context).bottom;
    final kurang = _kurang;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: m.opsi.isEmpty ? .72 : .9,
      maxChildSize: .95,
      minChildSize: .5,
      builder: (_, ctl) => Column(children: [
        Expanded(
          child: ListView(controller: ctl, padding: EdgeInsets.zero, children: [
            Stack(children: [
              ClipRRect(
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                child: AspectRatio(
                  aspectRatio: 16 / 10,
                  child: m.foto == null
                      ? Container(color: merahMuda, child: const Icon(Symbols.restaurant_rounded, size: 60, color: merahMakan))
                      : Image.network(m.foto!, fit: BoxFit.cover),
                ),
              ),
              Positioned(
                left: 10,
                top: 10,
                child: Material(
                  color: Colors.white,
                  shape: const CircleBorder(),
                  child: IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Symbols.close_rounded),
                  ),
                ),
              ),
            ]),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 4),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: Text(m.nama, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Warna.teks)),
                  ),
                  const SizedBox(width: 10),
                  TeksHarga(harga: m.harga, coret: m.hargaCoret, ukuran: 18),
                ]),
                if (m.terjual > 0 || m.rekomendasi) ...[
                  const SizedBox(height: 6),
                  Wrap(spacing: 6, children: [
                    if (m.rekomendasi) const Label('Rekomendasi', ikon: Symbols.thumb_up_rounded),
                    if (m.terjual > 0)
                      Label('${m.terjual}+ terjual', warna: Warna.laut, latar: Warna.lautMuda, ikon: Symbols.local_fire_department_rounded),
                  ]),
                ],
                if ((m.deskripsi ?? '').isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(m.deskripsi!, style: const TextStyle(color: Warna.redup, height: 1.4)),
                ],
                if (m.stok != null && m.stok! <= 5 && m.tersedia)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text('Tinggal ${m.stok} porsi', style: const TextStyle(color: merahMakan, fontWeight: FontWeight.w700)),
                  ),
              ]),
            ),
            for (final g in m.opsi) _grup(g),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Row(children: [
                  Text('Catatan untuk restoran', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                  SizedBox(width: 6),
                  Text('Tidak wajib', style: TextStyle(color: Warna.redup, fontSize: 12)),
                ]),
                const SizedBox(height: 8),
                TextField(
                  controller: _catatan,
                  maxLength: 120,
                  decoration: InputDecoration(
                    hintText: 'Contoh: sambal dipisah, tanpa bawang',
                    filled: true,
                    fillColor: Warna.pasir,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                  ),
                ),
              ]),
            ),
            const SizedBox(height: 12),
          ]),
        ),
        Container(
          padding: EdgeInsets.fromLTRB(16, 10, 16, 12 + bawah),
          decoration: const BoxDecoration(
            color: Colors.white,
            boxShadow: [BoxShadow(color: Color(0x14000000), blurRadius: 12, offset: Offset(0, -3))],
          ),
          child: Row(children: [
            _tombolBulat(Symbols.remove_rounded, _jumlah > 1 ? () => setState(() => _jumlah--) : null),
            SizedBox(
              width: 40,
              child: Text('$_jumlah', textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            ),
            _tombolBulat(Symbols.add_rounded, _jumlah < 50 ? () => setState(() => _jumlah++) : null),
            const SizedBox(width: 14),
            Expanded(
              child: FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 50),
                  backgroundColor: hijauMakan,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: !widget.bisaPesan || !m.tersedia || kurang != null
                    ? null
                    : () {
                        HapticFeedback.selectionClick();
                        Navigator.pop(context, (opsi: _terpilih, jumlah: _jumlah, catatan: _catatan.text.trim()));
                      },
                child: Text(
                  !m.tersedia
                      ? 'Habis'
                      : !widget.bisaPesan
                          ? 'Toko tutup'
                          : kurang != null
                              ? 'Pilih $kurang dulu'
                              : 'Tambah · ${rupiah(_total)}',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
              ),
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _grup(GrupOpsi g) {
    final satu = g.maks == 1;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(g.nama, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
          Label(g.wajib ? 'Wajib' : (satu ? 'Opsional' : 'Pilih maks. ${g.maks}'),
              warna: g.wajib ? merahMakan : Warna.redup, latar: g.wajib ? merahMuda : Warna.pasir),
        ]),
        if (g.wajib) Text(satu ? 'Pilih 1' : 'Pilih 1–${g.maks}', style: const TextStyle(color: Warna.redup, fontSize: 12)),
        const SizedBox(height: 4),
        for (final p in g.pilihan)
          InkWell(
            onTap: () => setState(() {
              final s = _pilih[g.nama]!;
              if (satu) {
                if (s.contains(p.nama) && !g.wajib) {
                  s.clear();
                } else {
                  s
                    ..clear()
                    ..add(p.nama);
                }
              } else if (s.contains(p.nama)) {
                s.remove(p.nama);
              } else if (s.length < g.maks) {
                s.add(p.nama);
              } else {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Maksimal ${g.maks} pilihan')));
              }
            }),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(children: [
                Expanded(child: Text(p.nama, style: const TextStyle(fontSize: 15))),
                Text(p.harga == 0 ? 'Gratis' : '+${rupiah(p.harga)}', style: const TextStyle(color: Warna.redup)),
                const SizedBox(width: 8),
                Icon(
                  _pilih[g.nama]!.contains(p.nama)
                      ? (satu ? Symbols.radio_button_checked_rounded : Symbols.check_box_rounded)
                      : (satu ? Symbols.radio_button_unchecked_rounded : Symbols.check_box_outline_blank_rounded),
                  color: _pilih[g.nama]!.contains(p.nama) ? hijauMakan : Warna.redup,
                  fill: _pilih[g.nama]!.contains(p.nama) ? 1 : 0,
                ),
              ]),
            ),
          ),
        const Divider(height: 16, color: Warna.garis),
      ]),
    );
  }

  Widget _tombolBulat(IconData ikon, VoidCallback? onTap) => Material(
        color: onTap == null ? Warna.garis : Colors.white,
        shape: CircleBorder(side: BorderSide(color: onTap == null ? Warna.garis : hijauMakan)),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Icon(ikon, color: onTap == null ? Warna.redup : hijauMakan, size: 20),
          ),
        ),
      );
}
