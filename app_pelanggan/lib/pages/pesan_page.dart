import 'dart:async';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../config.dart';
import '../services/api.dart';
import '../theme.dart';
import '../util.dart';
import 'status_page.dart';

/// Alur pesan: 1) geser peta ke titik jemput  2) geser ke tujuan  3) isi catatan & konfirmasi.
class PesanPage extends StatefulWidget {
  final Layanan layanan;
  const PesanPage({super.key, required this.layanan});

  @override
  State<PesanPage> createState() => _PesanPageState();
}

class _PesanPageState extends State<PesanPage> {
  final _peta = MapController();
  LatLng _tengah = const LatLng(AppConfig.awalLat, AppConfig.awalLng);

  int _langkah = 0; // 0 = jemput, 1 = tujuan, 2 = konfirmasi
  LatLng? _jemput;
  LatLng? _tujuan;

  final _patokanJemput = TextEditingController();
  final _patokanTujuan = TextEditingController();
  final _catatan = TextEditingController();

  List<LatLng> _motor = [];
  Timer? _tunda;

  PerkiraanTarif? _tarif;
  bool _hitung = false;
  bool _kirim = false;

  bool get _butuhCatatan => widget.layanan.kode == 'beli' || widget.layanan.kode == 'suruh';

  String get _judulJemput => switch (widget.layanan.kode) {
        'beli' => 'Belanja di mana?',
        'suruh' => 'Kerjakan di mana?',
        'antar' => 'Ambil barang di mana?',
        _ => 'Jemput di mana?',
      };

  String get _judulTujuan => switch (widget.layanan.kode) {
        'beli' || 'suruh' => 'Antar hasilnya ke mana?',
        'antar' => 'Kirim barang ke mana?',
        _ => 'Mau ke mana?',
      };

  @override
  void initState() {
    super.initState();
    _keLokasiSaya(diam: true);
    _cariMotor();
  }

  @override
  void dispose() {
    _tunda?.cancel();
    super.dispose();
  }

  /// Motor mitra aktif di sekitar tengah peta (diperbarui setelah peta berhenti digeser).
  void _jadwalCariMotor() {
    _tunda?.cancel();
    _tunda = Timer(const Duration(milliseconds: 800), _cariMotor);
  }

  Future<void> _cariMotor() async {
    try {
      final m = await Api.mitraSekitar(_tengah);
      if (mounted) setState(() => _motor = m);
    } catch (_) {}
  }

  Future<void> _keLokasiSaya({bool diam = false}) async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        if (!diam) _pesan('Nyalakan GPS/Lokasi di HP Anda.');
        return;
      }
      var izin = await Geolocator.checkPermission();
      if (izin == LocationPermission.denied) izin = await Geolocator.requestPermission();
      if (izin == LocationPermission.denied || izin == LocationPermission.deniedForever) {
        if (!diam) _pesan('Izin lokasi ditolak. Geser peta secara manual.');
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );
      final p = LatLng(pos.latitude, pos.longitude);
      _peta.move(p, 17);
      setState(() => _tengah = p);
      _cariMotor();
    } catch (_) {
      if (!diam) _pesan('Lokasi belum didapat. Geser peta secara manual.');
    }
  }

  void _pesan(String s) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));

  Future<void> _lanjut() async {
    if (_langkah == 0) {
      setState(() {
        _jemput = _tengah;
        _langkah = 1;
      });
    } else if (_langkah == 1) {
      setState(() {
        _tujuan = _tengah;
        _langkah = 2;
        _hitung = true;
      });
      try {
        final t = await Api.hitungTarif(widget.layanan.kode, _jemput!, _tujuan!);
        if (mounted) setState(() => _tarif = t);
      } catch (e) {
        if (mounted) _pesan('Gagal menghitung tarif: $e');
      } finally {
        if (mounted) setState(() => _hitung = false);
      }
    }
  }

  void _kembali() {
    setState(() {
      if (_langkah == 2) {
        _langkah = 1;
        _tarif = null;
      } else if (_langkah == 1) {
        _langkah = 0;
      }
    });
  }

  Future<void> _konfirmasi() async {
    if (_butuhCatatan && _catatan.text.trim().isEmpty) {
      _pesan('Tulis dulu apa yang perlu dibeli / dikerjakan.');
      return;
    }
    setState(() => _kirim = true);
    try {
      final id = await Api.buatOrder(
        layanan: widget.layanan.kode,
        jemput: _jemput!,
        alamatJemput: _patokanJemput.text.trim(),
        tujuan: _tujuan,
        alamatTujuan: _patokanTujuan.text.trim(),
        catatan: _catatan.text.trim(),
        perkiraan: _tarif,
      );
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => StatusPage(orderId: id)),
      );
    } catch (e) {
      if (mounted) _pesan('Pesanan gagal dikirim: $e');
    } finally {
      if (mounted) setState(() => _kirim = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _langkah == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _kembali();
      },
      child: Scaffold(
        appBar: AppBar(title: Text(widget.layanan.nama)),
        body: _langkah < 2 ? _petaPilih() : _formKonfirmasi(),
      ),
    );
  }

  // ---------- Langkah 1 & 2: geser peta ----------
  Widget _petaPilih() {
    final judul = _langkah == 0 ? _judulJemput : _judulTujuan;
    final patokan = _langkah == 0 ? _patokanJemput : _patokanTujuan;
    return Stack(
      children: [
        FlutterMap(
          mapController: _peta,
          options: MapOptions(
            initialCenter: _tengah,
            initialZoom: 15,
            onPositionChanged: (camera, _) {
              _tengah = camera.center;
              _jadwalCariMotor();
            },
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'id.jasasuruhnagi.pelanggan',
            ),
            MarkerLayer(markers: [
              for (final m in _motor)
                Marker(
                  point: m,
                  width: 34,
                  height: 34,
                  child: Container(
                    decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                    child: const Icon(Symbols.two_wheeler_rounded, fill: 1, color: Warna.laut, size: 24),
                  ),
                ),
            ]),
            if (_jemput != null && _langkah == 1)
              MarkerLayer(markers: [
                Marker(
                  point: _jemput!,
                  width: 40,
                  height: 40,
                  child: const Icon(Symbols.trip_origin_rounded, fill: 1, color: Warna.laut, size: 32),
                ),
              ]),
            const RichAttributionWidget(
              attributions: [TextSourceAttribution('© OpenStreetMap')],
            ),
          ],
        ),
        // Pin tetap di tengah; peta yang digeser.
        IgnorePointer(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 44),
              child: Icon(Symbols.location_on_rounded, fill: 1,
                  size: 52, color: _langkah == 0 ? Warna.laut : Warna.tenun),
            ),
          ),
        ),
        Positioned(
          right: 16,
          top: 16,
          child: FloatingActionButton.small(
            heroTag: 'gps',
            onPressed: _keLokasiSaya,
            child: const Icon(Symbols.my_location_rounded),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Material(
            elevation: 8,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Langkah ${_langkah + 1} dari 3',
                      style: const TextStyle(color: Colors.black54)),
                  Text(judul,
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  const Text('Geser peta sampai pin tepat di lokasi.'),
                  if (_langkah == 0)
                    Text(
                      _motor.isEmpty
                          ? 'Belum ada mitra aktif di sekitar sini.'
                          : '${_motor.length} mitra aktif di sekitar Anda.',
                      style: const TextStyle(color: Warna.laut, fontWeight: FontWeight.w600),
                    ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: patokan,
                    decoration: const InputDecoration(
                      labelText: 'Patokan (boleh kosong)',
                      hintText: 'mis. depan gereja, rumah pagar hijau',
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(onPressed: _lanjut, child: const Text('Pakai titik ini')),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ---------- Langkah 3: konfirmasi ----------
  Widget _formKonfirmasi() {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text('Langkah 3 dari 3', style: TextStyle(color: Colors.black54)),
        const Text('Periksa pesanan',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
        const SizedBox(height: 14),
        _baris(Symbols.trip_origin_rounded, Warna.laut, _judulJemput,
            _patokanJemput.text.isEmpty ? 'Titik di peta' : _patokanJemput.text),
        _baris(Symbols.location_on_rounded, Warna.tenun, _judulTujuan,
            _patokanTujuan.text.isEmpty ? 'Titik di peta' : _patokanTujuan.text),
        const SizedBox(height: 14),
        TextField(
          controller: _catatan,
          minLines: 2,
          maxLines: 5,
          decoration: InputDecoration(
            labelText: _butuhCatatan ? 'Apa yang perlu dibeli / dikerjakan? *' : 'Catatan (boleh kosong)',
            hintText: _butuhCatatan
                ? 'mis. beli 2 kg beras dan 1 rak telur di toko ...'
                : 'mis. bawa helm 2',
          ),
        ),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Warna.lautMuda,
            borderRadius: BorderRadius.circular(14),
          ),
          child: _hitung
              ? const Center(child: CircularProgressIndicator())
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Perkiraan tarif'),
                    Text(
                      _tarif == null ? '-' : rupiah(_tarif!.tarif),
                      style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
                    ),
                    if (_tarif != null)
                      Text('± ${_tarif!.jarakKm.toStringAsFixed(1)} km · bayar tunai ke mitra'),
                    if (_butuhCatatan)
                      const Text('Belum termasuk harga barang yang dibeli.',
                          style: TextStyle(color: Colors.black54)),
                  ],
                ),
        ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: (_kirim || _hitung) ? null : _konfirmasi,
          child: Text(_kirim ? 'Mengirim…' : 'Pesan sekarang'),
        ),
        TextButton(onPressed: _kembali, child: const Text('Ubah lokasi')),
      ],
    );
  }

  Widget _baris(IconData ikon, Color warna, String judul, String isi) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(ikon, color: warna),
        title: Text(judul, style: const TextStyle(fontSize: 14, color: Colors.black54)),
        subtitle: Text(isi, style: const TextStyle(fontSize: 16, color: Colors.black87)),
      );
}

