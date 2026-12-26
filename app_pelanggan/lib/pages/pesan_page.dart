import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../config.dart';
import '../services/api.dart';
import '../services/cari_lokasi.dart';
import '../services/rute.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/peta_jsn.dart';
import '../widgets/ui.dart';
import 'cari_lokasi_page.dart';
import 'home_page.dart' show IkonLayanan;
import 'status_page.dart';

/// Alur pesan: 1) geser peta ke titik jemput  2) geser ke tujuan  3) periksa rute, tarif & konfirmasi.
class PesanPage extends StatefulWidget {
  final Layanan layanan;
  const PesanPage({super.key, required this.layanan});

  @override
  State<PesanPage> createState() => _PesanPageState();
}

class _PesanPageState extends State<PesanPage> {
  final _peta = MapController();
  final _tengah = ValueNotifier<LatLng>(const LatLng(AppConfig.awalLat, AppConfig.awalLng));
  final _menggeser = ValueNotifier<bool>(false);
  Timer? _berhentiGeser;

  int _langkah = 0; // 0 = jemput, 1 = tujuan, 2 = konfirmasi
  LatLng? _jemput;
  LatLng? _tujuan;

  final _patokanJemput = TextEditingController();
  final _patokanTujuan = TextEditingController();
  final _catatan = TextEditingController();

  List<LatLng> _motor = [];
  Timer? _tunda;

  PerkiraanTarif? _tarif;
  Rute? _rute;
  bool _hitung = false;
  bool _kirim = false;
  bool _akunMitra = false;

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
    Api.akunJugaMitra().then((v) {
      if (mounted && v) setState(() => _akunMitra = true);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _tunda?.cancel();
    _berhentiGeser?.cancel();
    _tengah.dispose();
    _menggeser.dispose();
    super.dispose();
  }

  void _petaBergerak(MapCamera camera, bool gerakJari) {
    _tengah.value = camera.center;
    if (gerakJari) {
      _menggeser.value = true;
      _berhentiGeser?.cancel();
      _berhentiGeser = Timer(const Duration(milliseconds: 280), () {
        _menggeser.value = false;
        HapticFeedback.selectionClick();
      });
    }
    _tunda?.cancel();
    _tunda = Timer(const Duration(milliseconds: 800), _cariMotor);
  }

  Future<void> _cariMotor() async {
    try {
      final m = await Api.mitraSekitar(_tengah.value, layanan: widget.layanan.kode);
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
      _tengah.value = p;
      _cariMotor();
    } catch (_) {
      if (!diam) _pesan('Lokasi belum didapat. Geser peta secara manual.');
    }
  }

  void _pesan(String s) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));

  Future<void> _lanjut() async {
    HapticFeedback.lightImpact();
    if (_langkah == 0) {
      setState(() {
        _jemput = _tengah.value;
        _langkah = 1;
      });
      // geser sedikit agar pengguna langsung bisa memilih tujuan
      _peta.move(_tengah.value, _peta.camera.zoom > 15 ? 15 : _peta.camera.zoom);
    } else if (_langkah == 1) {
      if (_jemput != null && jarakMeter(_jemput!, _tengah.value) < 30) {
        _pesan('Tujuan terlalu dekat dengan titik jemput. Geser peta ke tujuan.');
        return;
      }
      setState(() {
        _tujuan = _tengah.value;
        _langkah = 2;
        _hitung = true;
        _rute = null;
      });
      try {
        final hasil = await Future.wait([
          Api.hitungTarif(widget.layanan.kode, _jemput!, _tujuan!),
          cariRute(_jemput!, _tujuan!),
        ]);
        if (!mounted) return;
        setState(() {
          _tarif = hasil[0] as PerkiraanTarif?;
          _rute = hasil[1] as Rute;
        });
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

  /// Akun ini juga akun mitra: pesanan TIDAK akan ditawarkan ke HP mitra akun yang sama.
  Future<bool> _tetapPesan() async {
    final v = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        icon: const Icon(Symbols.person_alert_rounded, color: Warna.tenun, size: 36, fill: 1),
        title: const Text('Akun ini juga akun mitra'),
        content: const Text(
          'Pesanan tidak pernah ditawarkan ke akun Anda sendiri, jadi aplikasi JSN Mitra dengan akun yang sama '
          'tidak akan menerima notifikasi pesanan ini.\n\n'
          'Untuk uji coba, masuk ke aplikasi Pelanggan dengan akun lain (email/Google berbeda).',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, 'ganti'), child: const Text('Ganti akun')),
          FilledButton(onPressed: () => Navigator.pop(c, 'pesan'), child: const Text('Tetap pesan')),
        ],
      ),
    );
    if (v == 'ganti') {
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
      await Api.keluar();
    }
    return v == 'pesan';
  }

  Future<void> _konfirmasi() async {
    if (_butuhCatatan && _catatan.text.trim().isEmpty) {
      _pesan('Tulis dulu apa yang perlu dibeli / dikerjakan.');
      return;
    }
    if (_akunMitra && !await _tetapPesan()) return;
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
      HapticFeedback.mediumImpact();
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => StatusPage(orderId: id)));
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
        extendBodyBehindAppBar: _langkah < 2,
        appBar: AppBar(
          backgroundColor: _langkah < 2 ? Colors.transparent : null,
          surfaceTintColor: Colors.transparent,
          leading: Padding(
            padding: const EdgeInsets.all(6),
            child: IconButton.filled(
              style: IconButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Warna.teks),
              onPressed: () => _langkah == 0 ? Navigator.of(context).maybePop() : _kembali(),
              icon: const Icon(Symbols.arrow_back_rounded),
            ),
          ),
          title: _langkah < 2 ? null : Text(widget.layanan.nama),
        ),
        body: _langkah < 2 ? _petaPilih() : _formKonfirmasi(),
        bottomNavigationBar: _langkah < 2 ? null : _tombolPesan(),
      ),
    );
  }

  // ---------- Langkah 1 & 2: geser peta ----------
  Widget _petaPilih() {
    final judul = _langkah == 0 ? _judulJemput : _judulTujuan;
    final patokan = _langkah == 0 ? _patokanJemput : _patokanTujuan;
    final warnaPin = _langkah == 0 ? Warna.laut : Warna.tenun;
    final atas = MediaQuery.paddingOf(context).top;
    return Stack(
      key: const ValueKey('peta'),
      children: [
        FlutterMap(
          mapController: _peta,
          options: MapOptions(
            initialCenter: _tengah.value,
            initialZoom: 15,
            onPositionChanged: _petaBergerak,
          ),
          children: [
            lapisanPeta(),
            if (_jemput != null && _langkah == 1)
              ValueListenableBuilder<LatLng>(
                valueListenable: _tengah,
                builder: (_, t, _) => PolylineLayer(polylines: [
                  garisRute([_jemput!, t], warna: Warna.navy.withValues(alpha: .55), putus: true, tebal: 4),
                ]),
              ),
            MarkerLayer(markers: [
              for (final m in _motor)
                pakaiMobil(widget.layanan.kode) ? markerMobil(m, pickup: widget.layanan.kode != 'mobil') : markerMotor(m, utama: false),
            ]),
            if (_jemput != null && _langkah == 1) MarkerLayer(markers: [markerJemput(_jemput!)]),
            atribusiPeta,
          ],
        ),
        // Pin tetap di tengah; terangkat saat peta digeser.
        IgnorePointer(
          child: Center(
            child: ValueListenableBuilder<bool>(
              valueListenable: _menggeser,
              builder: (_, geser, _) => Padding(
                // ujung bawah pin tepat di tengah layar
                padding: const EdgeInsets.only(bottom: PinLokasi.tinggi),
                child: SizedBox(
                  width: PinLokasi.lebar,
                  height: PinLokasi.tinggi,
                  child: AnimatedSlide(
                    duration: const Duration(milliseconds: 160),
                    offset: Offset(0, geser ? -.18 : 0),
                    child: PinLokasi(
                      warna: warnaPin,
                      ikon: _langkah == 0 ? Symbols.person_pin_circle_rounded : Symbols.sports_score_rounded,
                      label: geser ? null : (_langkah == 0 ? 'Jemput di sini' : 'Tujuan di sini'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        // Indikator langkah
        Positioned(
          left: 64,
          right: 16,
          top: atas + 10,
          child: _IndikatorLangkah(langkah: _langkah),
        ),
        // Cari alamat / tempat / toko
        Positioned(
          left: 16,
          right: 72,
          top: atas + 62,
          child: Material(
            color: Colors.white,
            elevation: 3,
            shadowColor: const Color(0x33000000),
            borderRadius: BorderRadius.circular(30),
            child: InkWell(
              borderRadius: BorderRadius.circular(30),
              onTap: _bukaCari,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                child: Row(children: [
                  Icon(Symbols.search_rounded, color: warnaPin, size: 22),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _langkah == 0 ? 'Cari lokasi jemput…' : 'Cari tujuan, alamat, atau toko…',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Warna.redup, fontWeight: FontWeight.w600),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
        Positioned(
          right: 16,
          top: atas + 64,
          child: FloatingActionButton.small(
            heroTag: 'gps',
            backgroundColor: Colors.white,
            onPressed: _keLokasiSaya,
            child: const Icon(Symbols.my_location_rounded, color: Warna.laut),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Container(
            decoration: const BoxDecoration(
              color: Warna.pasir,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              boxShadow: [BoxShadow(color: Color(0x26000000), blurRadius: 24, offset: Offset(0, -4))],
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        IkonLayanan(widget.layanan.kode, ukuran: 46),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(widget.layanan.nama,
                                  style: const TextStyle(color: Warna.redup, fontWeight: FontWeight.w600)),
                              Text(judul,
                                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Warna.teks)),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (_langkah == 0 && _akunMitra) ...[
                      Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(color: Warna.kuningMuda, borderRadius: BorderRadius.circular(14)),
                        child: const Row(children: [
                          Icon(Symbols.info_rounded, color: Color(0xFFB98500), fill: 1, size: 20),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Akun ini juga akun mitra. Pesanan tidak ditawarkan ke akun Anda sendiri — '
                              'untuk uji coba, terima dengan akun mitra lain.',
                              style: TextStyle(fontSize: 12.5, color: Color(0xFF6B4E00)),
                            ),
                          ),
                        ]),
                      ),
                    ],
                    if (_langkah == 0) _chipMitra(),
                    if (_langkah == 1)
                      Text('Geser peta sampai bendera merah tepat di tujuan.',
                          style: const TextStyle(color: Warna.redup)),
                    const SizedBox(height: 12),
                    TextField(
                      controller: patokan,
                      textInputAction: TextInputAction.done,
                      decoration: InputDecoration(
                        prefixIcon: Icon(Symbols.signpost_rounded, color: warnaPin),
                        hintText: 'Patokan, mis. depan gereja, pagar hijau',
                        filled: true,
                        fillColor: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 14),
                    TombolGradasi(
                      label: _langkah == 0 ? 'Pakai titik jemput ini' : 'Pakai titik tujuan ini',
                      ikon: Symbols.check_rounded,
                      onPressed: _lanjut,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _bukaCari() async {
    final jemput = _langkah == 0;
    final h = await Navigator.of(context).push<HasilLokasi>(MaterialPageRoute(
      builder: (_) => CariLokasiPage(
        dekat: _tengah.value,
        judul: jemput ? 'Cari lokasi jemput' : 'Cari tujuan',
        warna: jemput ? Warna.laut : Warna.tenun,
      ),
    ));
    if (h == null || !mounted) return;
    _peta.move(h.titik, 17);
    _tengah.value = h.titik;
    final patokan = jemput ? _patokanJemput : _patokanTujuan;
    if (patokan.text.trim().isEmpty) patokan.text = h.nama;
    if (jemput) _cariMotor();
    setState(() {});
  }

  Widget _chipMitra() {
    final ada = _motor.isNotEmpty;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: ada ? const Color(0xFFE3F7EE) : Warna.kuningMuda,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(ada ? Symbols.two_wheeler_rounded : Symbols.schedule_rounded,
              fill: 1, size: 20, color: ada ? const Color(0xFF0F9A5E) : const Color(0xFFB98500)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              ada ? '${_motor.length} mitra aktif di sekitar titik ini' : 'Belum terlihat mitra aktif di sekitar sini',
              style: TextStyle(
                  fontWeight: FontWeight.w700, color: ada ? const Color(0xFF0B6B47) : const Color(0xFF8A6200)),
            ),
          ),
        ],
      ),
    );
  }

  // ---------- Langkah 3: konfirmasi ----------
  Widget _formKonfirmasi() {
    final r = _rute;
    return ListView(
      key: const ValueKey('konfirmasi'),
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      children: [
        _IndikatorLangkah(langkah: 2, gelap: true),
        const SizedBox(height: 14),
        // Pratinjau rute
        ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: SizedBox(
            height: 210,
            child: Stack(
              children: [
                FlutterMap(
                  key: ValueKey('rute-${r?.titik.length}'),
                  options: MapOptions(
                    initialCameraFit: CameraFit.coordinates(
                      coordinates: [_jemput!, _tujuan!, ...?r?.titik],
                      padding: const EdgeInsets.fromLTRB(40, 70, 40, 30),
                      maxZoom: 16,
                    ),
                    interactionOptions: const InteractionOptions(flags: InteractiveFlag.none),
                  ),
                  children: [
                    lapisanPeta(),
                    if (r != null) PolylineLayer(polylines: [garisRute(r.titik, putus: !r.dariJalan)]),
                    MarkerLayer(markers: [markerJemput(_jemput!), markerTujuan(_tujuan!)]),
                  ],
                ),
                Positioned(
                  left: 12,
                  top: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(99),
                      boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 8)],
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Symbols.route_rounded, size: 18, color: Warna.laut, fill: 1),
                      const SizedBox(width: 6),
                      Text(
                        r == null ? 'Menghitung rute…' : '${teksJarak(r.jarakKm)} · ± ${teksMenit(r.menit)}',
                        style: const TextStyle(fontWeight: FontWeight.w800, color: Warna.teks),
                      ),
                    ]),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        _kartu(
          child: Column(
            children: [
              _barisLokasi(Warna.laut, _judulJemput, _patokanJemput.text, garis: true),
              _barisLokasi(Warna.tenun, _judulTujuan, _patokanTujuan.text),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: _kembali,
                  icon: const Icon(Symbols.edit_location_alt_rounded, size: 18),
                  label: const Text('Ubah lokasi'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _catatan,
          minLines: 2,
          maxLines: 5,
          decoration: InputDecoration(
            filled: true,
            fillColor: Colors.white,
            prefixIcon: const Icon(Symbols.sticky_note_2_rounded),
            labelText: _butuhCatatan ? 'Apa yang perlu dibeli / dikerjakan? *' : 'Catatan untuk mitra (boleh kosong)',
            hintText: _butuhCatatan ? 'mis. beli 2 kg beras dan 1 rak telur di toko …' : 'mis. bawa helm 2',
          ),
        ),
        const SizedBox(height: 14),
        // Tarif
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: Warna.gradasi,
            borderRadius: BorderRadius.circular(22),
            boxShadow: [BoxShadow(color: Warna.laut.withValues(alpha: .3), blurRadius: 16, offset: const Offset(0, 6))],
          ),
          child: _hitung
              ? const SizedBox(
                  height: 64, child: Center(child: CircularProgressIndicator(color: Colors.white)))
              : Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Perkiraan tarif',
                              style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
                          Text(
                            _tarif == null ? '-' : rupiah(_tarif!.tarif),
                            style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w800),
                          ),
                          if (_butuhCatatan)
                            const Text('Belum termasuk harga barang',
                                style: TextStyle(color: Colors.white70, fontSize: 12)),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: .15),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Column(children: [
                        Icon(Symbols.payments_rounded, color: Colors.white, fill: 1),
                        SizedBox(height: 2),
                        Text('Tunai', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                      ]),
                    ),
                  ],
                ),
        ),
        const SizedBox(height: 8),
        const Row(
          children: [
            Icon(Symbols.verified_user_rounded, size: 16, color: Warna.redup, fill: 1),
            SizedBox(width: 6),
            Expanded(
              child: Text('Bayar langsung ke mitra setelah pesanan selesai. Mitra terverifikasi admin JSN.',
                  style: TextStyle(fontSize: 12, color: Warna.redup)),
            ),
          ],
        ),
      ],
    );
  }

  /// Tombol pesan menempel di bawah, di atas tombol navigasi HP.
  Widget _tombolPesan() => Container(
        decoration: const BoxDecoration(
          color: Warna.pasir,
          boxShadow: [BoxShadow(color: Color(0x1A000000), blurRadius: 16, offset: Offset(0, -4))],
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
            child: TombolGradasi(
              label: 'Pesan sekarang',
              ikon: Symbols.send_rounded,
              memuat: _kirim,
              onPressed: (_kirim || _hitung) ? null : _konfirmasi,
            ),
          ),
        ),
      );

  Widget _kartu({required Widget child}) => Container(
        padding: const EdgeInsets.fromLTRB(14, 14, 6, 2),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
        child: child,
      );

  Widget _barisLokasi(Color warna, String judul, String patokan, {bool garis = false}) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 18,
            child: Column(children: [
              const SizedBox(height: 3),
              Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: warna, width: 4),
                ),
              ),
              if (garis)
                Expanded(child: Container(width: 2, margin: const EdgeInsets.symmetric(vertical: 3), color: Warna.garis)),
            ]),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: garis ? 14 : 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(judul, style: const TextStyle(fontSize: 12, color: Warna.redup)),
                  Text(patokan.trim().isEmpty ? 'Titik di peta' : patokan.trim(),
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Warna.teks)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Tiga langkah pemesanan: Jemput · Tujuan · Konfirmasi.
class _IndikatorLangkah extends StatelessWidget {
  final int langkah;
  final bool gelap;
  const _IndikatorLangkah({required this.langkah, this.gelap = false});

  static const _nama = ['Jemput', 'Tujuan', 'Konfirmasi'];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: gelap ? null : const [BoxShadow(color: Color(0x22000000), blurRadius: 10, offset: Offset(0, 3))],
      ),
      child: Row(
        children: [
          for (var i = 0; i < 3; i++) ...[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    height: 5,
                    decoration: BoxDecoration(
                      gradient: i <= langkah ? Warna.gradasiTombol : null,
                      color: i <= langkah ? null : Warna.garis,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${i + 1}. ${_nama[i]}',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: i == langkah ? FontWeight.w800 : FontWeight.w500,
                      color: i <= langkah ? Warna.teks : Warna.redup,
                    ),
                  ),
                ],
              ),
            ),
            if (i < 2) const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }
}
