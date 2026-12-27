import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/api.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/jsn_ui.dart';

/// Detail satu pesanan: Sedang disiapkan → Menunggu kurir → Serah terima & kode → Selesai.
class DetailPesananPage extends StatefulWidget {
  final Pesanan awal;
  final Toko toko;
  /// Daftar pesanan terbaru dari beranda (diperbarui realtime).
  final ValueListenable<List<Pesanan>> data;
  final Future<void> Function() muatUlang;
  const DetailPesananPage({super.key, required this.awal, required this.toko, required this.data, required this.muatUlang});

  @override
  State<DetailPesananPage> createState() => _DetailPesananPageState();
}

class _DetailPesananPageState extends State<DetailPesananPage> {
  final Set<int> _dicentang = {};
  bool _serahTerima = false;
  bool _proses = false;
  Timer? _detik;
  final _peta = MapController();
  bool _petaSiap = false;

  @override
  void initState() {
    super.initState();
    _detik = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _detik?.cancel();
    _kodePelanggan.dispose();
    super.dispose();
  }

  Pesanan get _p {
    for (final x in widget.data.value) {
      if (x.id == widget.awal.id) return x;
    }
    return widget.awal;
  }

  void _pesan(String s) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));

  Future<void> _aksi(Future<void> Function() f, {String? berhasil}) async {
    setState(() => _proses = true);
    try {
      await f();
      HapticFeedback.mediumImpact();
      if (berhasil != null) _pesan(berhasil);
    } on PostgrestException catch (e) {
      _pesan(e.message);
    } catch (e) {
      _pesan('Gagal: $e');
    } finally {
      await widget.muatUlang();
      if (mounted) setState(() => _proses = false);
    }
  }

  Future<void> _buka(String url) async {
    final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    if (!ok && mounted) _pesan('Tidak bisa membuka $url');
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<Pesanan>>(
      valueListenable: widget.data,
      builder: (_, _, _) {
        final p = _p;
        final kurirDekat = _jarakKurir(p) != null && _jarakKurir(p)! < 120;
        final layar = !p.aktif
            ? (p.status == 'selesai' ? 6 : 0)
            : p.diambil
                ? 6
                : p.statusMerchant == 'diproses'
                    ? 3
                    : p.statusMerchant == 'siap'
                        ? (p.ambilSendiri ? 7 : ((_serahTerima || kurirDekat) && p.mitraNama != null ? 5 : 4))
                        : 2;
        final judul = layar == 5 || layar == 7 ? 'Serah Terima Pesanan' : 'Pesanan #${p.kode}';
        return Scaffold(
          backgroundColor: Warna.pasir,
          appBar: AppBar(
            backgroundColor: Colors.white,
            title: Text(judul, style: const TextStyle(fontSize: 18)),
            leading: IconButton(
              icon: const Icon(Symbols.arrow_back_ios_new_rounded, color: Warna.laut),
              onPressed: () => layar == 5 && _serahTerima ? setState(() => _serahTerima = false) : Navigator.pop(context),
            ),
          ),
          body: switch (layar) {
            0 => _layarBatal(p),
            2 => _layarBaru(p),
            3 => _layarDisiapkan(p),
            4 => _layarMenungguKurir(p),
            5 => _layarSerahTerima(p),
            7 => _layarAmbilPelanggan(p),
            _ => _layarSelesai(p),
          },
          bottomNavigationBar: _tombolBawah(p, layar),
        );
      },
    );
  }

  Widget? _tombolBawah(Pesanan p, int layar) {
    Widget bungkus(Widget w) => SafeArea(child: Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 12), child: w));
    return switch (layar) {
      2 => bungkus(TombolBiru(
          label: 'TERIMA PESANAN',
          memuat: _proses,
          onPressed: _proses ? null : () => _terima(p),
        )),
      3 => bungkus(TombolBiru(
          label: 'PESANAN SIAP DIAMBIL',
          memuat: _proses,
          onPressed: _proses ? null : () => _siap(p),
        )),
      4 when p.mitraNama != null => bungkus(TombolBiru(
          label: 'KURIR SUDAH SAMPAI',
          ikon: Symbols.storefront_rounded,
          onPressed: () => setState(() => _serahTerima = true),
        )),
      5 => bungkus(TombolBiru(
          label: 'KONFIRMASI DIAMBIL KURIR',
          memuat: _proses,
          onPressed: _proses ? null : () => _serahkan(p),
        )),
      7 => bungkus(TombolBiru(
          label: 'SERAHKAN KE PELANGGAN',
          memuat: _proses,
          onPressed: _proses ? null : () => _serahkanPelanggan(p),
        )),
      6 => bungkus(TombolBiru(label: 'KEMBALI KE DASHBOARD', onPressed: () => Navigator.pop(context))),
      _ => null,
    };
  }

  Future<void> _terima(Pesanan p) async {
    final menit = await pilihEstimasi(context);
    if (menit == null) return;
    await _aksi(() => Api.proses(p.id, menit: menit), berhasil: 'Pesanan diterima. Mencari kurir JSN.');
  }

  Future<void> _siap(Pesanan p) async {
    if (_dicentang.length < p.items.length) {
      final ya = await _tanya('Belum semua item dicentang. Tandai pesanan siap diambil?');
      if (!ya) return;
    }
    await _aksi(() => Api.siap(p.id), berhasil: 'Pesanan siap diambil kurir.');
  }

  Future<void> _serahkan(Pesanan p) async {
    final ya = await _tanya('Makanan sudah diserahkan ke ${p.mitraNama ?? 'kurir'}'
        '${p.mitraPlat == null ? '' : ' (${p.mitraPlat})'} dan pembayaran ${rupiah(p.totalMakanan)} sudah diterima?');
    if (!ya) return;
    await _aksi(() => Api.serahkan(p.id), berhasil: 'Pesanan diserahkan ke kurir.');
  }

  final _kodePelanggan = TextEditingController();

  Future<void> _serahkanPelanggan(Pesanan p) async {
    final kode = _kodePelanggan.text.trim();
    if (kode.isNotEmpty && kode.length != 4) {
      _pesan('Kode pengambilan 4 digit.');
      return;
    }
    if (kode.isEmpty) {
      final ya = await _tanya('Serahkan tanpa memeriksa kode? Pastikan orangnya benar ${p.pelangganNama} '
          'dan pembayaran ${rupiah(p.totalMakanan)} sudah diterima.');
      if (!ya) return;
    }
    await _aksi(() => Api.serahkanPelanggan(p.id, kode.isEmpty ? null : kode), berhasil: 'Pesanan diambil pelanggan.');
  }

  Widget _layarAmbilPelanggan(Pesanan p) => ListView(padding: const EdgeInsets.all(16), children: [
        Kartu(
          warna: const Color(0xFFE3F7EE),
          child: Row(children: [
            const Icon(Symbols.shopping_bag_rounded, color: hijauTua, fill: 1, size: 30),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Menunggu pelanggan datang', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                Text('${p.pelangganNama} akan mengambil sendiri di toko.', style: const TextStyle(color: Warna.redup)),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 12),
        Kartu(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Kode dari pelanggan', style: TextStyle(fontWeight: FontWeight.w800)),
            const Text('Minta pelanggan menunjukkan kode 4 digit di aplikasinya, lalu ketik di sini.',
                style: TextStyle(color: Warna.redup, fontSize: 12.5)),
            const SizedBox(height: 10),
            TextField(
              controller: _kodePelanggan,
              keyboardType: TextInputType.number,
              maxLength: 4,
              textAlign: TextAlign.center,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: 12),
              decoration: InputDecoration(
                hintText: '••••',
                counterText: '',
                filled: true,
                fillColor: Warna.pasir,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
              ),
            ),
            if (p.pelangganHp != null) ...[
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: _gayaGaris(),
                    onPressed: () => _buka('tel:+${p.pelangganHp}'),
                    icon: const Icon(Symbols.call_rounded, fill: 1, size: 20),
                    label: const Text('Telepon'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    style: _gayaGaris(),
                    onPressed: () => _buka('https://wa.me/${p.pelangganHp}'),
                    icon: const Icon(Symbols.chat_rounded, fill: 1, size: 20),
                    label: const Text('Chat'),
                  ),
                ),
              ]),
            ],
          ]),
        ),
        const SizedBox(height: 12),
        _kartuItem(p, centang: false),
        const SizedBox(height: 12),
        Kartu(
          warna: Warna.kuningMuda,
          child: Row(children: [
            const Icon(Symbols.payments_rounded, color: Color(0xFF8A6200), fill: 1),
            const SizedBox(width: 10),
            Expanded(
              child: Text('Terima pembayaran tunai ${rupiah(p.totalMakanan)} dari pelanggan.',
                  style: const TextStyle(color: Color(0xFF8A6200), fontWeight: FontWeight.w700)),
            ),
          ]),
        ),
      ]);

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

  double? _jarakKurir(Pesanan p) {
    final k = p.mitraLokasi, t = widget.toko.lokasi;
    if (k == null || t == null || p.status != 'diterima') return null;
    return const Distance().as(LengthUnit.Meter, k, t);
  }

  // ---------------- Layar 2: belum diterima ----------------
  Widget _layarBaru(Pesanan p) => ListView(padding: const EdgeInsets.all(16), children: [
        Kartu(child: Row(children: [
          const Icon(Symbols.notifications_active_rounded, color: Color(0xFFE07A00), fill: 1),
          const SizedBox(width: 10),
          Expanded(
            child: Text('Pesanan baru dari ${p.pelangganNama}. Terima sebelum ${jamMenit(p.batasJawab ?? p.dibuat)}.',
                style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
        ])),
        const SizedBox(height: 12),
        _kartuItem(p, centang: false),
      ]);

  // ---------------- Layar 3: sedang disiapkan ----------------
  Widget _layarDisiapkan(Pesanan p) {
    final target = (p.diprosesAt ?? p.dibuat).add(Duration(minutes: p.estimasiMenit ?? 15));
    final sisa = target.difference(DateTime.now());
    final lewat = sisa.isNegative;
    final menit = sisa.inMinutes.abs();
    return ListView(padding: const EdgeInsets.all(16), children: [
      Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        decoration: BoxDecoration(color: Warna.kuning, borderRadius: BorderRadius.circular(14)),
        child: Row(children: [
          const Icon(Symbols.skillet_rounded, color: Warna.navy, fill: 1, size: 28),
          const SizedBox(width: 10),
          const Expanded(
            child: Text('Sedang Disiapkan', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Warna.navy)),
          ),
          Container(
            padding: const EdgeInsets.all(6),
            decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
            child: const Icon(Symbols.cooking_rounded, color: Warna.navy, fill: 1),
          ),
        ]),
      ),
      const SizedBox(height: 12),
      Kartu(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Estimasi Selesai:', style: TextStyle(color: Warna.redup, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Row(children: [
            Icon(Symbols.timer_rounded, color: lewat ? Warna.tenun : Warna.navy, size: 24),
            const SizedBox(width: 8),
            Text(lewat ? 'Lewat $menit mnt' : (menit < 1 ? '< 1 mnt' : '$menit mnt'),
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: lewat ? Warna.tenun : Warna.teks)),
            const Spacer(),
            Text('target ${jamMenit(target)}', style: const TextStyle(color: Warna.redup)),
          ]),
        ]),
      ),
      const SizedBox(height: 12),
      _kartuItem(p, centang: true),
      if (p.ambilSendiri) ...[
        const SizedBox(height: 12),
        Kartu(
          child: Row(children: [
            const Icon(Symbols.shopping_bag_rounded, color: hijauTua, fill: 1),
            const SizedBox(width: 10),
            Expanded(
              child: Text('Pelanggan ambil sendiri di toko · kode ${p.kodeAmbil ?? '-'}',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          ]),
        ),
      ] else if (p.mitraNama != null) ...[
        const SizedBox(height: 12),
        Kartu(
          child: Row(children: [
            const Icon(Symbols.two_wheeler_rounded, color: Warna.laut, fill: 1),
            const SizedBox(width: 10),
            Expanded(
              child: Text('${p.mitraNama} (kurir JSN) ${p.status == 'diterima' ? 'sedang menuju toko' : ''}',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          ]),
        ),
      ] else ...[
        const SizedBox(height: 12),
        const Row(children: [
          SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
          SizedBox(width: 8),
          Text('Mencari kurir JSN terdekat…', style: TextStyle(color: Warna.redup)),
        ]),
      ],
    ]);
  }

  Widget _kartuItem(Pesanan p, {required bool centang}) => Kartu(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Expanded(child: Text('Items', style: TextStyle(fontWeight: FontWeight.w800, color: Warna.teks))),
            if (p.ambilSendiri) const Lencana('AMBIL SENDIRI', hijauTua),
          ]),
          if (p.alatMakan || p.jikaHabis == 'batalkan') ...[
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 4, children: [
              if (p.alatMakan) const Lencana('Sertakan alat makan', Warna.laut),
              if (p.jikaHabis == 'batalkan') const Lencana('Bila habis: batalkan menu itu', Color(0xFFE07A00)),
            ]),
          ] else if (p.jikaHabis == 'hubungi' && p.aktif) ...[
            const SizedBox(height: 4),
            const Text('Bila ada menu habis: hubungi pelanggan', style: TextStyle(fontSize: 12, color: Warna.redup)),
          ],
          const SizedBox(height: 6),
          for (var i = 0; i < p.items.length; i++)
            InkWell(
              onTap: centang
                  ? () => setState(() => _dicentang.contains(i) ? _dicentang.remove(i) : _dicentang.add(i))
                  : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (centang)
                    Icon(_dicentang.contains(i) ? Symbols.check_box_rounded : Symbols.check_box_outline_blank_rounded,
                        color: _dicentang.contains(i) ? hijau : Warna.redup, fill: _dicentang.contains(i) ? 1 : 0)
                  else
                    const Icon(Symbols.circle_rounded, size: 8, color: Warna.redup, fill: 1),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${p.items[i].jumlah}x ${p.items[i].nama}',
                          style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              decoration: centang && _dicentang.contains(i) ? TextDecoration.lineThrough : null)),
                      if ((p.items[i].opsi ?? '').isNotEmpty)
                        Text(p.items[i].opsi!, style: const TextStyle(fontSize: 12.5, color: Warna.laut, fontWeight: FontWeight.w600)),
                      if ((p.items[i].catatan ?? '').isNotEmpty)
                        Text('Catatan: ${p.items[i].catatan}', style: const TextStyle(fontSize: 12.5, color: Color(0xFFB98500))),
                    ]),
                  ),
                  Text(rupiah(p.items[i].harga * p.items[i].jumlah), style: const TextStyle(color: Warna.redup)),
                ]),
              ),
            ),
          const Divider(height: 20, color: Warna.garis),
          Row(children: [
            const Text('Total', style: TextStyle(fontWeight: FontWeight.w800)),
            const Spacer(),
            Text(rupiah(p.totalMakanan), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: Warna.navy)),
          ]),
          if ((p.catatan ?? '').trim().isNotEmpty) ...[
            const Divider(height: 20, color: Warna.garis),
            const Text('Catatan:', style: TextStyle(color: Warna.redup, fontSize: 12.5)),
            Text(p.catatan!.trim(), style: const TextStyle(fontSize: 14.5)),
          ],
        ]),
      );

  // ---------------- Layar 4: menunggu kurir ----------------
  Widget _layarMenungguKurir(Pesanan p) {
    final jarak = _jarakKurir(p);
    final menit = jarak == null ? null : (jarak / (25000 / 60)).ceil().clamp(1, 99);
    final adaKurir = p.mitraNama != null;
    return ListView(padding: const EdgeInsets.all(16), children: [
      Kartu(
        child: Row(children: [
          const Icon(Symbols.local_shipping_rounded, color: Warna.laut, fill: 1),
          const SizedBox(width: 10),
          Expanded(
            child: Text(adaKurir ? 'Menunggu Kurir JSN' : 'Mencari Kurir JSN…',
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          ),
          if (!adaKurir) const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2)),
        ]),
      ),
      const SizedBox(height: 12),
      Kartu(
        padding: EdgeInsets.zero,
        child: Column(children: [
          ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
            child: SizedBox(height: 180, child: _petaKurir(p)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Row(children: [
              const Icon(Symbols.location_on_rounded, color: Warna.navy, fill: 1, size: 20),
              const SizedBox(width: 6),
              Text(
                !adaKurir
                    ? 'Belum ada kurir yang menerima'
                    : menit == null
                        ? 'Lokasi kurir belum terbaca'
                        : jarak! < 120
                            ? 'Kurir sudah di dekat toko'
                            : 'Kurir mendekat ($menit mnt)',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ]),
          ),
        ]),
      ),
      if (adaKurir) ...[
        const SizedBox(height: 12),
        _kartuKurir(p),
        const SizedBox(height: 12),
        Kartu(
          warna: const Color(0xFFF1F4F8),
          child: Row(children: [
            const Icon(Symbols.info_rounded, color: Warna.redup, fill: 1, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text('Kurir sedang menuju toko Anda untuk mengambil pesanan. Siapkan kode ${p.kodeAmbil ?? ''}.',
                  style: const TextStyle(color: Warna.teks, fontSize: 13)),
            ),
          ]),
        ),
      ],
    ]);
  }

  Widget _petaKurir(Pesanan p) {
    final toko = widget.toko.lokasi;
    final kurir = p.mitraLokasi;
    final titik = [?toko, ?kurir];
    if (titik.isEmpty) return Container(color: Warna.lautMuda);
    return FlutterMap(
      mapController: _peta,
      options: MapOptions(
        initialCenter: titik.first,
        initialZoom: 15,
        interactionOptions: const InteractionOptions(flags: InteractiveFlag.pinchZoom | InteractiveFlag.drag),
        onMapReady: () {
          _petaSiap = true;
          _pas(titik);
        },
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'id.jasasuruhnagi.app_merchant',
        ),
        if (toko != null && kurir != null)
          PolylineLayer(polylines: [
            Polyline(
              points: [kurir, toko],
              strokeWidth: 4,
              color: Warna.laut,
              pattern: StrokePattern.dashed(segments: const [10, 8]),
            ),
          ]),
        MarkerLayer(markers: [
          if (toko != null)
            Marker(
              point: toko,
              width: 40,
              height: 40,
              child: Container(
                decoration: BoxDecoration(
                  color: Warna.laut,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 3),
                  boxShadow: const [BoxShadow(color: Color(0x44000000), blurRadius: 6)],
                ),
                child: const Icon(Symbols.storefront_rounded, color: Colors.white, size: 18, fill: 1),
              ),
            ),
          if (kurir != null)
            Marker(point: kurir, width: 48, height: 48, child: Image.asset('assets/peta_motor.png', width: 44)),
        ]),
        const RichAttributionWidget(attributions: [TextSourceAttribution('© OpenStreetMap')]),
      ],
    );
  }

  void _pas(List<LatLng> titik) {
    if (!_petaSiap) return;
    try {
      if (titik.length == 1) {
        _peta.move(titik.first, 16);
      } else {
        _peta.fitCamera(CameraFit.coordinates(coordinates: titik, padding: const EdgeInsets.all(36), maxZoom: 17));
      }
    } catch (_) {}
  }

  Widget _kartuKurir(Pesanan p) {
    final motor = [p.mitraMerk, p.mitraWarna].whereType<String>().where((s) => s.trim().isNotEmpty).join(' ');
    return Kartu(
      child: Column(children: [
        Row(children: [
          CircleAvatar(
            radius: 24,
            backgroundColor: Warna.lautMuda,
            backgroundImage: p.mitraFoto == null ? null : NetworkImage(p.mitraFoto!),
            child: p.mitraFoto == null ? const Icon(Symbols.person_rounded, color: Warna.laut, fill: 1) : null,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${singkatNama(p.mitraNama ?? 'Kurir')} (Kurir JSN)',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
              Row(children: [
                const Icon(Symbols.star_rounded, color: Warna.kuning, fill: 1, size: 16),
                const SizedBox(width: 2),
                Text('${p.mitraRating?.toStringAsFixed(1) ?? 'Baru'} (${p.mitraJumlahOrder ?? 0} order)',
                    style: const TextStyle(fontSize: 12.5, color: Warna.redup)),
              ]),
              Text([p.mitraPlat ?? '-', if (motor.isNotEmpty) motor].join(' • '),
                  style: const TextStyle(fontSize: 12.5, color: Warna.redup)),
            ]),
          ),
        ]),
        if (p.mitraHp != null) ...[
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                style: _gayaGaris(),
                onPressed: () => _buka('tel:+${p.mitraHp}'),
                icon: const Icon(Symbols.call_rounded, fill: 1, size: 20),
                label: const Text('Call'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                style: _gayaGaris(),
                onPressed: () => _buka('https://wa.me/${p.mitraHp}'),
                icon: const Icon(Symbols.chat_rounded, fill: 1, size: 20),
                label: const Text('Chat'),
              ),
            ),
          ]),
        ],
      ]),
    );
  }

  ButtonStyle _gayaGaris() => OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(44),
        foregroundColor: Warna.laut,
        side: const BorderSide(color: Warna.garis),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      );

  // ---------------- Layar 5: serah terima ----------------
  Widget _layarSerahTerima(Pesanan p) => ListView(padding: const EdgeInsets.all(16), children: [
        Container(
          padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFF1E5FD6), Warna.laut]),
            borderRadius: BorderRadius.circular(16),
            boxShadow: [BoxShadow(color: Warna.laut.withValues(alpha: .3), blurRadius: 16, offset: const Offset(0, 6))],
          ),
          child: Column(children: [
            const Text('Kode Pengambilan Kurir',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15)),
            const SizedBox(height: 4),
            Text(p.kodeAmbil ?? '----',
                style: const TextStyle(color: Warna.kuning, fontSize: 52, fontWeight: FontWeight.w800, letterSpacing: 6)),
            const Text('Sebutkan kode ini ke kurir. Kurir memasukkannya di aplikasi JSN Mitra.',
                textAlign: TextAlign.center, style: TextStyle(color: Colors.white70, fontSize: 12.5)),
          ]),
        ),
        const SizedBox(height: 12),
        Kartu(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Row(children: [
              Icon(Symbols.check_circle_rounded, color: hijau, fill: 1, size: 20),
              SizedBox(width: 8),
              Expanded(child: Text('Pastikan jumlah item & catatan sesuai', style: TextStyle(fontWeight: FontWeight.w700))),
            ]),
            const SizedBox(height: 6),
            for (final i in p.items)
              Padding(
                padding: const EdgeInsets.only(left: 28, top: 3),
                child: Text('•  ${i.jumlah}x ${i.nama}${(i.catatan ?? '').isEmpty ? '' : ' (${i.catatan})'}'),
              ),
            if ((p.catatan ?? '').trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(left: 28, top: 6),
                child: Text('Catatan: ${p.catatan!.trim()}', style: const TextStyle(color: Color(0xFFB98500))),
              ),
          ]),
        ),
        const SizedBox(height: 12),
        Kartu(
          child: Row(children: [
            const Icon(Symbols.group_rounded, color: Warna.laut, fill: 1),
            const SizedBox(width: 10),
            Expanded(
              child: Text('Serahkan ke ${singkatNama(p.mitraNama ?? 'kurir')}${p.mitraPlat == null ? '' : '\n(${p.mitraPlat})'}',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            ),
          ]),
        ),
        const SizedBox(height: 12),
        Kartu(
          warna: Warna.kuningMuda,
          child: Row(children: [
            const Icon(Symbols.payments_rounded, color: Color(0xFF8A6200), fill: 1),
            const SizedBox(width: 10),
            Expanded(
              child: Text('Terima pembayaran tunai ${rupiah(p.totalMakanan)} dari kurir.',
                  style: const TextStyle(color: Color(0xFF8A6200), fontWeight: FontWeight.w700)),
            ),
          ]),
        ),
      ]);

  // ---------------- Layar 6: selesai ----------------
  Widget _layarSelesai(Pesanan p) {
    final komisi = komisiAplikasi(p.totalMakanan);
    final teks = switch (p.status) {
      'selesai' when p.ambilSendiri => 'Pesanan Selesai &\nDiambil Pelanggan!',
      'selesai' => 'Pesanan Selesai &\nDiterima Pelanggan!',
      _ => 'Pesanan Selesai &\nDiambil!',
    };
    return ListView(padding: const EdgeInsets.fromLTRB(16, 24, 16, 16), children: [
      Center(
        child: Container(
          width: 84,
          height: 84,
          decoration: BoxDecoration(
            color: hijau,
            shape: BoxShape.circle,
            boxShadow: [BoxShadow(color: hijau.withValues(alpha: .35), blurRadius: 22)],
          ),
          child: const Icon(Symbols.check_rounded, color: Colors.white, size: 52, weight: 700),
        ),
      ),
      const SizedBox(height: 16),
      Text(teks, textAlign: TextAlign.center, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, height: 1.25)),
      if (p.status != 'selesai')
        const Padding(
          padding: EdgeInsets.only(top: 4),
          child: Text('Kurir sedang mengantar ke pelanggan.', textAlign: TextAlign.center, style: TextStyle(color: Warna.redup)),
        ),
      const SizedBox(height: 24),
      const Text('Rincian Pendapatan', textAlign: TextAlign.center, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
      Text('#${p.kode}', textAlign: TextAlign.center, style: const TextStyle(color: Warna.redup)),
      const SizedBox(height: 12),
      Kartu(
        child: Column(children: [
          _baris('Penjualan Bersih:', '+${rupiah(p.totalMakanan - komisi)}', warna: hijauTua, besar: true),
          const Divider(height: 20, color: Warna.garis),
          _baris('Total Pesanan:', rupiah(p.totalMakanan)),
          const Divider(height: 20, color: Warna.garis),
          _baris('Komisi Aplikasi:', komisi == 0 ? 'Rp0' : '-${rupiah(komisi)}',
              warna: komisi == 0 ? Warna.teks : Warna.tenun, catatan: komisi == 0 ? 'Gratis selama masa uji coba' : null),
          const Divider(height: 20, color: Warna.garis),
          _baris('Metode:', p.ambilSendiri ? 'Tunai dari pelanggan' : 'Tunai dari kurir'),
          if (p.diambilAt != null) ...[
            const Divider(height: 20, color: Warna.garis),
            _baris('Diambil:', waktuSingkat(p.diambilAt!)),
          ],
        ]),
      ),
      const SizedBox(height: 12),
      Kartu(
        child: Row(children: [
          const Icon(Symbols.person_rounded, color: Warna.laut, fill: 1),
          const SizedBox(width: 10),
          Expanded(child: Text('Pelanggan: ${p.pelangganNama}', style: const TextStyle(fontWeight: FontWeight.w700))),
          if (p.mitraNama != null)
            Text('Kurir: ${singkatNama(p.mitraNama!)}', style: const TextStyle(color: Warna.redup, fontSize: 12.5)),
        ]),
      ),
    ]);
  }

  Widget _layarBatal(Pesanan p) => ListView(padding: const EdgeInsets.all(16), children: [
        Kartu(
          warna: const Color(0xFFFDECEC),
          child: Row(children: [
            const Icon(Symbols.cancel_rounded, color: Warna.tenun, fill: 1, size: 28),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.statusMerchant == 'ditolak' ? 'Pesanan ditolak' : 'Pesanan dibatalkan',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: Warna.tenun)),
                if ((p.alasanMerchant ?? '').isNotEmpty) Text('Alasan: ${p.alasanMerchant}'),
                Text(waktuSingkat(p.dibuat), style: const TextStyle(color: Warna.redup, fontSize: 12.5)),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 12),
        _kartuItem(p, centang: false),
      ]);

  Widget _baris(String label, String nilai, {Color warna = Warna.teks, bool besar = false, String? catatan}) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
              if (catatan != null) Text(catatan, style: const TextStyle(fontSize: 11.5, color: Warna.redup)),
            ]),
          ),
          Text(nilai, style: TextStyle(fontSize: besar ? 17 : 14.5, fontWeight: FontWeight.w800, color: warna)),
        ],
      );
}

/// Pilih estimasi waktu siap sebelum menerima pesanan. null = batal.
Future<int?> pilihEstimasi(BuildContext context) {
  var pilih = 15;
  return showModalBottomSheet<int>(
    context: context,
    showDragHandle: true,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Berapa lama pesanan siap?', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            const Text('Ditampilkan ke pelanggan sebagai perkiraan.', style: TextStyle(color: Warna.redup)),
            const SizedBox(height: 14),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final m in const [5, 10, 15, 20, 30, 45])
                ChoiceChip(
                  label: Text('$m mnt'),
                  selected: pilih == m,
                  showCheckmark: false,
                  selectedColor: Warna.laut,
                  labelStyle: TextStyle(fontWeight: FontWeight.w700, color: pilih == m ? Colors.white : Warna.teks),
                  onSelected: (_) => set(() => pilih = m),
                ),
            ]),
            const SizedBox(height: 18),
            TombolBiru(label: 'TERIMA & SIAPKAN ($pilih mnt)', onPressed: () => Navigator.pop(c, pilih)),
          ]),
        ),
      ),
    ),
  );
}
