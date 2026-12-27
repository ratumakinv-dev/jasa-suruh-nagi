import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../services/api.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/jsn_ui.dart';

/// Promo toko, jenis masakan, dan layanan ambil sendiri.
class PromoPage extends StatefulWidget {
  final Toko toko;
  const PromoPage({super.key, required this.toko});

  @override
  State<PromoPage> createState() => _PromoPageState();
}

class _PromoPageState extends State<PromoPage> {
  late double _diskon = widget.toko.diskonPersen.toDouble();
  late final _teks = TextEditingController(text: widget.toko.promoTeks ?? '');
  late final Set<String> _jenis = {...widget.toko.jenisMasakan};
  late bool _ambil = widget.toko.bisaAmbil;
  bool _simpan = false;

  @override
  void dispose() {
    _teks.dispose();
    super.dispose();
  }

  Future<void> _simpanPromo() async {
    setState(() => _simpan = true);
    try {
      await Api.simpanPromo(
        widget.toko.id,
        diskonPersen: _diskon.round(),
        promoTeks: _teks.text,
        jenis: _jenis.toList(),
        bisaAmbil: _ambil,
      );
      HapticFeedback.mediumImpact();
      if (mounted) Navigator.pop(context, true);
    } on PostgrestException catch (e) {
      _pesan('Gagal menyimpan: ${e.message}');
    } catch (e) {
      _pesan('Gagal menyimpan: $e');
    } finally {
      if (mounted) setState(() => _simpan = false);
    }
  }

  void _pesan(String s) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));
  }

  @override
  Widget build(BuildContext context) {
    final d = _diskon.round();
    return Scaffold(
      backgroundColor: Warna.pasir,
      appBar: AppBar(backgroundColor: Colors.white, title: const Text('Promo & Tampilan Toko')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Kartu(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Row(children: [
              Icon(Symbols.sell_rounded, color: Warna.tenun, fill: 1),
              SizedBox(width: 8),
              Text('Diskon semua menu', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            ]),
            const SizedBox(height: 4),
            const Text('Harga jual semua menu otomatis dipotong. Harga normal tampil dicoret di aplikasi pelanggan.',
                style: TextStyle(color: Warna.redup, fontSize: 12.5)),
            Row(children: [
              Expanded(
                child: Slider(
                  value: _diskon,
                  min: 0,
                  max: 50,
                  divisions: 10,
                  label: '$d%',
                  onChanged: (v) => setState(() => _diskon = v),
                ),
              ),
              SizedBox(
                width: 64,
                child: Text(d == 0 ? 'Tidak ada' : '$d%',
                    textAlign: TextAlign.end, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: d == 0 ? Warna.redup : Warna.tenun)),
              ),
            ]),
            if (d > 0)
              Text('Contoh: menu Rp20.000 dijual ${rupiah((20000 * (100 - d) / 100).round())}.',
                  style: const TextStyle(fontSize: 12.5, color: Warna.redup)),
            const SizedBox(height: 12),
            TextField(
              controller: _teks,
              maxLength: 60,
              decoration: const InputDecoration(
                labelText: 'Teks promo (boleh kosong)',
                hintText: 'mis. Gratis es teh tiap beli 2 paket',
                prefixIcon: Icon(Symbols.campaign_rounded),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 12),
        Kartu(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Row(children: [
              Icon(Symbols.restaurant_menu_rounded, color: Warna.laut, fill: 1),
              SizedBox(width: 8),
              Text('Jenis masakan', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            ]),
            const SizedBox(height: 4),
            Text('Pilih maks. 5. Pelanggan bisa menemukan toko Anda lewat kategori bergambar. (${_jenis.length}/5)',
                style: const TextStyle(color: Warna.redup, fontSize: 12.5)),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final e in jenisMasakan.entries)
                FilterChip(
                  label: Text(e.value),
                  selected: _jenis.contains(e.key),
                  showCheckmark: false,
                  selectedColor: Warna.lautMuda,
                  side: BorderSide(color: _jenis.contains(e.key) ? Warna.laut : Warna.garis),
                  labelStyle: TextStyle(fontWeight: FontWeight.w700, color: _jenis.contains(e.key) ? Warna.laut : Warna.teks),
                  onSelected: (v) {
                    if (v && _jenis.length >= 5) {
                      _pesan('Maksimal 5 jenis masakan.');
                      return;
                    }
                    setState(() => v ? _jenis.add(e.key) : _jenis.remove(e.key));
                  },
                ),
            ]),
          ]),
        ),
        const SizedBox(height: 12),
        Kartu(
          padding: EdgeInsets.zero,
          child: SwitchListTile(
            value: _ambil,
            onChanged: (v) => setState(() => _ambil = v),
            activeThumbColor: Colors.white,
            activeTrackColor: hijau,
            secondary: const Icon(Symbols.shopping_bag_rounded, color: hijauTua, fill: 1),
            title: const Text('Terima pesanan ambil sendiri', style: TextStyle(fontWeight: FontWeight.w800)),
            subtitle: const Text('Pelanggan datang ke toko tanpa ongkir & tanpa kurir. Serah terima pakai kode 4 digit.'),
          ),
        ),
        const SizedBox(height: 20),
        TombolBiru(label: 'SIMPAN', memuat: _simpan, onPressed: _simpan ? null : _simpanPromo),
      ]),
    );
  }
}
