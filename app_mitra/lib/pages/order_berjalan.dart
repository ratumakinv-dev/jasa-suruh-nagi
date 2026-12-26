import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../config.dart';
import '../services/api.dart';
import '../services/lokasi.dart';
import '../services/rute.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/kartu_tawaran.dart' show TombolUtama;
import '../widgets/peta_mitra.dart';

/// Layar order berjalan penuh: Menuju titik jemput → Sudah di titik jemput → Navigasi pengantaran.
class OrderBerjalan extends StatefulWidget {
  final OrderAktif order;
  final bool proses;
  final int orderLain;
  final Future<void> Function(String status) onUbahStatus;
  /// Order makanan: tandai sudah diambil dengan kode 4 digit dari toko.
  final Future<bool> Function(String kode) onAmbilMakanan;
  final VoidCallback onLepas;
  final void Function(String url) onBuka;
  const OrderBerjalan({
    super.key,
    required this.order,
    required this.proses,
    required this.onUbahStatus,
    required this.onAmbilMakanan,
    required this.onLepas,
    required this.onBuka,
    this.orderLain = 0,
  });

  @override
  State<OrderBerjalan> createState() => _OrderBerjalanState();
}

class _OrderBerjalanState extends State<OrderBerjalan> {
  final _peta = MapController();
  RuteMitra? _rute;
  LatLng? _ruteDari;
  String? _ruteUntuk; // status saat rute dihitung
  Timer? _ulang;
  bool _petaSiap = false;

  OrderAktif get o => widget.order;
  LatLng get _jemput => LatLng(o.jemputLat, o.jemputLng);
  LatLng? get _tujuan => o.tujuanLat == null ? null : LatLng(o.tujuanLat!, o.tujuanLng!);
  LatLng? get _saya {
    final p = LayananLokasi.posisi.value;
    return p == null ? null : LatLng(p.latitude, p.longitude);
  }

  @override
  void initState() {
    super.initState();
    LayananLokasi.posisi.addListener(_posisiBaru);
    if (LayananLokasi.posisi.value == null) LayananLokasi.segarkanPosisi();
    _ulang = Timer.periodic(const Duration(seconds: 45), (_) => _hitungRute(paksa: true));
    _hitungRute();
  }

  @override
  void didUpdateWidget(OrderBerjalan lama) {
    super.didUpdateWidget(lama);
    if (lama.order.status != o.status || lama.order.id != o.id) _hitungRute(paksa: true, sesuaikan: true);
  }

  @override
  void dispose() {
    LayananLokasi.posisi.removeListener(_posisiBaru);
    _ulang?.cancel();
    super.dispose();
  }

  void _posisiBaru() {
    if (!mounted) return;
    setState(() {}); // gerakkan titik saya
    final s = _saya, d = _ruteDari;
    if (s != null && (d == null || jarakMeter(s, d) > 80)) _hitungRute();
  }

  /// Rute dihitung ulang hanya bila status berubah, posisi pindah > 80 m, atau tiap 45 detik.
  Future<void> _hitungRute({bool paksa = false, bool sesuaikan = false}) async {
    final status = o.status;
    final LatLng dari;
    final LatLng? ke;
    if (status == 'dijemput') {
      dari = _jemput; // pratinjau rute antar
      ke = _tujuan;
    } else {
      dari = _saya ?? _jemput;
      ke = status == 'dalam_perjalanan' ? _tujuan : _jemput;
    }
    if (ke == null) return;
    if (!paksa && _ruteUntuk == status && _ruteDari != null && jarakMeter(_ruteDari!, dari) < 80) return;
    final pertama = _rute == null || _ruteUntuk != status;
    _ruteDari = dari;
    _ruteUntuk = status;
    final r = await cariRuteMitra(dari, ke);
    if (!mounted || o.status != status) return;
    setState(() => _rute = r);
    if (pertama || sesuaikan) _pasKamera();
  }

  void _pasKamera() {
    if (!_petaSiap) return;
    final saya = _saya, tujuan = _tujuan;
    final titik = <LatLng>[
      ...?_rute?.titik,
      if (saya != null) saya,
      _jemput,
      if (o.status != 'diterima' && tujuan != null) tujuan,
    ];
    if (titik.length < 2) return;
    try {
      _peta.fitCamera(CameraFit.coordinates(
        coordinates: titik,
        padding: EdgeInsets.fromLTRB(40, MediaQuery.paddingOf(context).top + 150, 40, 330),
        maxZoom: 17,
      ));
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final atas = MediaQuery.paddingOf(context).top;
    final status = o.status;
    return Scaffold(
      backgroundColor: Warna.pasir,
      body: Stack(
        children: [
          Positioned.fill(child: _petaRute()),
          Positioned(
            left: 16,
            right: 16,
            top: atas + 10,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _kartuAtas(),
              if (status == 'dalam_perjalanan' && _rute?.berikut != null) ...[
                const SizedBox(height: 8),
                _kartuBelok(_rute!),
              ],
              if (widget.orderLain > 0) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(color: Warna.kuning, borderRadius: BorderRadius.circular(99)),
                    child: Text('+${widget.orderLain} order lain menunggu',
                        style: const TextStyle(fontWeight: FontWeight.w800, color: Warna.navy, fontSize: 12)),
                  ),
                ),
              ],
            ]),
          ),
          Positioned(
            right: 16,
            bottom: 340,
            child: TombolPeta(ikon: Symbols.my_location_rounded, onTap: () => _hitungRute(paksa: true, sesuaikan: true)),
          ),
          Align(alignment: Alignment.bottomCenter, child: _panelBawah()),
        ],
      ),
    );
  }

  // ---------------- Peta ----------------
  Widget _petaRute() {
    final saya = _saya;
    final p = LayananLokasi.posisi.value;
    final status = o.status;
    final tujuan = _tujuan;
    return FlutterMap(
      mapController: _peta,
      options: MapOptions(
        initialCenter: saya ?? _jemput,
        initialZoom: 15,
        interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
        onMapReady: () {
          _petaSiap = true;
          _pasKamera();
        },
      ),
      children: [
        lapisanPeta(),
        if (_rute != null) PolylineLayer(polylines: [garisRute(_rute!.titik, putus: !_rute!.dariJalan)]),
        MarkerLayer(markers: [
          if (status != 'dalam_perjalanan')
            penandaPin(
              _jemput,
              status == 'dijemput'
                  ? const PinLabel(isi: 'Jemput di sini', gelap: true)
                  : PinLabel(judul: o.makan ? 'Ambil di:' : 'Jemput:', isi: o.makan ? (o.merchantNama ?? 'Toko') : _singkat(o.alamatJemput)),
            ),
          if (tujuan != null && status == 'dalam_perjalanan')
            penandaPin(tujuan, PinLabel(isi: _singkat(o.alamatTujuan))),
          if (tujuan != null && status == 'dijemput')
            Marker(
              point: tujuan,
              width: 34,
              height: 34,
              alignment: Alignment.topCenter,
              child: const Icon(Symbols.location_on_rounded, color: Warna.tenun, size: 34, fill: 1),
            ),
          if (saya != null && status != 'dijemput')
            Marker(
              point: saya,
              width: 110,
              height: 110,
              child: TitikSaya(navigasi: status == 'dalam_perjalanan', arah: p?.heading ?? 0),
            ),
        ]),
        if (status == 'dijemput')
          MarkerLayer(markers: [
            Marker(
              point: _jemput,
              width: 150,
              height: 52,
              alignment: const Alignment(0, 2.2),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 6)],
                  ),
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Pelanggan:', style: TextStyle(fontSize: 10, color: Warna.redup)),
                    Text(o.pelangganNama,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Warna.teks)),
                  ]),
                ),
              ),
            ),
          ]),
        atribusiPeta,
      ],
    );
  }

  static String _singkat(String? a) {
    final s = (a ?? '').trim();
    if (s.isEmpty) return 'Titik di peta';
    return s.split(',').first.trim();
  }

  // ---------------- Kartu atas ----------------
  Widget _kartuAtas() {
    final r = _rute;
    final (IconData ikon, String judul, String? sub) = switch (o.status) {
      'diterima' => (
          Symbols.location_on_rounded,
          o.makan ? 'Menuju Toko' : 'Menuju Titik Jemput',
          r == null ? 'Menghitung rute…' : '• Tiba dalam ${r.menit} mnt · ${r.teksJarak}',
        ),
      'dijemput' => (
          Symbols.where_to_vote_rounded,
          o.makan ? 'Makanan Sudah Diambil' : 'Sudah di Titik Jemput',
          r == null ? null : '• Perjalanan ${r.teksJarak} · ± ${r.menit} mnt',
        ),
      _ => (
          o.makan || o.layanan == 'antar' || o.layanan == 'beli' ? Symbols.package_2_rounded : Symbols.directions_walk_rounded,
          o.makan || o.layanan == 'antar' || o.layanan == 'beli' ? 'Mengantar Pesanan' : 'Mengantar Penumpang',
          r == null ? 'Menghitung rute…' : '• ${r.teksJarak} • ${r.menit} mnt',
        ),
    };
    return KartuMelayang(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Row(children: [
        Icon(ikon, color: Warna.laut, size: 26, fill: 1),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(judul, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Warna.teks)),
            if (sub != null) Text(sub, style: const TextStyle(color: Warna.redup, fontSize: 13)),
          ]),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(color: Warna.lautMuda, borderRadius: BorderRadius.circular(8)),
          child: Text(namaLayanan[o.layanan] ?? o.layanan,
              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Warna.laut)),
        ),
      ]),
    );
  }

  Widget _kartuBelok(RuteMitra r) {
    final l = r.berikut!;
    final ikon = switch (l.arah) {
      'left' || 'sharp left' => Symbols.turn_left_rounded,
      'right' || 'sharp right' => Symbols.turn_right_rounded,
      'slight left' => Symbols.turn_slight_left_rounded,
      'slight right' => Symbols.turn_slight_right_rounded,
      'uturn' => Symbols.u_turn_left_rounded,
      _ => l.jenis == 'arrive' ? Symbols.sports_score_rounded : Symbols.straight_rounded,
    };
    final m = r.meterKeBerikut ?? 0;
    final dalam = m < 1000 ? '${(m / 10).round() * 10} m' : '${(m / 1000).toStringAsFixed(1)} km';
    return KartuMelayang(
      warna: Warna.navy,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: Row(children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: .14), borderRadius: BorderRadius.circular(10)),
          child: Icon(ikon, color: Colors.white, size: 26),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(l.kalimat,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15)),
            Text('dalam $dalam', style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
          ]),
        ),
      ]),
    );
  }

  // ---------------- Panel bawah ----------------
  Widget _panelBawah() {
    final bawah = MediaQuery.paddingOf(context).bottom;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(16, 10, 16, 12 + bawah),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [BoxShadow(color: Color(0x26000000), blurRadius: 18, offset: Offset(0, -4))],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(color: Warna.garis, borderRadius: BorderRadius.circular(4)),
            ),
          ),
          _barisPelanggan(),
          const SizedBox(height: 12),
          ...switch (o.status) {
            'diterima' => _panelMenujuJemput(),
            'dijemput' => _panelDiJemput(),
            _ => _panelMengantar(),
          },
        ],
      ),
    );
  }

  Widget _barisPelanggan() {
    final inisial = o.pelangganNama.trim().isEmpty ? '?' : o.pelangganNama.trim().characters.first.toUpperCase();
    return Row(children: [
      CircleAvatar(
        radius: 22,
        backgroundColor: Warna.lautMuda,
        child: Text(inisial, style: const TextStyle(fontWeight: FontWeight.w800, color: Warna.laut, fontSize: 18)),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Pelanggan:', style: TextStyle(fontSize: 12, color: Warna.redup)),
          Text(o.pelangganNama,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Warna.teks)),
        ]),
      ),
      if (o.pelangganHp != null) ...[
        _bulat(Symbols.call_rounded, 'Telepon', () => widget.onBuka('tel:+${o.pelangganHp}')),
        const SizedBox(width: 8),
        _bulat(Symbols.chat_rounded, 'Chat WhatsApp', () => widget.onBuka('https://wa.me/${o.pelangganHp}')),
      ],
    ]);
  }

  Widget _bulat(IconData ikon, String tip, VoidCallback onTap) => Tooltip(
        message: tip,
        child: Material(
          color: Warna.navy,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: Padding(padding: const EdgeInsets.all(10), child: Icon(ikon, color: Colors.white, size: 20, fill: 1)),
          ),
        ),
      );

  List<Widget> _panelMenujuJemput() {
    final catatan = (o.catatan ?? '').trim();
    return [
      if (o.makan) ...[_infoMakanan(), const SizedBox(height: 10)],
      if (catatan.isNotEmpty) ...[
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(color: Warna.pasir, borderRadius: BorderRadius.circular(12)),
          child: Row(children: [
            const Icon(Symbols.format_quote_rounded, color: Warna.redup, size: 18),
            const SizedBox(width: 6),
            Expanded(
              child: Text('"$catatan"',
                  style: const TextStyle(fontStyle: FontStyle.italic, color: Warna.teks, fontSize: 13.5)),
            ),
          ]),
        ),
        const SizedBox(height: 10),
      ],
      OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(46),
          foregroundColor: Warna.navy,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        onPressed: () => _navigasi(_jemput),
        icon: const Icon(Symbols.navigation_rounded, fill: 1, size: 20),
        label: const Text('Navigasi (Google Maps)'),
      ),
      const SizedBox(height: 10),
      TombolUtama(
        label: o.makan ? 'AMBIL MAKANAN (KODE TOKO)' : 'SAYA SUDAH SAMPAI',
        memuat: widget.proses,
        onPressed: widget.proses ? null : _sampaiJemput,
      ),
      TextButton(
        onPressed: widget.proses ? null : widget.onLepas,
        child: const Text('Lepas order', style: TextStyle(color: Warna.tenun)),
      ),
    ];
  }

  Future<void> _sampaiJemput() async {
    if (o.makan) {
      await _masukkanKode();
      return;
    }
    HapticFeedback.mediumImpact();
    await widget.onUbahStatus('dijemput');
  }

  /// Minta kode pengambilan 4 digit yang ditunjukkan kasir toko.
  Future<void> _masukkanKode() async {
    final c = TextEditingController();
    final kode = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Kode pengambilan'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
            o.statusMerchant == 'siap'
                ? 'Minta kode 4 digit ke kasir ${o.merchantNama ?? 'toko'}, lalu ketik di sini.'
                : 'Makanan belum ditandai siap oleh toko. Minta kode 4 digit ke kasir saat makanan diserahkan.',
            style: const TextStyle(color: Warna.redup),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: c,
            autofocus: true,
            keyboardType: TextInputType.number,
            maxLength: 4,
            textAlign: TextAlign.center,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: 10),
            decoration: const InputDecoration(hintText: '••••', counterText: ''),
            onSubmitted: (v) => Navigator.pop(d, v),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(d, c.text), child: const Text('Konfirmasi')),
        ],
      ),
    );
    if (kode == null) return;
    if (kode.trim().length != 4) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Kode harus 4 digit.')));
      return;
    }
    HapticFeedback.mediumImpact();
    await widget.onAmbilMakanan(kode.trim());
  }

  List<Widget> _panelDiJemput() => [
        _titik(Warna.laut, o.makan ? 'Ambil di:' : 'Jemput:', o.makan ? (o.merchantNama ?? 'Toko') : o.alamatJemput, garis: true),
        _titik(Warna.tenun, 'Tujuan:', o.alamatTujuan),
        const Divider(height: 18, color: Warna.garis),
        Row(children: [
          const Icon(Symbols.payments_rounded, color: Warna.redup, size: 20),
          const SizedBox(width: 8),
          const Text('Metode: ', style: TextStyle(color: Warna.redup)),
          const Text('Tunai', style: TextStyle(fontWeight: FontWeight.w800, color: Warna.teks)),
          const Spacer(),
          Text(rupiah(o.totalBayar), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Warna.teks)),
        ]),
        const SizedBox(height: 14),
        GeserUntuk(
          label: 'GESER UNTUK\nMULAI PERJALANAN',
          memuat: widget.proses,
          onSelesai: () => widget.onUbahStatus('dalam_perjalanan'),
        ),
      ];

  List<Widget> _panelMengantar() => [
        _titik(Warna.tenun, 'Tujuan:', o.alamatTujuan),
        const SizedBox(height: 4),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(44),
                foregroundColor: Warna.tenun,
                side: BorderSide(color: Warna.tenun.withValues(alpha: .4)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: _sos,
              icon: const Icon(Symbols.e911_emergency_rounded, fill: 1, size: 20),
              label: const Text('Safety SOS'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(44),
                foregroundColor: Warna.navy,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: _tujuan == null ? null : () => _navigasi(_tujuan!),
              icon: const Icon(Symbols.navigation_rounded, fill: 1, size: 20),
              label: const Text('Google Maps'),
            ),
          ),
        ]),
        const SizedBox(height: 10),
        TombolUtama(
          label: 'TIBA DI TUJUAN',
          ikon: Symbols.sports_score_rounded,
          memuat: widget.proses,
          onPressed: widget.proses
              ? null
              : () async {
                  final ya = await _tanya('Sudah tiba di tujuan? Terima pembayaran tunai ${rupiah(o.totalBayar)}.');
                  if (ya) await widget.onUbahStatus('selesai');
                },
        ),
      ];

  Widget _infoMakanan() => Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: const Color(0xFFFBE7E7), borderRadius: BorderRadius.circular(12)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Symbols.storefront_rounded, color: Warna.tenun, fill: 1, size: 18),
            const SizedBox(width: 6),
            Expanded(
              child: Text(o.merchantNama ?? 'Toko', style: const TextStyle(fontWeight: FontWeight.w800, color: Warna.teks)),
            ),
            Text(
              switch (o.statusMerchant) { 'siap' => 'Siap diambil', 'diproses' => 'Sedang disiapkan', _ => '' },
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: o.statusMerchant == 'siap' ? const Color(0xFF0F9A5E) : const Color(0xFFE07A00)),
            ),
            if (o.merchantHp != null)
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: () => widget.onBuka('https://wa.me/${o.merchantHp}'),
                icon: const Icon(Symbols.chat_rounded, color: Warna.tenun, fill: 1, size: 20),
              ),
          ]),
          Text(
            [for (final i in o.items) '${i.jumlah}x ${i.nama}'].join(', '),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Warna.teks, fontSize: 13),
          ),
          Text('Bayar ${rupiah(o.totalMakanan)} ke toko (talangan)',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF8E1F2B))),
        ]),
      );

  Widget _titik(Color warna, String judul, String? isi, {bool garis = false}) => IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(
            width: 20,
            child: Column(children: [
              Icon(Symbols.location_on_rounded, color: warna, size: 18, fill: 1),
              if (garis) Expanded(child: Container(width: 2, margin: const EdgeInsets.symmetric(vertical: 2), color: Warna.garis)),
            ]),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: garis ? 10 : 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(judul, style: const TextStyle(fontSize: 12, color: Warna.redup)),
                Text((isi ?? '').trim().isEmpty ? 'Titik di peta' : isi!.trim(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Warna.teks)),
              ]),
            ),
          ),
        ]),
      );

  void _navigasi(LatLng ke) =>
      widget.onBuka('https://www.google.com/maps/dir/?api=1&destination=${ke.latitude},${ke.longitude}&travelmode=driving');

  Future<void> _sos() async {
    final p = LayananLokasi.posisi.value;
    final lok = p == null ? '' : ' Lokasi saya: https://maps.google.com/?q=${p.latitude},${p.longitude}';
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text('Bantuan darurat', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Warna.teks)),
          ),
          ListTile(
            leading: const Icon(Symbols.e911_emergency_rounded, color: Warna.tenun, fill: 1),
            title: const Text('Telepon 112 (darurat)'),
            subtitle: const Text('Polisi, ambulans, pemadam'),
            onTap: () {
              Navigator.pop(c);
              widget.onBuka('tel:112');
            },
          ),
          if (AppConfig.waAdmin.isNotEmpty)
            ListTile(
              leading: const Icon(Symbols.support_agent_rounded, color: Warna.laut, fill: 1),
              title: const Text('Kirim lokasi ke admin JSN'),
              subtitle: const Text('Lewat WhatsApp'),
              onTap: () {
                Navigator.pop(c);
                widget.onBuka('https://wa.me/${AppConfig.waAdmin}?text='
                    '${Uri.encodeComponent('DARURAT: mitra butuh bantuan pada order ${o.id.substring(0, 8)}.$lok')}');
              },
            ),
          const SizedBox(height: 8),
        ]),
      ),
    );
  }

  Future<bool> _tanya(String teks) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          content: Text(teks),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Ya')),
          ],
        ),
      ) ==
      true;
}

/// Tombol geser (swipe) untuk aksi penting, mis. mulai perjalanan.
class GeserUntuk extends StatefulWidget {
  final String label;
  final bool memuat;
  final Future<void> Function() onSelesai;
  const GeserUntuk({super.key, required this.label, required this.onSelesai, this.memuat = false});

  @override
  State<GeserUntuk> createState() => _GeserUntukState();
}

class _GeserUntukState extends State<GeserUntuk> {
  double _x = 0;
  bool _jalan = false;
  static const _bulat = 48.0;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (_, c) {
      final maks = c.maxWidth - _bulat - 8;
      final f = maks <= 0 ? 0.0 : (_x / maks).clamp(0.0, 1.0);
      return Container(
        height: 56,
        decoration: BoxDecoration(
          color: Color.lerp(Warna.lautMuda, const Color(0xFFD6F5E6), f),
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: Warna.garis),
        ),
        child: Stack(alignment: Alignment.centerLeft, children: [
          Center(
            child: Opacity(
              opacity: 1 - f,
              child: Text(widget.label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w800, color: Warna.navy, fontSize: 12.5, height: 1.2)),
            ),
          ),
          Positioned(
            left: 4 + _x,
            child: GestureDetector(
              onHorizontalDragUpdate: widget.memuat || _jalan ? null : (d) => setState(() => _x = (_x + d.delta.dx).clamp(0.0, maks)),
              onHorizontalDragEnd: widget.memuat || _jalan
                  ? null
                  : (_) async {
                      if (_x >= maks * .85) {
                        setState(() {
                          _x = maks;
                          _jalan = true;
                        });
                        HapticFeedback.heavyImpact();
                        try {
                          await widget.onSelesai();
                        } finally {
                          if (mounted) setState(() => _jalan = false);
                        }
                      }
                      if (mounted) setState(() => _x = 0);
                    },
              child: Container(
                width: _bulat,
                height: _bulat,
                decoration: const BoxDecoration(color: Warna.navy, shape: BoxShape.circle),
                child: widget.memuat || _jalan
                    ? const Padding(padding: EdgeInsets.all(13), child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                    : const Icon(Symbols.arrow_forward_rounded, color: Colors.white),
              ),
            ),
          ),
        ]),
      );
    });
  }
}
