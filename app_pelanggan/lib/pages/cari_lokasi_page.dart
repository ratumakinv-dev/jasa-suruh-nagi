import 'dart:async';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../services/cari_lokasi.dart';
import '../services/google_peta.dart';
import '../theme.dart';

/// Halaman cari alamat / tempat / toko. Mengembalikan [HasilLokasi] yang dipilih.
class CariLokasiPage extends StatefulWidget {
  final LatLng dekat;
  final String judul;
  final Color warna;
  const CariLokasiPage({super.key, required this.dekat, required this.judul, required this.warna});

  @override
  State<CariLokasiPage> createState() => _CariLokasiPageState();
}

class _CariLokasiPageState extends State<CariLokasiPage> {
  final _kata = TextEditingController();
  Timer? _tunda;
  List<HasilLokasi> _hasil = [];
  bool _memuat = false;
  String _terakhir = '';

  bool _memilih = false;

  /// Saran Google belum punya koordinat → ambil sekali saat dipilih (menutup sesi autocomplete).
  Future<void> _pilih(HasilLokasi h) async {
    if (h.titik != null) {
      Navigator.pop(context, h);
      return;
    }
    if (h.placeId == null || _memilih) return;
    setState(() => _memilih = true);
    final p = await GooglePeta.titikTempat(h.placeId!);
    if (!mounted) return;
    setState(() => _memilih = false);
    if (p == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(GooglePeta.pesanKuota ?? 'Lokasi belum bisa diambil. Coba lagi atau geser peta.')));
      return;
    }
    Navigator.pop(context, h.denganTitik(p));
  }

  @override
  void dispose() {
    GooglePeta.selesaiSesi(); // sesi pencarian berikutnya memakai token baru
    _tunda?.cancel();
    _kata.dispose();
    super.dispose();
  }

  void _ketik(String v) {
    _tunda?.cancel();
    _tunda = Timer(const Duration(milliseconds: 700), () => _cari(v));
  }

  Future<void> _cari(String v) async {
    final q = v.trim();
    if (q == _terakhir) return;
    _terakhir = q;
    if (q.length < 3) {
      setState(() => _hasil = []);
      return;
    }
    setState(() => _memuat = true);
    final h = await cariLokasi(q, widget.dekat);
    if (!mounted || q != _terakhir) return;
    setState(() {
      _hasil = h;
      _memuat = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final q = _kata.text.trim();
    return Scaffold(
      backgroundColor: Warna.pasir,
      appBar: AppBar(
        backgroundColor: Warna.pasir,
        titleSpacing: 0,
        title: TextField(
          controller: _kata,
          autofocus: true,
          textInputAction: TextInputAction.search,
          onChanged: (v) {
            setState(() {});
            _ketik(v);
          },
          onSubmitted: _cari,
          decoration: InputDecoration(
            hintText: widget.judul,
            prefixIcon: Icon(Symbols.search_rounded, color: widget.warna),
            suffixIcon: q.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Symbols.close_rounded),
                    onPressed: () {
                      _kata.clear();
                      setState(() => _hasil = []);
                      _terakhir = '';
                    },
                  ),
            filled: true,
            fillColor: Colors.white,
            contentPadding: const EdgeInsets.symmetric(vertical: 0),
          ),
        ),
        actions: const [SizedBox(width: 12)],
      ),
      body: Column(children: [
        if (_memuat || _memilih) const LinearProgressIndicator(minHeight: 2),
        Expanded(
          child: q.length < 3
              ? const _Petunjuk()
              : (!_memuat && _hasil.isEmpty)
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text('Tidak ditemukan. Coba nama jalan, desa, gereja, sekolah, atau toko lain — '
                            'atau geser peta secara manual.',
                            textAlign: TextAlign.center, style: TextStyle(color: Warna.redup)),
                      ),
                    )
                  : ListView.separated(
                      padding: EdgeInsets.fromLTRB(12, 8, 12, 12 + MediaQuery.paddingOf(context).bottom),
                      itemCount: _hasil.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 6),
                      itemBuilder: (_, i) {
                        final h = _hasil[i];
                        return Material(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          child: ListTile(
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            leading: CircleAvatar(
                              backgroundColor: h.tokoJsn ? const Color(0xFFFBE7E7) : Warna.lautMuda,
                              child: Icon(h.tokoJsn ? Symbols.storefront_rounded : Symbols.location_on_rounded,
                                  color: h.tokoJsn ? Warna.tenun : widget.warna, fill: 1),
                            ),
                            title: Text(h.nama,
                                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                            subtitle: h.alamat == null
                                ? null
                                : Text(h.alamat!, maxLines: 2, overflow: TextOverflow.ellipsis),
                            trailing: h.titik == null
                                ? null
                                : Text(jarakSingkat(widget.dekat, h.titik!),
                                    style: const TextStyle(fontSize: 12, color: Warna.redup)),
                            onTap: () => _pilih(h),
                          ),
                        );
                      },
                    ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: Text(
              GooglePeta.aktif
                  ? 'Saran tempat dari Google · Tips: cara paling cepat tetap geser pin di peta.'
                  : 'Data peta © OpenStreetMap · Tips: cara paling cepat tetap geser pin di peta.',
              style: const TextStyle(fontSize: 11, color: Warna.redup)),
        ),
      ]),
    );
  }
}

class _Petunjuk extends StatelessWidget {
  const _Petunjuk();

  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.all(24),
        child: Column(children: [
          Icon(Symbols.travel_explore_rounded, size: 48, color: Warna.redup),
          SizedBox(height: 10),
          Text('Ketik minimal 3 huruf: nama jalan, desa, gereja, sekolah, pasar, atau nama toko di JSN.',
              textAlign: TextAlign.center, style: TextStyle(color: Warna.redup)),
        ]),
      );
}
