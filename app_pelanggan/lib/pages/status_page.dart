import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../services/api.dart';
import '../services/rute.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/peta_jsn.dart';
import '../widgets/ambil_sendiri.dart';
import '../widgets/rating.dart';

const _berjalan = ['diterima', 'dijemput', 'dalam_perjalanan'];

/// Lacak pesanan di peta layar penuh:
///  - menunggu        : radar di titik jemput + motor mitra di sekitar
///  - diterima        : motor mitra bergerak + rute ke titik jemput + perkiraan tiba
///  - dijemput        : mitra di titik jemput, rute ke tujuan
///  - dalam_perjalanan: motor bergerak + sisa rute ke tujuan (+ lapisan lalu lintas bila ada)
///  - selesai         : ringkasan pembayaran tunai + penilaian
class StatusPage extends StatefulWidget {
  final String orderId;
  const StatusPage({super.key, required this.orderId});

  @override
  State<StatusPage> createState() => _StatusPageState();
}

class _StatusPageState extends State<StatusPage> with TickerProviderStateMixin {
  final _peta = MapController();
  StreamSubscription<Map<String, dynamic>?>? _langganan;
  Map<String, dynamic>? _order;
  String? _status;
  LatLng? _jemput, _tujuan;

  InfoMitra? _mitra;
  List<LatLng> _sekitar = [];
  Timer? _detak;
  int _hitungDetak = 0;
  final _mulaiCari = DateTime.now();

  // Animasi gerak motor
  late final AnimationController _gerak =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 4500));
  LatLng? _posDari, _posKe;

  // Rute
  Rute? _rute; // rute aktif (mitra -> jemput, atau mitra -> tujuan)
  Rute? _rencana; // jemput -> tujuan
  String? _kunciRute;
  LatLng? _ruteDari;
  DateTime _ruteAt = DateTime(2000);
  bool _cariRute = false;

  List<Map<String, dynamic>> _items = [];
  bool _itemDimuat = false;
  bool get _makan => _order?['layanan'] == 'makan';
  bool get _ambil => _order?['metode'] == 'ambil';
  int get _totalMakanan => (_order?['total_makanan'] as num?)?.toInt() ?? 0;

  bool _petaSiap = false;
  bool _ikutiKamera = true;
  bool? _sudahRating;

  // kecepatan mitra (km/jam) dari dua pembaruan lokasi terakhir
  double? _kecepatan;
  LatLng? _lokasiLalu;
  DateTime? _lokasiLaluAt;

  // ulasan di halaman selesai
  int _bintang = 0;
  final _pujian = <String>{};
  final _ulasan = TextEditingController();
  bool _kirimUlasan = false;

  @override
  void initState() {
    super.initState();
    _langganan = Api.pantauOrder(widget.orderId).listen(_orderMasuk, onError: (_) {});
    _detak = Timer.periodic(const Duration(seconds: 5), (_) => _tiapDetak());
  }

  @override
  void dispose() {
    _langganan?.cancel();
    _detak?.cancel();
    _gerak.dispose();
    _ulasan.dispose();
    super.dispose();
  }

  // ---------------- Data ----------------
  void _orderMasuk(Map<String, dynamic>? o) {
    if (o == null || !mounted) return;
    final status = o['status'] as String;
    final lalu = _status;
    setState(() {
      _order = o;
      _status = status;
      _jemput ??= bacaTitik(o['titik_jemput']);
      _tujuan ??= bacaTitik(o['titik_tujuan']);
    });
    if (o['layanan'] == 'makan' && !_itemDimuat) {
      _itemDimuat = true;
      Api.itemPesanan(widget.orderId).then((r) {
        if (mounted) setState(() => _items = r);
      }).catchError((_) {});
    }
    if (lalu == status) return;

    if (lalu != null) {
      HapticFeedback.mediumImpact();
      final pesan = switch (status) {
        'diterima' => 'Mitra menerima pesanan Anda dan sedang menuju lokasi.',
        'dijemput' => 'Mitra sudah sampai di titik jemput.',
        'dalam_perjalanan' => 'Dalam perjalanan ke tujuan.',
        'selesai' => _ambil ? 'Pesanan sudah diambil. Selamat menikmati!' : 'Pesanan selesai. Silakan bayar tunai ke mitra.',
        'batal' => 'Pesanan dibatalkan.',
        'menunggu' => 'Mencari mitra lain…',
        _ => null,
      };
      if (pesan != null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(pesan)));
      }
    }
    if (status == 'menunggu') {
      _mitra = null;
      _posDari = _posKe = null;
      _muatSekitar();
    }
    if (_berjalan.contains(status) || status == 'selesai') _muatMitra();
    if (status == 'selesai') {
      Api.sudahRating(widget.orderId).then((v) {
        if (mounted) setState(() => _sudahRating = v);
      }).catchError((_) {});
    }
    _ikutiKamera = true;
    _perbaruiRute(paksa: true);
    _arahkanKamera();
  }

  Future<void> _tiapDetak() async {
    _hitungDetak++;
    final s = _status;
    try {
      if (s == 'menunggu') {
        await Api.cekTawaran(widget.orderId);
        if (_hitungDetak.isEven) await _muatSekitar();
      } else if (s != null && _berjalan.contains(s)) {
        await _muatMitra();
      }
    } catch (_) {}
    if (mounted && s == 'menunggu') setState(() {}); // jam "sudah mencari … detik"
  }

  Future<void> _muatSekitar() async {
    final j = _jemput;
    if (j == null) return;
    try {
      final m = await Api.mitraSekitar(j);
      if (mounted) setState(() => _sekitar = m);
    } catch (_) {}
  }

  Future<void> _muatMitra() async {
    try {
      final m = await Api.infoMitra(widget.orderId);
      if (!mounted || m == null) return;
      final baru = m.posisi;
      final at = m.lokasiAt;
      if (baru != null && at != null && at != _lokasiLaluAt) {
        if (_lokasiLalu != null && _lokasiLaluAt != null) {
          final detik = at.difference(_lokasiLaluAt!).inMilliseconds / 1000;
          if (detik > 1) {
            final kmj = jarakMeter(_lokasiLalu!, baru) / detik * 3.6;
            if (kmj < 150) _kecepatan = kmj;
          }
        }
        _lokasiLalu = baru;
        _lokasiLaluAt = at;
      }
      setState(() {
        _mitra = m;
        if (baru != null) {
          final sekarang = _posisiTampil;
          if (sekarang == null) {
            _posDari = _posKe = baru;
          } else if (jarakMeter(sekarang, baru) > 2) {
            _posDari = sekarang;
            _posKe = baru;
            _gerak.forward(from: 0);
          }
        }
      });
      _perbaruiRute();
      _arahkanKamera();
    } catch (_) {}
  }

  /// Posisi motor yang sedang tampil (di tengah animasi gerak).
  LatLng? get _posisiTampil {
    final a = _posDari, b = _posKe;
    if (a == null || b == null) return b ?? a;
    final t = Curves.easeInOut.transform(_gerak.value);
    return LatLng(a.latitude + (b.latitude - a.latitude) * t, a.longitude + (b.longitude - a.longitude) * t);
  }

  Future<void> _perbaruiRute({bool paksa = false}) async {
    final s = _status;
    final j = _jemput, t = _tujuan;
    if (s == null || j == null) return;

    // Rencana perjalanan jemput -> tujuan (sekali saja)
    if (_rencana == null && t != null) {
      cariRute(j, t).then((r) {
        if (mounted) setState(() => _rencana = r);
      });
    }

    final posMitra = _posKe;
    LatLng? dari, ke;
    if (s == 'diterima') {
      dari = posMitra;
      ke = j;
    } else if (s == 'dijemput' || s == 'dalam_perjalanan') {
      dari = posMitra ?? j;
      ke = t;
    }
    if (dari == null || ke == null) {
      if (_rute != null) setState(() => _rute = null);
      return;
    }
    final kunci = '$s';
    final cukupDekat = _ruteDari != null && jarakMeter(dari, _ruteDari!) < 80;
    final masihBaru = DateTime.now().difference(_ruteAt) < const Duration(seconds: 45);
    if (!paksa && kunci == _kunciRute && (cukupDekat || masihBaru)) return;
    if (_cariRute) return;
    _cariRute = true;
    try {
      final r = await cariRute(dari, ke);
      if (!mounted) return;
      setState(() {
        _rute = r;
        _kunciRute = kunci;
        _ruteDari = dari;
        _ruteAt = DateTime.now();
      });
    } finally {
      _cariRute = false;
    }
  }

  // ---------------- Kamera ----------------
  void _arahkanKamera() {
    if (!_petaSiap || !_ikutiKamera) return;
    final s = _status;
    if (s == 'selesai') return; // peta tidak tampil di halaman selesai
    final titik = <LatLng>[];
    final m = _posKe;
    if (s == 'menunggu') {
      if (_jemput != null) titik.add(_jemput!);
      titik.addAll(_sekitar.take(6));
    } else if (s == 'diterima') {
      if (m != null) titik.add(m);
      if (_jemput != null) titik.add(_jemput!);
    } else if (s == 'dijemput' || s == 'dalam_perjalanan') {
      if (m != null) titik.add(m);
      if (_tujuan != null) titik.add(_tujuan!);
      if (m == null && _jemput != null) titik.add(_jemput!);
    } else {
      if (_jemput != null) titik.add(_jemput!);
      if (_tujuan != null) titik.add(_tujuan!);
    }
    if (titik.isEmpty) return;
    final tinggiPanel = MediaQuery.sizeOf(context).height * .42;
    if (titik.length == 1) {
      _peta.move(titik.first, 16);
      return;
    }
    _peta.fitCamera(CameraFit.coordinates(
      coordinates: titik,
      padding: EdgeInsets.fromLTRB(56, 120, 56, tinggiPanel + 24),
      maxZoom: 17,
    ));
  }

  // ---------------- Aksi ----------------
  Future<void> _buka(String url) => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

  Future<void> _batal() async {
    final ya = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        icon: const Icon(Symbols.cancel_rounded, color: Warna.tenun, size: 34, fill: 1),
        title: const Text('Batalkan pesanan?'),
        content: Text(_status == 'diterima'
            ? 'Mitra sudah dalam perjalanan ke lokasi Anda. Yakin ingin membatalkan?'
            : 'Pencarian mitra akan dihentikan.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Tidak')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Warna.tenun),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Ya, batalkan'),
          ),
        ],
      ),
    );
    if (ya != true) return;
    try {
      await Api.batalkanOrder(widget.orderId);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal membatalkan: $e')));
      }
    }
  }

  // ---------------- Tampilan ----------------
  @override
  Widget build(BuildContext context) {
    final o = _order;
    final s = _status;
    final atas = 12.0;
    return Scaffold(
      backgroundColor: Warna.pasir,
      appBar: _appBar(),
      body: o == null
          ? const Center(child: CircularProgressIndicator())
          : _ambil && s != 'batal'
              ? LacakAmbilSendiri(order: o, items: _items, onBatalkan: _batal)
          : s == 'selesai'
              ? _halamanSelesai(o)
              : Stack(
                  children: [
                    Positioned.fill(child: _petaLacak()),
                    // chip info di atas peta
                    if (s == 'menunggu')
                      Positioned(
                        top: atas,
                        left: 0,
                        right: 0,
                        child: Center(
                          child: _chipPeta(Symbols.radar_rounded,
                              _makan && o['status_merchant'] == 'baru' ? 'Menunggu toko…' : 'Mencari mitra terdekat…'),
                        ),
                      ),
                    if (_berjalan.contains(s) && _rute != null)
                      Positioned(
                        top: atas,
                        left: 16,
                        child: _chipPeta(Symbols.location_on_rounded,
                            s == 'dalam_perjalanan' ? '${teksJarak(_rute!.jarakKm)} lagi' : teksJarak(_rute!.jarakKm),
                            warnaIkon: s == 'dalam_perjalanan' ? Warna.tenun : Warna.laut),
                      ),
                    Positioned(
                      right: 16,
                      top: atas,
                      child: FloatingActionButton.small(
                        heroTag: 'pusat',
                        backgroundColor: Colors.white,
                        onPressed: () {
                          setState(() => _ikutiKamera = true);
                          _arahkanKamera();
                        },
                        child: Icon(_ikutiKamera ? Symbols.my_location_rounded : Symbols.center_focus_strong_rounded,
                            color: Warna.laut),
                      ),
                    ),
                    if (AppConfig.tomtomKey.isNotEmpty && (s == 'diterima' || s == 'dalam_perjalanan'))
                      Positioned(left: 16, top: atas + 48, child: const _LegendaLaluLintas()),
                    Align(alignment: Alignment.bottomCenter, child: _panel(o)),
                  ],
                ),
    );
  }

  /// Judul atas berwarna biru seperti aplikasi transportasi pada umumnya.
  PreferredSizeWidget _appBar() {
    final s = _status;
    final o = _order;
    final r = _rute;
    final id = '#JSN-${widget.orderId.substring(0, 6).toUpperCase()}';
    final judul = switch (s) {
      'menunggu' when _ambil => switch (o?['status_merchant']) {
          'siap' => 'Siap Diambil',
          'diproses' => 'Sedang Disiapkan',
          _ => 'Menunggu Toko',
        },
      'selesai' when _ambil => 'Sudah Diambil',
      'menunggu' => _makan
          ? (o?['status_merchant'] == 'baru' ? 'Menunggu Toko' : 'Mencari Mitra')
          : 'Mencari Driver',
      'diterima' => _makan ? 'Mitra Menuju Toko' : 'Mitra Menuju Lokasi',
      'dijemput' => _makan ? 'Makanan Diambil' : 'Mitra Sudah Tiba',
      'dalam_perjalanan' => _makan ? 'Makanan Diantar' : 'Dalam Perjalanan',
      'selesai' => 'Selesai',
      'batal' => 'Dibatalkan',
      _ => 'Pesanan',
    };
    final tiba = r != null && (s == 'diterima' || s == 'dalam_perjalanan') ? 'Tiba dalam ${teksMenit(r.menit)}' : null;
    return AppBar(
      foregroundColor: Colors.white,
      backgroundColor: Warna.navy,
      surfaceTintColor: Colors.transparent,
      flexibleSpace: const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [Color(0xFF0B3C8C), Color(0xFF1E5FD6)]),
        ),
      ),
      leading: s == 'selesai'
          ? const Padding(
              padding: EdgeInsets.all(14),
              child: CircleAvatar(
                backgroundColor: Color(0xFF2BC47D),
                child: Icon(Symbols.check_rounded, color: Colors.white, size: 18, weight: 700),
              ),
            )
          : IconButton(
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(Symbols.arrow_back_rounded),
            ),
      titleSpacing: 0,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(judul, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Colors.white)),
          if (tiba != null)
            Container(
              margin: const EdgeInsets.only(top: 3),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(color: Warna.kuning, borderRadius: BorderRadius.circular(6)),
              child: Text(tiba,
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Warna.navy)),
            )
          else if (s != 'selesai')
            Text('ID: $id', style: const TextStyle(fontSize: 12, color: Colors.white70)),
        ],
      ),
    );
  }

  Widget _chipPeta(IconData ikon, String teks, {Color warnaIkon = Warna.laut}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 10, offset: Offset(0, 3))],
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(ikon, size: 18, color: warnaIkon, fill: 1),
          const SizedBox(width: 6),
          Text(teks, style: const TextStyle(fontWeight: FontWeight.w700, color: Warna.teks)),
        ]),
      );

  Widget _petaLacak() {
    final s = _status;
    final lalin = (s == 'diterima' || s == 'dalam_perjalanan') ? lapisanLaluLintas() : null;
    return FlutterMap(
      mapController: _peta,
      options: MapOptions(
        initialCenter: _jemput ?? const LatLng(AppConfig.awalLat, AppConfig.awalLng),
        initialZoom: 15,
        onMapReady: () {
          _petaSiap = true;
          _arahkanKamera();
        },
        onPositionChanged: (_, gerakJari) {
          if (gerakJari && _ikutiKamera) setState(() => _ikutiKamera = false);
        },
      ),
      children: [
        lapisanPeta(),
        if (lalin != null) lalin,
        // Rencana perjalanan (tipis) saat menunggu / setelah selesai
        if (_rencana != null && (s == 'menunggu' || s == 'diterima' || s == 'selesai'))
          PolylineLayer(polylines: [
            garisRute(_rencana!.titik, warna: Warna.navy.withValues(alpha: .35), putus: true, tebal: 4),
          ]),
        if (_rute != null && _berjalan.contains(s))
          PolylineLayer(polylines: [
            garisRute(_rute!.titik, warna: s == 'diterima' ? Warna.navy : Warna.laut, putus: !_rute!.dariJalan),
          ]),
        if (s == 'menunggu' && _jemput != null) MarkerLayer(markers: [markerRadar(_jemput!)]),
        if (s == 'menunggu')
          MarkerLayer(markers: [for (final m in _sekitar) markerMotor(m, utama: false)]),
        MarkerLayer(markers: [
          if (_tujuan != null)
            _makan
                ? markerPin(_tujuan!, warna: Warna.laut, ikon: Symbols.home_rounded, label: 'Antar ke')
                : markerTujuan(_tujuan!),
          if (_jemput != null && s != 'dalam_perjalanan')
            _makan
                ? markerPin(_jemput!, warna: Warna.tenun, ikon: Symbols.storefront_rounded, label: 'Toko')
                : markerJemput(_jemput!, label: 'Anda'),
        ]),
        if (_berjalan.contains(s))
          AnimatedBuilder(
            animation: _gerak,
            builder: (_, _) {
              final p = _posisiTampil;
              final kiri = _posDari != null && _posKe != null && _posKe!.longitude < _posDari!.longitude;
              final lay = (_order?['layanan'] as String?) ?? '';
              return MarkerLayer(markers: [
                if (p != null)
                  pakaiMobil(lay) ? markerMobil(p, pickup: lay != 'mobil', utama: true) : markerMotor(p, keKiri: kiri),
              ]);
            },
          ),
        atribusiPeta,
      ],
    );
  }

  Widget _panel(Map<String, dynamic> o) {
    final s = _status!;
    final tinggiMaks = MediaQuery.sizeOf(context).height * (s == 'selesai' ? .82 : .58);
    return Container(
      constraints: BoxConstraints(maxHeight: tinggiMaks),
      decoration: const BoxDecoration(
        color: Warna.pasir,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: [BoxShadow(color: Color(0x26000000), blurRadius: 24, offset: Offset(0, -4))],
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 5,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(color: Warna.garis, borderRadius: BorderRadius.circular(99)),
                ),
              ),
              ...switch (s) {
                'menunggu' => _isiMenunggu(o),
                'selesai' => _isiSelesai(o),
                'batal' => _isiBatal(o),
                _ => _isiBerjalan(o, s),
              },
            ],
          ),
        ),
      ),
    );
  }

  // ----- menunggu -----
  String get _namaKendaraan => switch (_order?['layanan']) {
        'ojek' => 'motor',
        'mobil' => 'mobil',
        'pickup' => 'mobil pickup',
        'truk' => 'truk',
        _ => 'mitra',
      };

  List<Widget> _isiMenunggu(Map<String, dynamic> o) {
    final detik = DateTime.now().difference(_mulaiCari).inSeconds;
    final judul = !_makan
        ? 'Sedang mencari $_namaKendaraan terdekat untuk Anda'
        : switch (o['status_merchant']) {
            'baru' => 'Menunggu toko menerima pesanan Anda',
            'siap' => 'Makanan siap · mencari mitra pengantar',
            _ => 'Toko sedang menyiapkan makanan',
          };
    final sub = _makan && o['status_merchant'] == 'baru'
        ? 'Setelah toko menerima, kami carikan mitra pengantar.'
        : _sekitar.isEmpty
            ? 'Belum terlihat mitra aktif di dekat Anda · ${detik ~/ 60 > 0 ? '${detik ~/ 60} mnt ' : ''}${detik % 60} dtk'
            : '${_sekitar.length} mitra aktif di sekitar · ${detik ~/ 60 > 0 ? '${detik ~/ 60} mnt ' : ''}${detik % 60} dtk';
    return [
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFF0B3C8C), Color(0xFF1E74D6)]),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Warna.kuning, width: 2),
          boxShadow: [BoxShadow(color: Warna.kuning.withValues(alpha: .35), blurRadius: 14)],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(judul,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15, height: 1.25)),
            ),
          ]),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: const LinearProgressIndicator(minHeight: 6, backgroundColor: Colors.white24, color: Warna.kuning),
          ),
          const SizedBox(height: 6),
          Text(sub, style: const TextStyle(fontSize: 12, color: Colors.white70)),
        ]),
      ),
      const SizedBox(height: 12),
      if (_makan) ...[_kartuItem(), const SizedBox(height: 12)],
      _kartuRuteTarif(o),
      const SizedBox(height: 12),
      if (!_makan || o['status_merchant'] == 'baru')
        OutlinedButton(
          style: OutlinedButton.styleFrom(
            foregroundColor: Warna.tenun,
            backgroundColor: const Color(0xFFFDECEC),
            side: const BorderSide(color: Color(0xFFF2A3A3)),
            minimumSize: const Size.fromHeight(48),
          ),
          onPressed: _batal,
          child: const Text('Batalkan Pemesanan', style: TextStyle(fontWeight: FontWeight.w800)),
        ),
    ];
  }

  /// Rute ringkas + tarif dalam satu kartu.
  Widget _kartuRuteTarif(Map<String, dynamic> o) {
    final jemput = (o['alamat_jemput'] as String?)?.trim();
    final tujuan = (o['alamat_tujuan'] as String?)?.trim();
    final catatan = (o['catatan'] as String?)?.trim();
    final total = ((o['tarif'] as num?) ?? 0) + _totalMakanan;
    final beli = o['layanan'] == 'beli';
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 14, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Warna.garis),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.only(top: 4, right: 10),
            child: Icon(
              switch (o['layanan']) {
                'mobil' => Symbols.directions_car_rounded,
                'pickup' || 'truk' => Symbols.local_shipping_rounded,
                'makan' => Symbols.restaurant_rounded,
                _ => Symbols.two_wheeler_rounded,
              },
              color: Warna.laut,
              fill: 1,
              size: 28,
            ),
          ),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _barisTitik(Warna.laut, _makan ? 'Ambil di toko:' : 'Jemput:',
                  (jemput == null || jemput.isEmpty) ? 'Titik di peta' : jemput,
                  garis: _tujuan != null),
              if (_tujuan != null)
                _barisTitik(Warna.tenun, _makan ? 'Antar ke:' : 'Tujuan:',
                    (tujuan == null || tujuan.isEmpty) ? 'Titik di peta' : tujuan),
            ]),
          ),
        ]),
        if (catatan != null && catatan.isNotEmpty) ...[
          const SizedBox(height: 8),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(Symbols.sticky_note_2_rounded, size: 16, color: Warna.redup),
            const SizedBox(width: 6),
            Expanded(child: Text(catatan, style: const TextStyle(fontSize: 13, color: Warna.teks))),
          ]),
        ],
        const Divider(height: 20),
        Row(children: [
          const Icon(Symbols.payments_rounded, size: 18, color: Warna.redup, fill: 1),
          const SizedBox(width: 6),
          const Text('Tarif: ', style: TextStyle(color: Warna.redup)),
          Text('${rupiah(total)} (Tunai)', style: const TextStyle(fontWeight: FontWeight.w800, color: Warna.teks)),
          if (beli) const Text(' + harga barang', style: TextStyle(fontSize: 12, color: Warna.redup)),
        ]),
      ]),
    );
  }

  // ----- diterima / dijemput / dalam_perjalanan -----
  List<Widget> _isiBerjalan(Map<String, dynamic> o, String s) {
    final m = _mitra;
    final bawah = <Widget>[
      if (_makan) ...[const SizedBox(height: 12), _kartuItem()],
      const SizedBox(height: 8),
      Row(
        children: [
          if (AppConfig.waAdmin.isNotEmpty)
            Expanded(
              child: TextButton.icon(
                onPressed: () => _buka('https://wa.me/${AppConfig.waAdmin}?text='
                    '${Uri.encodeComponent('Halo admin Jasa Suruh Nagi, saya mau tanya pesanan ${widget.orderId.substring(0, 8)}')}'),
                icon: const Icon(Symbols.support_agent_rounded),
                label: const Text('Bantuan'),
              ),
            ),
          if (s == 'diterima' && !(_makan && o['status_merchant'] != 'baru'))
            Expanded(
              child: TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: Warna.tenun),
                onPressed: _batal,
                icon: const Icon(Symbols.close_rounded),
                label: const Text('Batalkan'),
              ),
            ),
        ],
      ),
    ];

    // 6. Dalam perjalanan
    if (s == 'dalam_perjalanan') {
      final tujuan = (o['alamat_tujuan'] as String?)?.trim();
      return [
        Text(_makan ? 'Makanan Menuju Anda' : 'Menuju Tujuan Anda',
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: Warna.teks)),
        const SizedBox(height: 10),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Symbols.location_on_rounded, color: Warna.tenun, fill: 1, size: 20),
          const SizedBox(width: 6),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_makan ? 'Antar ke:' : 'Tujuan:', style: const TextStyle(fontSize: 12, color: Warna.redup)),
              Text((tujuan == null || tujuan.isEmpty) ? 'Titik di peta' : tujuan,
                  style: const TextStyle(fontWeight: FontWeight.w700, color: Warna.teks)),
            ]),
          ),
        ]),
        const Divider(height: 24),
        if (m == null)
          const LinearProgressIndicator()
        else
          Row(children: [
            _avatarMitra(m, 44),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(m.nama, style: const TextStyle(fontWeight: FontWeight.w800, color: Warna.teks)),
                Text(m.plat ?? '-', style: const TextStyle(fontSize: 12.5, color: Warna.redup)),
              ]),
            ),
            if (_kecepatan != null)
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text('${_kecepatan!.round()}',
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Warna.teks)),
                const Text('km/jam', style: TextStyle(fontSize: 11.5, color: Warna.redup)),
              ]),
          ]),
        const SizedBox(height: 14),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: Warna.navy,
            side: const BorderSide(color: Warna.garis),
            minimumSize: const Size.fromHeight(46),
          ),
          onPressed: _bagikanPerjalanan,
          icon: const Icon(Symbols.shield_person_rounded, fill: 1),
          label: const Text('Bagikan Perjalanan', style: TextStyle(fontWeight: FontWeight.w700)),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: Warna.tenun,
            side: const BorderSide(color: Warna.garis),
            minimumSize: const Size.fromHeight(46),
          ),
          onPressed: _bantuanDarurat,
          icon: const Icon(Symbols.sos_rounded, fill: 1),
          label: const Text('Bantuan Darurat', style: TextStyle(fontWeight: FontWeight.w700)),
        ),
        ...bawah,
      ];
    }

    // 5. Mitra ditemukan / sudah tiba
    return [
      if (s == 'dijemput')
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: const Color(0xFFE3F7EE), borderRadius: BorderRadius.circular(14)),
          child: Row(children: [
            const Icon(Symbols.where_to_vote_rounded, color: Color(0xFF0F9A5E), fill: 1),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _makan
                    ? 'Makanan sudah diambil mitra.'
                    : (o['layanan'] == 'ojek' || o['layanan'] == 'mobil'
                        ? 'Mitra sudah tiba — silakan naik.'
                        : 'Mitra sudah di lokasi.'),
                style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF0B6B47)),
              ),
            ),
          ]),
        ),
      if (m == null)
        const LinearProgressIndicator()
      else ...[
        Row(children: [
          _avatarMitra(m, 60),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${m.nama} (Mitra JSN)',
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Warna.teks)),
              const SizedBox(height: 2),
              Row(children: [
                const Icon(Symbols.star_rounded, size: 16, color: Color(0xFFF5B700), fill: 1),
                const SizedBox(width: 3),
                Text(
                    m.ratingRata == null
                        ? 'Mitra baru'
                        : '${m.ratingRata!.toStringAsFixed(1)} (${m.jumlahRating} ulasan)',
                    style: const TextStyle(fontSize: 13, color: Warna.teks)),
              ]),
              const SizedBox(height: 2),
              Text('${m.plat ?? '-'} • ${m.ringkasKendaraan}',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: Warna.redup)),
            ]),
          ),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Material(
            color: Warna.navy,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: m.noHp == null ? null : () => _buka('tel:+${m.noHp}'),
              child: const Padding(
                padding: EdgeInsets.all(12),
                child: Icon(Symbols.call_rounded, color: Colors.white, fill: 1),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Material(
              color: Warna.lautMuda,
              borderRadius: BorderRadius.circular(30),
              child: InkWell(
                borderRadius: BorderRadius.circular(30),
                onTap: m.noHp == null
                    ? null
                    : () => _buka('https://wa.me/${m.noHp}?text='
                        '${Uri.encodeComponent(s == 'dijemput' ? 'Halo kak, saya segera ke sana ya.' : 'Halo kak, saya menunggu di titik jemput ya.')}'),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Row(children: [
                    Icon(Symbols.chat_rounded, color: Warna.laut, fill: 1, size: 20),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text('Kirim pesan ke mitra…',
                          style: TextStyle(color: Warna.teks, fontWeight: FontWeight.w600)),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ]),
      ],
      const SizedBox(height: 12),
      _kartuRuteTarif(o),
      ...bawah,
    ];
  }

  Widget _avatarMitra(InfoMitra m, double ukuran) => GestureDetector(
        onTap: () => _lihatFoto(m),
        child: Container(
          width: ukuran,
          height: ukuran,
          padding: const EdgeInsets.all(2.5),
          decoration: const BoxDecoration(color: Warna.kuning, shape: BoxShape.circle),
          child: CircleAvatar(
            backgroundColor: Warna.lautMuda,
            backgroundImage: m.fotoUrl == null ? null : NetworkImage(m.fotoUrl!),
            child: m.fotoUrl != null
                ? null
                : Text(m.nama.isEmpty ? '?' : m.nama.characters.first.toUpperCase(),
                    style: TextStyle(color: Warna.laut, fontSize: ukuran * .38, fontWeight: FontWeight.w800)),
          ),
        ),
      );

  /// Bagikan posisi & identitas mitra lewat WhatsApp (ke keluarga / teman).
  void _bagikanPerjalanan() {
    final m = _mitra;
    final p = _posisiTampil ?? _jemput;
    final tujuan = (_order?['alamat_tujuan'] as String?)?.trim();
    final teks = [
      'Saya sedang dalam perjalanan dengan Jasa Suruh Nagi (JSN).',
      if (m != null) 'Mitra: ${m.nama} · ${m.plat ?? '-'} · ${m.ringkasKendaraan}',
      if (m?.noHp != null) 'HP mitra: +${m!.noHp}',
      if (tujuan != null && tujuan.isNotEmpty) 'Tujuan: $tujuan',
      if (p != null) 'Posisi sekarang: https://maps.google.com/?q=${p.latitude},${p.longitude}',
    ].join('\n');
    _buka('https://wa.me/?text=${Uri.encodeComponent(teks)}');
  }

  void _bantuanDarurat() => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (c) => SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text('Bantuan Darurat', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            ),
            ListTile(
              leading: const Icon(Symbols.emergency_rounded, color: Warna.tenun, fill: 1),
              title: const Text('Telepon 112'),
              subtitle: const Text('Layanan darurat (polisi, ambulans, pemadam)'),
              onTap: () => _buka('tel:112'),
            ),
            ListTile(
              leading: const Icon(Symbols.share_location_rounded, color: Warna.laut, fill: 1),
              title: const Text('Bagikan lokasi ke keluarga'),
              onTap: () {
                Navigator.pop(c);
                _bagikanPerjalanan();
              },
            ),
            if (AppConfig.waAdmin.isNotEmpty)
              ListTile(
                leading: const Icon(Symbols.support_agent_rounded, color: Warna.laut, fill: 1),
                title: const Text('Hubungi admin JSN'),
                onTap: () => _buka('https://wa.me/${AppConfig.waAdmin}?text='
                    '${Uri.encodeComponent('DARURAT — pesanan ${widget.orderId.substring(0, 8)}. Mohon bantuan.')}'),
              ),
          ]),
        ),
      );

  // ----- selesai: pembayaran -----
  List<Widget> _isiSelesai(Map<String, dynamic> o) {
    final tarif = ((o['tarif'] as num?) ?? 0) + _totalMakanan;
    final beli = o['layanan'] == 'beli';
    return [
      const Center(
        child: CircleAvatar(
          radius: 30,
          backgroundColor: Color(0xFFE3F7EE),
          child: Icon(Symbols.check_circle_rounded, color: Color(0xFF0F9A5E), size: 40, fill: 1),
        ),
      ),
      const SizedBox(height: 10),
      const Text('Pesanan selesai',
          textAlign: TextAlign.center, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
      const SizedBox(height: 4),
      Text('Silakan bayar tunai ke ${_mitra?.nama ?? 'mitra'}',
          textAlign: TextAlign.center, style: const TextStyle(color: Warna.redup)),
      const SizedBox(height: 16),
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: Warna.gradasi,
          borderRadius: BorderRadius.circular(22),
          boxShadow: [BoxShadow(color: Warna.laut.withValues(alpha: .3), blurRadius: 16, offset: const Offset(0, 6))],
        ),
        child: Column(
          children: [
            const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Symbols.payments_rounded, color: Colors.white, fill: 1, size: 20),
                SizedBox(width: 6),
                Text('TOTAL BAYAR TUNAI',
                    style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w800, letterSpacing: .8, fontSize: 12)),
              ],
            ),
            const SizedBox(height: 6),
            Text(rupiah(tarif),
                style: const TextStyle(color: Colors.white, fontSize: 36, fontWeight: FontWeight.w800)),
            if (beli)
              const Text('+ harga barang sesuai struk belanja',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
        child: Column(
          children: [
            _barisStruk('Layanan', namaLayanan[o['layanan']] ?? (_makan ? 'Makanan' : '${o['layanan']}')),
            if (_makan) ...[
              _barisStruk('Harga makanan', rupiah(_totalMakanan)),
              _barisStruk('Ongkos kirim', rupiah(o['tarif'] as num?)),
            ],
            if (o['jarak_km'] != null) _barisStruk('Jarak', teksJarak((o['jarak_km'] as num).toDouble())),
            if (_mitra != null) _barisStruk('Mitra', '${_mitra!.nama} · ${_mitra!.plat ?? '-'}'),
            _barisStruk('Metode', 'Tunai ke mitra'),
            _barisStruk('No. pesanan', widget.orderId.substring(0, 8).toUpperCase()),
          ],
        ),
      ),
      if (_sudahRating == false && o['mitra_id'] != null) ...[
        const SizedBox(height: 12),
        FormRating(
          judul: 'Bagaimana layanan ${_mitra?.nama ?? 'mitra'}?',
          petunjukKomentar: 'Ceritakan pengalaman Anda (boleh kosong)',
          onKirim: (nilai, komentar) => Api.kirimRating(
            orderId: widget.orderId,
            mitraId: o['mitra_id'] as String,
            nilai: nilai,
            komentar: komentar,
          ),
        ),
      ],
      const SizedBox(height: 14),
      FilledButton(
        onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst),
        child: const Text('Kembali ke beranda'),
      ),
    ];
  }

  // ----- 7. Selesai & rating (halaman penuh) -----
  static const _pilihanPujian = ['Ramah', 'Berkendara Aman', 'Tepat Waktu', 'Sesuai Rute', 'Bersih & Rapi'];

  Future<void> _selesaiDanKirim(Map<String, dynamic> o) async {
    final bisaUlas = _sudahRating == false && o['mitra_id'] != null;
    if (!bisaUlas) {
      Navigator.of(context).popUntil((r) => r.isFirst);
      return;
    }
    if (_bintang == 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Pilih bintang dulu (1–5).')));
      return;
    }
    setState(() => _kirimUlasan = true);
    try {
      final komentar = [
        if (_pujian.isNotEmpty) _pujian.join(', '),
        if (_ulasan.text.trim().isNotEmpty) _ulasan.text.trim(),
      ].join(' — ');
      await Api.kirimRating(
        orderId: widget.orderId,
        mitraId: o['mitra_id'] as String,
        nilai: _bintang,
        komentar: komentar.isEmpty ? null : komentar,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Terima kasih atas ulasan Anda!')));
      Navigator.of(context).popUntil((r) => r.isFirst);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal mengirim ulasan: $e')));
    } finally {
      if (mounted) setState(() => _kirimUlasan = false);
    }
  }

  Widget _halamanSelesai(Map<String, dynamic> o) {
    final total = ((o['tarif'] as num?) ?? 0) + _totalMakanan;
    final beli = o['layanan'] == 'beli';
    final perjalanan = o['layanan'] == 'ojek' || o['layanan'] == 'mobil';
    final bisaUlas = _sudahRating == false && o['mitra_id'] != null;
    final m = _mitra;
    return Column(children: [
      Container(
        width: double.infinity,
        color: const Color(0xFF1E5FD6),
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: const Text('Terima kasih sudah menggunakan JSN!',
            textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
      ),
      Expanded(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 14, offset: Offset(0, 4))],
              ),
              child: Column(children: [
                const Icon(Symbols.check_circle_rounded, color: Color(0xFF1F9D61), size: 54),
                const SizedBox(height: 8),
                Text(perjalanan ? 'Perjalanan Selesai' : 'Pesanan Selesai',
                    style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: Warna.teks)),
                const SizedBox(height: 6),
                const Text('Total dibayar:', style: TextStyle(color: Warna.redup)),
                Text(rupiah(total), style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: Warna.teks)),
                if (beli)
                  const Text('+ harga barang sesuai struk', style: TextStyle(color: Warna.redup, fontSize: 12.5)),
                const SizedBox(height: 2),
                const Text('Metode: Tunai', style: TextStyle(color: Warna.redup, fontSize: 12.5)),
                const SizedBox(height: 10),
                Theme(
                  data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: const Text('Rincian pesanan', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                    children: [
                      _barisStruk('Layanan', namaLayanan[o['layanan']] ?? '${o['layanan']}'),
                      if (_makan) ...[
                        _barisStruk('Harga makanan', rupiah(_totalMakanan)),
                        _barisStruk('Ongkos kirim', rupiah(o['tarif'] as num?)),
                      ],
                      if (o['jarak_km'] != null) _barisStruk('Jarak', teksJarak((o['jarak_km'] as num).toDouble())),
                      if (m != null) _barisStruk('Mitra', '${m.nama} · ${m.plat ?? '-'}'),
                      _barisStruk('No. pesanan', '#JSN-${widget.orderId.substring(0, 6).toUpperCase()}'),
                    ],
                  ),
                ),
              ]),
            ),
            if (_makan) ...[
              const SizedBox(height: 14),
              FormUlasanToko(orderId: widget.orderId, namaToko: '${o['alamat_jemput'] ?? 'toko'}'.split(' · ').first),
            ],
            if (bisaUlas) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 14, offset: Offset(0, 4))],
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    if (m != null) ...[_avatarMitra(m, 56), const SizedBox(width: 12)],
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(
                            perjalanan
                                ? 'Bagaimana perjalanan bersama ${m?.nama ?? 'mitra'}?'
                                : 'Bagaimana layanan ${m?.nama ?? 'mitra'}?',
                            style: const TextStyle(fontWeight: FontWeight.w800, color: Warna.teks)),
                        const SizedBox(height: 6),
                        Row(children: [
                          for (var i = 1; i <= 5; i++)
                            GestureDetector(
                              onTap: () {
                                HapticFeedback.selectionClick();
                                setState(() => _bintang = i);
                              },
                              child: Padding(
                                padding: const EdgeInsets.only(right: 4),
                                child: Icon(Symbols.star_rounded,
                                    size: 34,
                                    fill: i <= _bintang ? 1 : 0,
                                    color: i <= _bintang ? const Color(0xFFF5B700) : Warna.garis),
                              ),
                            ),
                        ]),
                      ]),
                    ),
                  ]),
                  const SizedBox(height: 12),
                  const Text('Komentar:', style: TextStyle(fontWeight: FontWeight.w700, color: Warna.teks)),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final k in _pilihanPujian)
                      FilterChip(
                        label: Text(k),
                        selected: _pujian.contains(k),
                        showCheckmark: false,
                        selectedColor: Warna.lautMuda,
                        side: BorderSide(color: _pujian.contains(k) ? Warna.laut : Warna.garis),
                        onSelected: (v) => setState(() => v ? _pujian.add(k) : _pujian.remove(k)),
                      ),
                  ]),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _ulasan,
                    minLines: 3,
                    maxLines: 5,
                    maxLength: 300,
                    decoration: const InputDecoration(
                      hintText: 'Tulis ulasan untuk mitra…',
                      filled: true,
                      fillColor: Colors.white,
                    ),
                  ),
                ]),
              ),
            ],
          ],
        ),
      ),
      SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF0B3C8C),
              minimumSize: const Size.fromHeight(52),
            ),
            onPressed: _kirimUlasan ? null : () => _selesaiDanKirim(o),
            child: _kirimUlasan
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                : Text(bisaUlas ? 'Selesai & Kirim Ulasan' : 'Kembali ke beranda',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          ),
        ),
      ),
    ]);
  }

  List<Widget> _isiBatal(Map<String, dynamic> o) => [
        const Center(
          child: CircleAvatar(
            radius: 30,
            backgroundColor: Color(0xFFFBE7E7),
            child: Icon(Symbols.cancel_rounded, color: Warna.tenun, size: 40, fill: 1),
          ),
        ),
        const SizedBox(height: 10),
        Text(o['status_merchant'] == 'ditolak' ? 'Pesanan ditolak toko' : 'Pesanan dibatalkan',
            textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        if (o['status_merchant'] == 'ditolak' && (o['alasan_merchant'] as String?) != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('Alasan: ${o['alasan_merchant']}',
                textAlign: TextAlign.center, style: const TextStyle(color: Warna.redup)),
          ),
        const SizedBox(height: 16),
        _kartuRute(o),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst),
          child: const Text('Kembali ke beranda'),
        ),
      ];

  // ----- komponen panel -----
  Widget _kartuItem() => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Row(children: [
            Icon(Symbols.restaurant_rounded, size: 18, color: Warna.tenun, fill: 1),
            SizedBox(width: 6),
            Text('Pesanan makanan', style: TextStyle(fontWeight: FontWeight.w800)),
          ]),
          const SizedBox(height: 8),
          if (_items.isEmpty) const LinearProgressIndicator(),
          for (final i in _items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${i['jumlah']}x', style: const TextStyle(fontWeight: FontWeight.w800, color: Warna.laut)),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${i['nama']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                    if (teksOpsiItem(i).isNotEmpty)
                      Text(teksOpsiItem(i), style: const TextStyle(fontSize: 12, color: Warna.laut)),
                    if ((i['catatan'] as String?)?.isNotEmpty == true)
                      Text('${i['catatan']}', style: const TextStyle(fontSize: 12, color: Warna.redup)),
                  ]),
                ),
                Text(rupiah(((i['harga'] as num?) ?? 0) * ((i['jumlah'] as num?) ?? 0))),
              ]),
            ),
        ]),
      );

  Widget _kartuRute(Map<String, dynamic> o) {
    final jemput = (o['alamat_jemput'] as String?)?.trim();
    final tujuan = (o['alamat_tujuan'] as String?)?.trim();
    final catatan = (o['catatan'] as String?)?.trim();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _barisTitik(Warna.laut, 'Titik jemput', (jemput == null || jemput.isEmpty) ? 'Titik di peta' : jemput,
              garis: _tujuan != null),
          if (_tujuan != null)
            _barisTitik(Warna.tenun, 'Tujuan', (tujuan == null || tujuan.isEmpty) ? 'Titik di peta' : tujuan),
          if (catatan != null && catatan.isNotEmpty) ...[
            const Divider(height: 20),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Symbols.sticky_note_2_rounded, size: 18, color: Warna.redup),
                const SizedBox(width: 8),
                Expanded(child: Text(catatan, style: const TextStyle(color: Warna.teks))),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _barisTitik(Color warna, String judul, String isi, {bool garis = false}) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 18,
            child: Column(
              children: [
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
                  Expanded(
                    child: Container(width: 2, margin: const EdgeInsets.symmetric(vertical: 3), color: Warna.garis),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: garis ? 14 : 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(judul, style: const TextStyle(fontSize: 12, color: Warna.redup)),
                  Text(isi, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Warna.teks)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _kartuTarif(Map<String, dynamic> o) {
    final beli = o['layanan'] == 'beli';
    final total = ((o['tarif'] as num?) ?? 0) + _totalMakanan;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: Warna.kuningMuda, borderRadius: BorderRadius.circular(12)),
            child: const Icon(Symbols.payments_rounded, color: Color(0xFFB98500), fill: 1),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Tunai ke mitra', style: TextStyle(fontWeight: FontWeight.w700)),
                Text(
                    beli
                        ? 'Belum termasuk harga barang'
                        : _makan
                            ? 'Makanan ${rupiah(_totalMakanan)} + ongkir ${rupiah(o['tarif'] as num?)}'
                            : 'Bayar saat pesanan selesai',
                    style: const TextStyle(fontSize: 12, color: Warna.redup)),
              ],
            ),
          ),
          Text(rupiah(total), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }

  Widget _kartuMitra(InfoMitra m) {
    final segar = m.posisi == null ? null : 'Lokasi diperbarui otomatis';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => _lihatFoto(m),
            child: Container(
              width: 58,
              height: 58,
              padding: const EdgeInsets.all(2.5),
              decoration: const BoxDecoration(gradient: Warna.gradasi, shape: BoxShape.circle),
              child: CircleAvatar(
                backgroundColor: Warna.lautMuda,
                backgroundImage: m.fotoUrl == null ? null : NetworkImage(m.fotoUrl!),
                child: m.fotoUrl != null
                    ? null
                    : Text(
                        m.nama.isEmpty ? '?' : m.nama.characters.first.toUpperCase(),
                        style: const TextStyle(color: Warna.laut, fontSize: 22, fontWeight: FontWeight.w800),
                      ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(m.nama, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                      decoration: BoxDecoration(color: Warna.navy, borderRadius: BorderRadius.circular(6)),
                      child: Text(m.plat ?? '-',
                          style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(m.ringkasKendaraan,
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Warna.redup)),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                LabelRating(rata: m.ratingRata, jumlah: m.jumlahRating),
                if (segar != null) Text(segar, style: const TextStyle(fontSize: 11, color: Warna.redup)),
              ],
            ),
          ),
          if (m.noHp != null) ...[
            _tombolBulat(Symbols.call_rounded, 'Telepon', () => _buka('tel:+${m.noHp}')),
            const SizedBox(width: 6),
            _tombolBulat(Symbols.chat_rounded, 'WhatsApp', () => _buka('https://wa.me/${m.noHp}')),
          ],
        ],
      ),
    );
  }

  /// Foto & identitas mitra ukuran besar (untuk mencocokkan wajah dan plat saat dijemput).
  void _lihatFoto(InfoMitra m) {
    showDialog<void>(
      context: context,
      builder: (c) => Dialog(
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (m.fotoUrl != null) AspectRatio(aspectRatio: 1, child: Image.network(m.fotoUrl!, fit: BoxFit.cover)),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(children: [
                Text(m.nama, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                  decoration: BoxDecoration(
                    border: Border.all(color: Warna.teks, width: 2.5),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(m.plat ?? '-',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: 1.5)),
                ),
                const SizedBox(height: 6),
                Text(
                    [m.jenis, if (m.merk != null) m.merk!, if (m.warna != null) m.warna!, if (m.tahun != null) '${m.tahun}']
                        .join(' · '),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.w700, color: Warna.teks)),
                if (m.kelengkapan.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 6, children: [
                    for (final k in m.kelengkapan)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(color: Warna.lautMuda, borderRadius: BorderRadius.circular(99)),
                        child: Text(k, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Warna.navy)),
                      ),
                  ]),
                ],
                const SizedBox(height: 8),
                const Text('Cocokkan wajah, plat & kendaraan sebelum naik',
                    textAlign: TextAlign.center, style: TextStyle(color: Warna.redup)),
              ]),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tombolBulat(IconData ikon, String tip, VoidCallback onTap) => Tooltip(
        message: tip,
        child: Material(
          color: Warna.lautMuda,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Icon(ikon, color: Warna.laut, fill: 1),
            ),
          ),
        ),
      );

  Widget _barisStruk(String kiri, String kanan) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Text(kiri, style: const TextStyle(color: Warna.redup)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(kanan,
                  textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w700, color: Warna.teks)),
            ),
          ],
        ),
      );
}

/// Empat tahap perjalanan dengan ikon.
class _Tahapan extends StatelessWidget {
  final String status;
  const _Tahapan({required this.status});

  static const _tahap = [
    ('diterima', 'Diterima', Symbols.how_to_reg_rounded),
    ('dijemput', 'Dijemput', Symbols.hail_rounded),
    ('dalam_perjalanan', 'Perjalanan', Symbols.route_rounded),
    ('selesai', 'Selesai', Symbols.flag_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    final idx = _tahap.indexWhere((t) => t.$1 == status);
    return Row(
      children: [
        for (var i = 0; i < _tahap.length; i++) ...[
          Expanded(
            child: Column(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    gradient: i <= idx ? Warna.gradasi : null,
                    color: i <= idx ? null : Colors.white,
                    shape: BoxShape.circle,
                    border: i <= idx ? null : Border.all(color: Warna.garis, width: 2),
                  ),
                  child: Icon(_tahap[i].$3, size: 19, fill: 1, color: i <= idx ? Colors.white : Warna.redup),
                ),
                const SizedBox(height: 4),
                Text(_tahap[i].$2,
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: i == idx ? FontWeight.w800 : FontWeight.w500,
                        color: i <= idx ? Warna.teks : Warna.redup)),
              ],
            ),
          ),
          if (i < _tahap.length - 1)
            Expanded(
              child: Container(
                height: 3,
                margin: const EdgeInsets.only(bottom: 18),
                decoration: BoxDecoration(
                  color: i < idx ? Warna.laut : Warna.garis,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
        ],
      ],
    );
  }
}

/// Jam perkiraan tiba (WITA = jam HP).
class _JamTiba extends StatelessWidget {
  final int menit;
  const _JamTiba({required this.menit});

  @override
  Widget build(BuildContext context) {
    final t = DateTime.now().add(Duration(minutes: menit));
    final jam = '${t.hour.toString().padLeft(2, '0')}.${t.minute.toString().padLeft(2, '0')}';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: Warna.lautMuda, borderRadius: BorderRadius.circular(14)),
      child: Column(
        children: [
          const Text('Tiba', style: TextStyle(fontSize: 11, color: Warna.laut, fontWeight: FontWeight.w700)),
          Text(jam, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Warna.navy)),
        ],
      ),
    );
  }
}

class _TitikBerdenyut extends StatefulWidget {
  const _TitikBerdenyut();

  @override
  State<_TitikBerdenyut> createState() => _TitikBerdenyutState();
}

class _TitikBerdenyutState extends State<_TitikBerdenyut> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: Tween(begin: .35, end: 1.0).animate(_c),
        child: Container(
          width: 12,
          height: 12,
          decoration: const BoxDecoration(color: Warna.laut, shape: BoxShape.circle),
        ),
      );
}

class _LegendaLaluLintas extends StatelessWidget {
  const _LegendaLaluLintas();

  @override
  Widget build(BuildContext context) {
    Widget warna(Color c, String t) => Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 14, height: 4, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(9))),
          const SizedBox(width: 4),
          Text(t, style: const TextStyle(fontSize: 11)),
          const SizedBox(width: 8),
        ]);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 8)],
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Symbols.traffic_rounded, size: 16, fill: 1),
        const SizedBox(width: 6),
        warna(const Color(0xFF2EB82E), 'Lancar'),
        warna(const Color(0xFFF5A623), 'Padat'),
        warna(const Color(0xFFD0021B), 'Macet'),
      ]),
    );
  }
}
