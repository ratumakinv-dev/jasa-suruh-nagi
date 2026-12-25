import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/api.dart';
import '../services/lokasi.dart';
import '../services/notif.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/hapus_akun.dart';
import '../widgets/pengumuman.dart';
import '../widgets/rating.dart';
import 'riwayat_page.dart';

class BerandaPage extends StatefulWidget {
  final DataMitra awal;
  const BerandaPage({super.key, required this.awal});

  @override
  State<BerandaPage> createState() => _BerandaPageState();
}

class _BerandaPageState extends State<BerandaPage> with WidgetsBindingObserver {
  int _muatPengumuman = 0;
  late bool _aktif = widget.awal.aktif;
  bool _ubahAktif = false;
  List<Tawaran> _tawaran = [];
  List<OrderAktif> _orders = [];
  int _pendapatanHariIni = 0;
  int _selesaiHariIni = 0;
  double? _ratingRata;
  int _jumlahRating = 0;

  RealtimeChannel? _channel;
  StreamSubscription<dynamic>? _subNotif;
  Timer? _poll;
  Timer? _detik;
  final _bunyi = AudioPlayer();
  int? _tawaranBerbunyi;
  bool _proses = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _bunyi.setReleaseMode(ReleaseMode.loop);
    _channel = Api.dengarkan(_muat);
    _poll = Timer.periodic(const Duration(seconds: 6), (_) => _muat());
    _detik = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_tawaran.isNotEmpty && mounted) setState(() {}); // hitung mundur
    });
    if (_aktif) LayananLokasi.mulai();
    Notif.mulai();
    _subNotif = Notif.pesanMasuk.listen((_) => _muat());
    Notif.saatDiketuk((_) => _muat());
    _muat();
    _muatPendapatan();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_channel != null) supabase.removeChannel(_channel!);
    _subNotif?.cancel();
    _poll?.cancel();
    _detik?.cancel();
    _bunyi.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _muat();
  }

  Future<void> _muat() async {
    try {
      final hasil = await Future.wait([Api.tawaranSaya(), Api.orderAktif()]);
      if (!mounted) return;
      setState(() {
        _tawaran = hasil[0] as List<Tawaran>;
        _orders = hasil[1] as List<OrderAktif>;
      });
      _aturBunyi();
    } catch (_) {
      // sinyal lemah; dicoba lagi di putaran berikutnya
    }
  }

  Future<void> _muatPendapatan() async {
    try {
      final rows = await Api.riwayat();
      final hariIni = DateTime.now();
      var total = 0, jumlah = 0;
      for (final r in rows) {
        if (r['status'] != 'selesai' || r['selesai_at'] == null) continue;
        final t = DateTime.parse(r['selesai_at'] as String).toLocal();
        if (t.year == hariIni.year && t.month == hariIni.month && t.day == hariIni.day) {
          total += (r['tarif'] as num?)?.toInt() ?? 0;
          jumlah++;
        }
      }
      final rating = await Api.ratingSaya();
      if (mounted) setState(() {
        _pendapatanHariIni = total;
        _selesaiHariIni = jumlah;
        _ratingRata = rating.rata;
        _jumlahRating = rating.jumlah;
      });
    } catch (_) {}
  }

  void _aturBunyi() {
    final t = _tawaran.isEmpty ? null : _tawaran.first;
    if (t != null && _tawaranBerbunyi != t.id) {
      _tawaranBerbunyi = t.id;
      _bunyi.play(AssetSource('tawaran.wav'));
      HapticFeedback.heavyImpact();
    } else if (t == null && _tawaranBerbunyi != null) {
      _tawaranBerbunyi = null;
      _bunyi.stop();
    }
  }

  void _pesan(String s) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));

  Future<void> _gantiAktif(bool nilai) async {
    if (!nilai && _orders.isNotEmpty) {
      _pesan('Selesaikan order yang sedang berjalan dulu.');
      return;
    }
    setState(() => _ubahAktif = true);
    try {
      if (nilai) {
        final galat = await LayananLokasi.mulai();
        if (galat != null) {
          _pesan(galat);
          return;
        }
      }
      await Api.setAktif(nilai);
      if (!nilai) await LayananLokasi.berhenti();
      setState(() => _aktif = nilai);
      _muat();
    } catch (e) {
      _pesan('Gagal: $e');
    } finally {
      if (mounted) setState(() => _ubahAktif = false);
    }
  }

  Future<void> _aksi(Future<void> Function() f, {String? berhasil}) async {
    setState(() => _proses = true);
    try {
      await f();
      if (berhasil != null) _pesan(berhasil);
    } on PostgrestException catch (e) {
      _pesan(e.message);
    } catch (e) {
      _pesan('Gagal: $e');
    } finally {
      if (mounted) setState(() => _proses = false);
      await _muat();
      _muatPendapatan();
    }
  }

  @override
  Widget build(BuildContext context) {
    final tawaran = _orders.isEmpty && _tawaran.isNotEmpty ? _tawaran.first : null;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mitra Jasa Suruh Nagi'),
        actions: [
          IconButton(
            tooltip: 'Riwayat',
            icon: const Icon(Symbols.receipt_long_rounded),
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const RiwayatPage())),
          ),
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'keluar') {
                await LayananLokasi.berhenti();
                await Api.keluar();
              } else if (v == 'hapus' && context.mounted) {
                await konfirmasiHapusAkun(context, sebelum: LayananLokasi.berhenti);
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'keluar', child: Text('Keluar')),
              PopupMenuItem(value: 'hapus', child: Text('Hapus akun', style: TextStyle(color: Color(0xFFD64545)))),
            ],
          ),
        ],
      ),
      body: Stack(
        children: [
          RefreshIndicator(
            onRefresh: () async {
              setState(() => _muatPengumuman++);
              await _muat();
              await _muatPendapatan();
            },
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _kartuAktif(),
                const SizedBox(height: 12),
                _kartuPendapatan(),
                BannerPengumuman(app: 'mitra', muatUlang: _muatPengumuman, padding: const EdgeInsets.only(top: 12)),
                const SizedBox(height: 16),
                if (_orders.isEmpty)
                  _kosong()
                else
                  for (final o in _orders) _kartuOrder(o),
              ],
            ),
          ),
          if (tawaran != null) _layarTawaran(tawaran),
        ],
      ),
    );
  }

  Widget _kartuAktif() {
    return Material(
      color: _aktif ? Warna.laut : Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: SwitchListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
        title: Text(
          _aktif ? 'Aktif — siap terima order' : 'Istirahat',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: _aktif ? Colors.white : Colors.black87,
          ),
        ),
        subtitle: Text(
          _aktif ? 'Lokasi Anda dikirim agar order terdekat masuk.' : 'Geser untuk mulai menerima order.',
          style: TextStyle(color: _aktif ? Colors.white70 : Colors.black54),
        ),
        value: _aktif,
        onChanged: _ubahAktif ? null : _gantiAktif,
      ),
    );
  }

  Widget _kartuPendapatan() {
    return Row(
      children: [
        Expanded(child: _angka('Pendapatan hari ini', rupiah(_pendapatanHariIni))),
        const SizedBox(width: 12),
        Expanded(child: _angka('Order selesai', '$_selesaiHariIni')),
        const SizedBox(width: 12),
        Expanded(
          child: _angka(
            'Rating Anda',
            _ratingRata == null ? '-' : '★ ${_ratingRata!.toStringAsFixed(1)}',
            kecil: _jumlahRating == 0 ? 'belum ada' : 'dari $_jumlahRating penilaian',
          ),
        ),
      ],
    );
  }

  Widget _angka(String label, String nilai, {String? kecil}) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(color: Colors.black54, fontSize: 13)),
            Text(nilai, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            if (kecil != null)
              Text(kecil, style: const TextStyle(color: Colors.black45, fontSize: 12)),
          ],
        ),
      );

  Widget _kosong() => Padding(
        padding: const EdgeInsets.symmetric(vertical: 48),
        child: Column(
          children: [
            Icon(_aktif ? Symbols.radar_rounded : Symbols.bedtime_rounded, size: 56, color: Colors.black26),
            const SizedBox(height: 10),
            Text(
              _aktif ? 'Menunggu order di sekitar Anda…' : 'Anda sedang istirahat.',
              style: const TextStyle(color: Colors.black54, fontSize: 16),
            ),
          ],
        ),
      );

  // ---------- Layar tawaran (penuh, dengan hitung mundur) ----------
  Widget _layarTawaran(Tawaran t) {
    final sisa = t.kedaluwarsa.difference(DateTime.now()).inSeconds.clamp(0, 99);
    final jarakJemput = t.jarakKeJemputM == null
        ? '-'
        : t.jarakKeJemputM! < 1000
            ? '${t.jarakKeJemputM!.round()} m'
            : '${(t.jarakKeJemputM! / 1000).toStringAsFixed(1)} km';
    return Positioned.fill(
      child: Container(
        color: Colors.black54,
        alignment: Alignment.bottomCenter,
        child: Material(
          color: Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text('Order baru: ${namaLayanan[t.layanan] ?? t.layanan}',
                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                    const Spacer(),
                    CircleAvatar(
                      radius: 22,
                      backgroundColor: sisa <= 10 ? Warna.tenun : Warna.laut,
                      child: Text('$sisa',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(rupiah(t.tarif),
                    style: const TextStyle(fontSize: 30, fontWeight: FontWeight.bold, color: Warna.laut)),
                Text('Jemput $jarakJemput dari Anda · perjalanan ±${t.jarakKm?.toStringAsFixed(1) ?? '-'} km'),
                const Divider(height: 24),
                _baris(Symbols.trip_origin_rounded, Warna.laut, t.alamatJemput),
                _baris(Symbols.location_on_rounded, Warna.tenun, t.alamatTujuan),
                if ((t.catatan ?? '').isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(top: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                        color: Warna.lautMuda, borderRadius: BorderRadius.circular(10)),
                    child: Text(t.catatan!),
                  ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                        onPressed: _proses ? null : () => _aksi(() => Api.tolak(t.id)),
                        child: const Text('Tolak', style: TextStyle(fontSize: 18)),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: FilledButton(
                        onPressed: _proses
                            ? null
                            : () => _aksi(() => Api.terima(t.id), berhasil: 'Order diterima. Menuju titik jemput.'),
                        child: const Text('Terima'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _baris(IconData ikon, Color warna, String? teks) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Icon(ikon, color: warna, size: 20),
            const SizedBox(width: 8),
            Expanded(child: Text((teks ?? '').isEmpty ? 'Titik di peta' : teks!)),
          ],
        ),
      );

  // ---------- Order yang sedang dikerjakan ----------
  Widget _kartuOrder(OrderAktif o) {
    final keJemput = o.status == 'diterima';
    final (labelBerikut, statusBerikut) = switch (o.status) {
      'diterima' => ('Sudah sampai / Jemput', 'dijemput'),
      'dijemput' => ('Mulai antar', 'dalam_perjalanan'),
      _ => ('Selesai — terima tunai ${rupiah(o.tarif)}', 'selesai'),
    };
    final tujuanNav = keJemput || o.tujuanLat == null
        ? (o.jemputLat, o.jemputLng)
        : (o.tujuanLat!, o.tujuanLng!);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(namaLayanan[o.layanan] ?? o.layanan,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const Spacer(),
              Text(labelStatus[o.status] ?? o.status, style: const TextStyle(color: Warna.laut)),
            ],
          ),
          const SizedBox(height: 4),
          Text(rupiah(o.tarif), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text(o.pelangganNama, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          _baris(Symbols.trip_origin_rounded, Warna.laut, o.alamatJemput),
          _baris(Symbols.location_on_rounded, Warna.tenun, o.alamatTujuan),
          if ((o.catatan ?? '').isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 6),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: Warna.lautMuda, borderRadius: BorderRadius.circular(10)),
              child: Text(o.catatan!),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _buka(
                      'https://www.google.com/maps/dir/?api=1&destination=${tujuanNav.$1},${tujuanNav.$2}&travelmode=driving'),
                  icon: const Icon(Symbols.navigation_rounded),
                  label: Text(keJemput ? 'Ke jemput' : 'Ke tujuan'),
                ),
              ),
              const SizedBox(width: 8),
              if (o.pelangganHp != null) ...[
                IconButton.outlined(
                  tooltip: 'Telepon',
                  onPressed: () => _buka('tel:+${o.pelangganHp}'),
                  icon: const Icon(Symbols.call_rounded),
                ),
                IconButton.outlined(
                  tooltip: 'WhatsApp',
                  onPressed: () => _buka('https://wa.me/${o.pelangganHp}'),
                  icon: const Icon(Symbols.chat_rounded),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          FilledButton(
            onPressed: _proses
                ? null
                : () => _konfirmasi(
                      statusBerikut == 'selesai' ? 'Tandai selesai dan terima pembayaran tunai?' : null,
                      () async {
                        await _aksi(() => Api.ubahStatus(o.id, statusBerikut));
                        if (statusBerikut == 'selesai' && mounted) _nilaiPelanggan(o);
                      },
                    ),
            child: Text(labelBerikut),
          ),
          if (keJemput)
            TextButton(
              onPressed: _proses
                  ? null
                  : () => _konfirmasi(
                        'Lepas order ini? Order akan ditawarkan ke mitra lain.',
                        () => _aksi(() => Api.ubahStatus(o.id, 'menunggu'), berhasil: 'Order dilepas.'),
                      ),
              child: const Text('Lepas order', style: TextStyle(color: Warna.tenun)),
            ),
        ],
      ),
    );
  }

  Future<void> _nilaiPelanggan(OrderAktif o) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (c) => Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(c).viewInsets.bottom),
        child: FormRating(
          judul: 'Order selesai! Nilai pelanggan ${o.pelangganNama}',
          onKirim: (nilai, komentar) async {
            await Api.nilaiPelanggan(o.id, nilai, komentar);
            if (c.mounted) Navigator.pop(c);
          },
        ),
      ),
    );
  }

  Future<void> _konfirmasi(String? tanya, VoidCallback lanjut) async {
    if (tanya == null) {
      lanjut();
      return;
    }
    final ya = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        content: Text(tanya),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Ya')),
        ],
      ),
    );
    if (ya == true) lanjut();
  }

  Future<void> _buka(String url) async {
    final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    if (!ok && mounted) _pesan('Tidak bisa membuka $url');
  }
}
