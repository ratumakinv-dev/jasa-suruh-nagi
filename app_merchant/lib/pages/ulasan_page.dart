import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../services/api.dart';
import '../theme.dart';
import '../widgets/jsn_ui.dart';

/// Ulasan pelanggan untuk toko + balasan toko.
class UlasanPage extends StatefulWidget {
  final Toko toko;
  const UlasanPage({super.key, required this.toko});

  @override
  State<UlasanPage> createState() => _UlasanPageState();
}

class _UlasanPageState extends State<UlasanPage> {
  List<Ulasan> _ulasan = [];
  ({double? rata, int jumlah, List<int> per})? _ringkas;
  bool _muat = true;
  String? _galat;
  int? _filter; // bintang

  @override
  void initState() {
    super.initState();
    _ambil();
  }

  Future<void> _ambil() async {
    setState(() {
      _muat = true;
      _galat = null;
    });
    try {
      final h = await Future.wait([Api.ulasan(widget.toko.id), Api.ratingToko(widget.toko.id)]);
      if (!mounted) return;
      setState(() {
        _ulasan = h[0] as List<Ulasan>;
        _ringkas = h[1] as ({double? rata, int jumlah, List<int> per});
      });
    } catch (e) {
      if (mounted) setState(() => _galat = '$e');
    } finally {
      if (mounted) setState(() => _muat = false);
    }
  }

  Future<void> _balas(Ulasan u) async {
    final c = TextEditingController(text: u.balasan ?? '');
    final teks = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(ctx).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Balas ulasan ${u.nama}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          const Text('Balasan tampil di halaman toko dan bisa dibaca semua pelanggan.',
              style: TextStyle(color: Warna.redup, fontSize: 12.5)),
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final s in const [
              'Terima kasih sudah memesan, ditunggu pesanan berikutnya!',
              'Mohon maaf atas kekurangannya, akan kami perbaiki.',
            ])
              ActionChip(label: Text(s, style: const TextStyle(fontSize: 12)), onPressed: () => c.text = s),
          ]),
          const SizedBox(height: 8),
          TextField(controller: c, autofocus: true, maxLength: 300, maxLines: 3, decoration: const InputDecoration(hintText: 'Tulis balasan…')),
          TombolBiru(label: 'Kirim balasan', onPressed: () => Navigator.pop(ctx, c.text)),
        ]),
      ),
    );
    if (teks == null) return;
    try {
      await Api.balasUlasan(u.orderId, teks);
      _ambil();
    } on PostgrestException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _ringkas;
    final daftar = _filter == null ? _ulasan : _ulasan.where((u) => u.nilai == _filter).toList();
    return Scaffold(
      backgroundColor: Warna.pasir,
      appBar: AppBar(backgroundColor: Colors.white, title: const Text('Ulasan Pelanggan')),
      body: RefreshIndicator(
        onRefresh: _ambil,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          if (_muat && _ulasan.isEmpty)
            const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
          else if (_galat != null)
            Kartu(child: Text('Gagal memuat: $_galat', style: const TextStyle(color: Warna.tenun)))
          else ...[
            Kartu(
              child: Row(children: [
                Column(children: [
                  Text(r?.rata?.toStringAsFixed(1) ?? '-', style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w800)),
                  Row(children: [
                    for (var i = 1; i <= 5; i++)
                      Icon(Symbols.star_rounded, size: 16, fill: 1, color: i <= (r?.rata ?? 0).round() ? Warna.kuning : Warna.garis),
                  ]),
                  Text('${r?.jumlah ?? 0} ulasan', style: const TextStyle(color: Warna.redup, fontSize: 12.5)),
                ]),
                const SizedBox(width: 18),
                Expanded(
                  child: Column(children: [
                    for (var b = 5; b >= 1; b--)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(children: [
                          SizedBox(width: 14, child: Text('$b', style: const TextStyle(fontSize: 12))),
                          const Icon(Symbols.star_rounded, size: 12, color: Warna.kuning, fill: 1),
                          const SizedBox(width: 6),
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                minHeight: 7,
                                value: (r == null || r.jumlah == 0) ? 0 : r.per[b - 1] / r.jumlah,
                                backgroundColor: Warna.garis,
                                color: Warna.kuning,
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 26,
                            child: Text('${r?.per[b - 1] ?? 0}', textAlign: TextAlign.end, style: const TextStyle(fontSize: 12)),
                          ),
                        ]),
                      ),
                  ]),
                ),
              ]),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 38,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                _chip(null, 'Semua'),
                for (var b = 5; b >= 1; b--) _chip(b, '$b ★'),
              ]),
            ),
            const SizedBox(height: 8),
            if (daftar.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Text('Belum ada ulasan. Ulasan muncul setelah pelanggan menilai pesanan yang selesai.',
                    textAlign: TextAlign.center, style: TextStyle(color: Warna.redup)),
              )
            else
              for (final u in daftar) _kartu(u),
          ],
        ]),
      ),
    );
  }

  Widget _chip(int? b, String label) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          label: Text(label),
          selected: _filter == b,
          showCheckmark: false,
          selectedColor: Warna.laut,
          labelStyle: TextStyle(fontWeight: FontWeight.w700, color: _filter == b ? Colors.white : Warna.teks),
          onSelected: (_) => setState(() => _filter = b),
        ),
      );

  Widget _kartu(Ulasan u) => Kartu(
        margin: const EdgeInsets.only(bottom: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            CircleAvatar(
              radius: 16,
              backgroundColor: Warna.lautMuda,
              child: Text(u.nama.characters.first.toUpperCase(), style: const TextStyle(fontWeight: FontWeight.w800, color: Warna.laut)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(u.nama, style: const TextStyle(fontWeight: FontWeight.w700)),
                Row(children: [
                  for (var i = 1; i <= 5; i++)
                    Icon(Symbols.star_rounded, size: 14, fill: 1, color: i <= u.nilai ? Warna.kuning : Warna.garis),
                  const SizedBox(width: 6),
                  Text(waktuSingkat(u.dibuat), style: const TextStyle(color: Warna.redup, fontSize: 11.5)),
                ]),
              ]),
            ),
          ]),
          if ((u.komentar ?? '').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(u.komentar!)),
          if ((u.item ?? '').isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('Memesan: ${u.item}', style: const TextStyle(color: Warna.redup, fontSize: 12)),
            ),
          if ((u.balasan ?? '').isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.all(10),
              width: double.infinity,
              decoration: BoxDecoration(color: Warna.pasir, borderRadius: BorderRadius.circular(10)),
              child: Text('Balasan Anda: ${u.balasan}', style: const TextStyle(fontSize: 13)),
            ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              style: TextButton.styleFrom(minimumSize: const Size(0, 36)),
              onPressed: () => _balas(u),
              icon: Icon((u.balasan ?? '').isEmpty ? Symbols.reply_rounded : Symbols.edit_rounded, size: 18),
              label: Text((u.balasan ?? '').isEmpty ? 'Balas' : 'Ubah balasan'),
            ),
          ),
        ]),
      );
}
