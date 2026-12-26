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
  int get _totalMakanan => (_order?['total_makanan'] as num?)?.toInt() ?? 0;

  bool _petaSiap = false;
  bool _ikutiKamera = true;
  bool? _sudahRating;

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
        'selesai' => 'Pesanan selesai. Silakan bayar tunai ke mitra.',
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
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        leading: Padding(
          padding: const EdgeInsets.all(6),
          child: IconButton.filled(
            style: IconButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Warna.teks),
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Symbols.arrow_back_rounded),
          ),
        ),
      ),
      body: o == null
          ? const Center(child: CircularProgressIndicator())
          : Stack(
              children: [
                Positioned.fill(child: _petaLacak()),
                if (!_ikutiKamera)
                  Positioned(
                    right: 16,
                    top: MediaQuery.paddingOf(context).top + 64,
                    child: FloatingActionButton.small(
                      heroTag: 'pusat',
                      backgroundColor: Colors.white,
                      onPressed: () {
                        setState(() => _ikutiKamera = true);
                        _arahkanKamera();
                      },
                      child: const Icon(Symbols.center_focus_strong_rounded, color: Warna.laut),
                    ),
                  ),
                if (AppConfig.tomtomKey.isNotEmpty && (_status == 'diterima' || _status == 'dalam_perjalanan'))
                  Positioned(left: 16, top: MediaQuery.paddingOf(context).top + 64, child: const _LegendaLaluLintas()),
                Align(alignment: Alignment.bottomCenter, child: _panel(o)),
              ],
            ),
    );
  }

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
                  pakaiMobil(lay) ? markerMobil(p, pickup: lay == 'pickup', utama: true) : markerMotor(p, keKiri: kiri),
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
  List<Widget> _isiMenunggu(Map<String, dynamic> o) {
    final detik = DateTime.now().difference(_mulaiCari).inSeconds;
    return [
      Row(
        children: [
          const _TitikBerdenyut(),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
                !_makan
                    ? 'Mencari mitra terdekat…'
                    : switch (o['status_merchant']) {
                        'baru' => 'Menunggu toko menerima…',
                        'siap' => 'Makanan siap · mencari mitra…',
                        _ => 'Toko menyiapkan makanan…',
                      },
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Warna.teks)),
          ),
        ],
      ),
      const SizedBox(height: 6),
      Text(
        _makan && o['status_merchant'] == 'baru'
            ? 'Pesanan sudah dikirim ke toko. Setelah toko menerima, kami carikan mitra pengantar.'
            : _sekitar.isEmpty
                ? 'Belum terlihat mitra aktif di dekat Anda. Kami terus mencari.'
                : '${_sekitar.length} mitra aktif di sekitar. Pesanan ditawarkan ke yang terdekat dulu.',
        style: const TextStyle(color: Warna.redup),
      ),
      const SizedBox(height: 12),
      ClipRRect(
        borderRadius: BorderRadius.circular(99),
        child: const LinearProgressIndicator(minHeight: 6, backgroundColor: Warna.lautMuda),
      ),
      const SizedBox(height: 6),
      Text('Sudah mencari ${detik ~/ 60 > 0 ? '${detik ~/ 60} mnt ' : ''}${detik % 60} dtk',
          style: const TextStyle(fontSize: 12, color: Warna.redup)),
      const SizedBox(height: 16),
      if (_makan) ...[_kartuItem(), const SizedBox(height: 12)],
      _kartuRute(o),
      const SizedBox(height: 12),
      _kartuTarif(o),
      const SizedBox(height: 12),
      if (!_makan || o['status_merchant'] == 'baru')
      OutlinedButton.icon(
        style: OutlinedButton.styleFrom(foregroundColor: Warna.tenun, side: const BorderSide(color: Warna.tenun)),
        onPressed: _batal,
        icon: const Icon(Symbols.close_rounded),
        label: const Text('Batalkan pencarian'),
      ),
    ];
  }

  // ----- diterima / dijemput / dalam_perjalanan -----
  List<Widget> _isiBerjalan(Map<String, dynamic> o, String s) {
    final r = _rute;
    final judul = switch (s) {
      'diterima' => _makan ? 'Mitra menuju toko' : 'Mitra menuju lokasi Anda',
      'dijemput' => _makan
          ? 'Makanan sudah diambil mitra'
          : (o['layanan'] == 'ojek' || o['layanan'] == 'mobil' ? 'Mitra sudah tiba — silakan naik' : 'Mitra sudah di lokasi'),
      _ => 'Dalam perjalanan ke tujuan',
    };
    final sub = r == null
        ? (s == 'dijemput' ? 'Siap berangkat' : 'Menghitung rute…')
        : s == 'diterima'
            ? '${_makan ? 'Sampai di toko' : 'Tiba'} sekitar ${teksMenit(r.menit)} · ${teksJarak(r.jarakKm)}'
            : 'Sampai tujuan sekitar ${teksMenit(r.menit)} · sisa ${teksJarak(r.jarakKm)}';
    return [
      Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(judul, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Warna.teks)),
                const SizedBox(height: 2),
                Text(sub, style: const TextStyle(color: Warna.laut, fontWeight: FontWeight.w700)),
              ],
            ),
          ),
          if (r != null && s != 'dijemput') _JamTiba(menit: r.menit),
        ],
      ),
      if (r != null && !r.dariJalan)
        const Padding(
          padding: EdgeInsets.only(top: 4),
          child: Text('Perkiraan kasar (rute jalan belum tersedia).',
              style: TextStyle(fontSize: 12, color: Warna.redup)),
        ),
      const SizedBox(height: 14),
      _Tahapan(status: s),
      const SizedBox(height: 14),
      if (_mitra != null) _kartuMitra(_mitra!) else const LinearProgressIndicator(),
      const SizedBox(height: 12),
      if (_makan) ...[_kartuItem(), const SizedBox(height: 12)],
      _kartuRute(o),
      const SizedBox(height: 12),
      _kartuTarif(o),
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
  }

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
