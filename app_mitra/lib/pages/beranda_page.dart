import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../kendaraan.dart';
import '../services/api.dart';
import '../services/lokasi.dart';
import '../services/notif.dart';
import '../services/notif_tawaran.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/hapus_akun.dart';
import '../widgets/pengumuman.dart';
import '../widgets/rating.dart';
import '../widgets/ui.dart';
import 'riwayat_page.dart';

const _gradasiLayanan = {
  'ojek': [Color(0xFF5AB0FF), Color(0xFF1E5FD6)],
  'mobil': [Color(0xFF4A6FA5), Color(0xFF0B2545)],
  'pickup': [Color(0xFF3EC9B0), Color(0xFF0F8F86)],
  'truk': [Color(0xFF6C63FF), Color(0xFF3B33C9)],
  'antar': [Color(0xFFFFCF4D), Color(0xFFF08C00)],
  'beli': [Color(0xFF3EDC9A), Color(0xFF0F9A5E)],
  'suruh': [Color(0xFFB58CFF), Color(0xFF6A3BD9)],
  'makan': [Color(0xFFFF7A6B), Color(0xFFD64545)],
};
const _ikonLayanan = {
  'ojek': Symbols.two_wheeler_rounded,
  'mobil': Symbols.directions_car_rounded,
  'pickup': Symbols.local_shipping_rounded,
  'truk': Symbols.local_shipping_rounded,
  'antar': Symbols.package_2_rounded,
  'beli': Symbols.shopping_basket_rounded,
  'suruh': Symbols.handshake_rounded,
  'makan': Symbols.restaurant_rounded,
};
const _statusMitra = {
  'diterima': 'Menuju titik jemput',
  'dijemput': 'Di titik jemput',
  'dalam_perjalanan': 'Mengantar ke tujuan',
};

/// Lama tawaran berlaku (sama dengan _waktu_tawar() di database).
const _detikTawar = 45;

class BerandaPage extends StatefulWidget {
  final DataMitra awal;
  const BerandaPage({super.key, required this.awal});

  @override
  State<BerandaPage> createState() => _BerandaPageState();
}

class _BerandaPageState extends State<BerandaPage> with WidgetsBindingObserver {
  int _tab = 0;
  int _muatPengumuman = 0;
  late bool _aktif = widget.awal.aktif;
  bool _ubahAktif = false;
  List<Tawaran> _tawaran = [];
  List<OrderAktif> _orders = [];
  int _pendapatanHariIni = 0;
  int _selesaiHariIni = 0;
  int _selesaiTotal = 0;
  double? _ratingRata;
  int _jumlahRating = 0;

  String _nama = '';
  String? _hp;
  String? _foto;
  DateTime? _bergabung;
  bool _gantiFoto = false;

  RealtimeChannel? _channel;
  StreamSubscription<dynamic>? _subNotif;
  StreamSubscription<dynamic>? _subAksi;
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
    _subAksi = NotifTawaran.aksi.listen(_aksiNotif);
    final t = NotifTawaran.tertunda;
    NotifTawaran.tertunda = null;
    if (t != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _aksiNotif(t));
    }
    _muat();
    _muatPendapatan();
    _muatProfil();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_channel != null) supabase.removeChannel(_channel!);
    _subNotif?.cancel();
    _subAksi?.cancel();
    _poll?.cancel();
    _detik?.cancel();
    _bunyi.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _muat();
      Notif.mulai(); // simpan ulang token (mis. setelah izin notifikasi diubah)
    }
  }

  // ---------------- Data ----------------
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

  Future<void> _muatProfil() async {
    try {
      final p = await Api.profilSaya();
      if (p == null || !mounted) return;
      setState(() {
        _nama = (p['nama'] as String?) ?? '';
        _hp = p['no_hp'] as String?;
        _foto = p['foto_url'] as String?;
        final d = p['dibuat_at'] as String?;
        _bergabung = d == null ? null : DateTime.tryParse(d)?.toLocal();
      });
    } catch (_) {}
  }

  Future<void> _muatPendapatan() async {
    try {
      final rows = await Api.riwayat();
      final hariIni = DateTime.now();
      var total = 0, jumlah = 0, semua = 0;
      for (final r in rows) {
        if (r['status'] != 'selesai' || r['selesai_at'] == null) continue;
        semua++;
        final t = DateTime.parse(r['selesai_at'] as String).toLocal();
        if (t.year == hariIni.year && t.month == hariIni.month && t.day == hariIni.day) {
          total += (r['tarif'] as num?)?.toInt() ?? 0;
          jumlah++;
        }
      }
      final rating = await Api.ratingSaya();
      if (mounted) {
        setState(() {
          _pendapatanHariIni = total;
          _selesaiHariIni = jumlah;
          _selesaiTotal = semua;
          _ratingRata = rating.rata;
          _jumlahRating = rating.jumlah;
        });
      }
    } catch (_) {}
  }

  Future<void> _segarkan() async {
    setState(() => _muatPengumuman++);
    await Future.wait([_muat(), _muatPendapatan(), _muatProfil()]);
  }

  void _aturBunyi() {
    final t = _tawaran.isEmpty ? null : _tawaran.first;
    if (t != null && _tawaranBerbunyi != t.id) {
      _tawaranBerbunyi = t.id;
      NotifTawaran.tutupSemua(); // layar tawaran sudah tampil di aplikasi
      _bunyi.play(AssetSource('tawaran.wav'));
      HapticFeedback.heavyImpact();
    } else if (t == null && _tawaranBerbunyi != null) {
      _tawaranBerbunyi = null;
      _bunyi.stop();
    }
  }

  void _pesan(String s) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));

  Future<void> _gantiAktif(bool nilai) async {
    if (!nilai && _orders.isNotEmpty) {
      _pesan('Selesaikan order yang sedang berjalan dulu.');
      return;
    }
    HapticFeedback.mediumImpact();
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
      if (nilai) Notif.mulai();
      if (!nilai) await LayananLokasi.berhenti();
      setState(() => _aktif = nilai);
      _muat();
    } catch (e) {
      _pesan('Gagal: $e');
    } finally {
      if (mounted) setState(() => _ubahAktif = false);
    }
  }

  /// Tombol TERIMA di notifikasi (aplikasi dibuka) atau notifikasi diketuk.
  Future<void> _aksiNotif(({String aksi, Map<String, dynamic> data}) a) async {
    final id = int.tryParse('${a.data['tawaran_id'] ?? ''}');
    if (a.aksi == NotifTawaran.idTerima && id != null) {
      await _aksi(() => Api.terima(id), berhasil: 'Order diterima. Menuju titik jemput.');
    } else {
      await _muat(); // tampilkan layar tawaran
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

  Future<void> _ubahFotoProfil() async {
    final sumber = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Symbols.photo_camera_rounded, fill: 1, color: Warna.laut),
            title: const Text('Ambil foto (kamera depan)'),
            onTap: () => Navigator.pop(c, ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(Symbols.photo_library_rounded, fill: 1, color: Warna.laut),
            title: const Text('Pilih dari galeri'),
            onTap: () => Navigator.pop(c, ImageSource.gallery),
          ),
        ]),
      ),
    );
    if (sumber == null) return;
    final file = await ImagePicker().pickImage(
        source: sumber, maxWidth: 800, maxHeight: 800, imageQuality: 80, preferredCameraDevice: CameraDevice.front);
    if (file == null) return;
    setState(() => _gantiFoto = true);
    try {
      final url = await Api.unggahFotoProfil(await file.readAsBytes());
      if (mounted) setState(() => _foto = url);
      _pesan('Foto profil diperbarui.');
    } catch (e) {
      _pesan('Gagal mengganti foto: $e');
    } finally {
      if (mounted) setState(() => _gantiFoto = false);
    }
  }

  Future<void> _keluar() async {
    await LayananLokasi.berhenti();
    await Api.keluar();
  }

  // ---------------- Tampilan ----------------
  @override
  Widget build(BuildContext context) {
    final tawaran = _orders.isEmpty && _tawaran.isNotEmpty ? _tawaran.first : null;
    return Scaffold(
      backgroundColor: Warna.pasir,
      body: Stack(
        children: [
          IndexedStack(
            index: _tab,
            children: [
              _tabBeranda(),
              const RiwayatPage(diTab: true),
              _tabProfil(),
            ],
          ),
          if (tawaran != null) _layarTawaran(tawaran),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) {
          setState(() => _tab = i);
          if (i == 0) _segarkan();
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Symbols.home_rounded),
            selectedIcon: Icon(Symbols.home_rounded, fill: 1, weight: 600),
            label: 'Beranda',
          ),
          NavigationDestination(
            icon: Icon(Symbols.receipt_long_rounded),
            selectedIcon: Icon(Symbols.receipt_long_rounded, fill: 1, weight: 600),
            label: 'Riwayat',
          ),
          NavigationDestination(
            icon: Icon(Symbols.person_rounded),
            selectedIcon: Icon(Symbols.person_rounded, fill: 1, weight: 600),
            label: 'Profil',
          ),
        ],
      ),
    );
  }

  // ================= TAB BERANDA =================
  Widget _tabBeranda() {
    return RefreshIndicator(
      onRefresh: _segarkan,
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          _headerBeranda(),
          Transform.translate(
            offset: const Offset(0, -34),
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: _kartuAktif()),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Transform.translate(offset: const Offset(0, -20), child: _kartuStatistik()),
                ValueListenableBuilder<String?>(
                  valueListenable: Notif.masalah,
                  builder: (_, m, _) => m == null
                      ? const SizedBox.shrink()
                      : Container(
                          margin: const EdgeInsets.only(bottom: 14),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFDECEC),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: Warna.tenun.withValues(alpha: .35)),
                          ),
                          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            const Icon(Symbols.notifications_off_rounded, color: Warna.tenun, fill: 1),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                const Text('Notifikasi order belum aktif',
                                    style: TextStyle(fontWeight: FontWeight.w800, color: Warna.teks)),
                                const SizedBox(height: 2),
                                Text(m, style: const TextStyle(fontSize: 12.5, color: Warna.redup, height: 1.3)),
                                TextButton(onPressed: Notif.mulai, child: const Text('Coba lagi')),
                              ]),
                            ),
                          ]),
                        ),
                ),
                BannerPengumuman(app: 'mitra', muatUlang: _muatPengumuman, padding: EdgeInsets.zero),
                const SizedBox(height: 18),
                Text(_orders.isEmpty ? 'Order' : 'Order berjalan',
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Warna.teks)),
                const SizedBox(height: 10),
                if (_orders.isEmpty) _kosong() else for (final o in _orders) _kartuOrder(o),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _headerBeranda() {
    final atas = MediaQuery.paddingOf(context).top;
    final depan = _nama.trim().isEmpty ? 'Mitra' : _nama.trim().split(' ').first;
    return Container(
      padding: EdgeInsets.fromLTRB(20, atas + 16, 20, 56),
      decoration: const BoxDecoration(
        gradient: Warna.gradasi,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => setState(() => _tab = 2),
            child: _Avatar(foto: _foto, nama: _nama, ukuran: 60, terverifikasi: true),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Halo, $depan 👋',
                    style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    _chipPutih(Symbols.verified_rounded, 'Mitra terverifikasi'),
                    _chipPutih(Symbols.pin_rounded, widget.awal.plat ?? '-'),
                  ],
                ),
              ],
            ),
          ),
          const MerekJsn(ukuran: 22),
        ],
      ),
    );
  }

  Widget _chipPutih(IconData ikon, String teks) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: .16), borderRadius: BorderRadius.circular(99)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(ikon, size: 14, color: Colors.white, fill: 1),
          const SizedBox(width: 4),
          Text(teks, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
        ]),
      );

  Widget _kartuAktif() {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
      decoration: BoxDecoration(
        color: _aktif ? null : Colors.white,
        gradient: _aktif ? const LinearGradient(colors: [Color(0xFF12A16B), Color(0xFF0B6B47)]) : null,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: (_aktif ? const Color(0xFF12A16B) : Warna.navy).withValues(alpha: .22),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: _aktif ? Colors.white.withValues(alpha: .18) : Warna.lautMuda,
              shape: BoxShape.circle,
            ),
            child: _aktif
                ? const _Denyut()
                : const Icon(Symbols.bedtime_rounded, color: Warna.laut, fill: 1),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_aktif ? 'ONLINE · Siap terima order' : 'Sedang istirahat',
                    style: TextStyle(
                        fontSize: 16.5, fontWeight: FontWeight.w800, color: _aktif ? Colors.white : Warna.teks)),
                Text(
                  _aktif ? 'Order terdekat akan masuk otomatis' : 'Nyalakan untuk mulai menerima order',
                  style: TextStyle(fontSize: 12.5, color: _aktif ? Colors.white70 : Warna.redup),
                ),
              ],
            ),
          ),
          Transform.scale(
            scale: 1.1,
            child: Switch(
              value: _aktif,
              activeThumbColor: Colors.white,
              activeTrackColor: Colors.white.withValues(alpha: .35),
              onChanged: _ubahAktif ? null : _gantiAktif,
            ),
          ),
        ],
      ),
    );
  }

  Widget _kartuStatistik() {
    return Row(
      children: [
        Expanded(
            child: _angka(Symbols.payments_rounded, const Color(0xFF0F9A5E), 'Hari ini', rupiah(_pendapatanHariIni))),
        const SizedBox(width: 10),
        Expanded(child: _angka(Symbols.task_alt_rounded, Warna.laut, 'Order selesai', '$_selesaiHariIni')),
        const SizedBox(width: 10),
        Expanded(
          child: _angka(
            Symbols.star_rounded,
            const Color(0xFFE0A100),
            _jumlahRating == 0 ? 'Rating' : '$_jumlahRating penilaian',
            _ratingRata == null ? '-' : _ratingRata!.toStringAsFixed(1),
          ),
        ),
      ],
    );
  }

  Widget _angka(IconData ikon, Color warna, String label, String nilai) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(color: warna.withValues(alpha: .12), borderRadius: BorderRadius.circular(10)),
              child: Icon(ikon, size: 18, color: warna, fill: 1),
            ),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(nilai, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Warna.teks)),
            ),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Warna.redup, fontSize: 11.5)),
          ],
        ),
      );

  Widget _kosong() => Container(
        padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 20),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22)),
        child: Column(
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                color: _aktif ? const Color(0xFFE3F7EE) : Warna.lautMuda,
                shape: BoxShape.circle,
              ),
              child: Icon(_aktif ? Symbols.radar_rounded : Symbols.bedtime_rounded,
                  size: 40, color: _aktif ? const Color(0xFF0F9A5E) : Warna.laut, fill: 1),
            ),
            const SizedBox(height: 12),
            Text(_aktif ? 'Menunggu order di sekitar Anda…' : 'Anda sedang istirahat',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Warna.teks)),
            const SizedBox(height: 4),
            Text(
              _aktif
                  ? 'Biarkan aplikasi terbuka atau di latar belakang. Bunyi akan berdering saat order masuk.'
                  : 'Nyalakan saklar di atas saat Anda siap bekerja.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Warna.redup),
            ),
          ],
        ),
      );

  // ---------- Layar tawaran (penuh, dengan hitung mundur) ----------
  Widget _layarTawaran(Tawaran t) {
    final sisa = t.kedaluwarsa.difference(DateTime.now()).inSeconds.clamp(0, _detikTawar);
    final jarakJemput = t.jarakKeJemputM == null
        ? '-'
        : t.jarakKeJemputM! < 1000
            ? '${t.jarakKeJemputM!.round()} m'
            : '${(t.jarakKeJemputM! / 1000).toStringAsFixed(1)} km';
    final g = _gradasiLayanan[t.layanan] ?? const [Warna.lautTerang, Warna.laut];
    return Positioned.fill(
      child: Container(
        color: Colors.black54,
        alignment: Alignment.bottomCenter,
        child: Material(
          color: Warna.pasir,
          clipBehavior: Clip.antiAlias,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
                  decoration: const BoxDecoration(gradient: Warna.gradasi),
                  child: Row(
                    children: [
                      _TileLayanan(kode: t.layanan, ukuran: 52, warna: g),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('ORDER BARU',
                                style: TextStyle(
                                    color: Colors.white70, fontWeight: FontWeight.w800, letterSpacing: 1, fontSize: 12)),
                            Text(namaLayanan[t.layanan] ?? t.layanan,
                                style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                          ],
                        ),
                      ),
                      SizedBox(
                        width: 58,
                        height: 58,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            CircularProgressIndicator(
                              value: sisa / _detikTawar,
                              strokeWidth: 5,
                              backgroundColor: Colors.white24,
                              color: sisa <= 10 ? Warna.kuning : Colors.white,
                            ),
                            Center(
                              child: Text('$sisa',
                                  style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Tarif (tunai)', style: TextStyle(color: Warna.redup)),
                                Text(rupiah(t.tarif),
                                    style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800, color: Warna.navy)),
                              ],
                            ),
                          ),
                          _infoKecil(Symbols.near_me_rounded, jarakJemput, 'ke jemput'),
                          const SizedBox(width: 8),
                          _infoKecil(Symbols.route_rounded, '${t.jarakKm?.toStringAsFixed(1) ?? '-'} km', 'perjalanan'),
                        ],
                      ),
                      if (t.merchantNama != null) ...[
                        const SizedBox(height: 10),
                        _infoMakanan(t.merchantNama!, t.totalMakanan ?? 0),
                      ],
                      const SizedBox(height: 12),
                      _kartuRute(t.alamatJemput, t.alamatTujuan, t.catatan),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          SizedBox(
                            height: 56,
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Warna.tenun,
                                side: const BorderSide(color: Warna.tenun),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
                                padding: const EdgeInsets.symmetric(horizontal: 22),
                              ),
                              onPressed: _proses ? null : () => _aksi(() => Api.tolak(t.id)),
                              child: const Text('Tolak', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TombolGradasi(
                              label: 'Terima order',
                              ikon: Symbols.check_circle_rounded,
                              memuat: _proses,
                              onPressed: _proses
                                  ? null
                                  : () => _aksi(() => Api.terima(t.id), berhasil: 'Order diterima. Menuju titik jemput.'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _infoMakanan(String toko, int talangan) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: const Color(0xFFFBE7E7), borderRadius: BorderRadius.circular(16)),
        child: Row(children: [
          const Icon(Symbols.storefront_rounded, color: Warna.tenun, fill: 1),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Ambil di $toko', style: const TextStyle(fontWeight: FontWeight.w800, color: Warna.teks)),
              Text('Bayar dulu makanan ${rupiah(talangan)} ke toko (talangan), lalu tagih ke pelanggan.',
                  style: const TextStyle(fontSize: 12, color: Color(0xFF8E1F2B))),
            ]),
          ),
        ]),
      );

  Widget _infoKecil(IconData ikon, String nilai, String label) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
        child: Column(children: [
          Icon(ikon, size: 18, color: Warna.laut, fill: 1),
          Text(nilai, style: const TextStyle(fontWeight: FontWeight.w800, color: Warna.teks)),
          Text(label, style: const TextStyle(fontSize: 10.5, color: Warna.redup)),
        ]),
      );

  Widget _kartuRute(String? jemput, String? tujuan, String? catatan) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _barisTitik(Warna.laut, 'Jemput', jemput, garis: true),
          _barisTitik(Warna.tenun, 'Tujuan', tujuan),
          if ((catatan ?? '').isNotEmpty) ...[
            const Divider(height: 20),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(Symbols.sticky_note_2_rounded, size: 18, color: Warna.redup),
              const SizedBox(width: 8),
              Expanded(child: Text(catatan!, style: const TextStyle(color: Warna.teks))),
            ]),
          ],
        ],
      ),
    );
  }

  Widget _barisTitik(Color warna, String judul, String? isi, {bool garis = false}) {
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
                    color: Colors.white, shape: BoxShape.circle, border: Border.all(color: warna, width: 4)),
              ),
              if (garis)
                Expanded(child: Container(width: 2, margin: const EdgeInsets.symmetric(vertical: 3), color: Warna.garis)),
            ]),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: garis ? 12 : 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(judul, style: const TextStyle(fontSize: 12, color: Warna.redup)),
                  Text((isi ?? '').isEmpty ? 'Titik di peta' : isi!,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Warna.teks)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------- Order yang sedang dikerjakan ----------
  Widget _kartuOrder(OrderAktif o) {
    final keJemput = o.status == 'diterima';
    final (labelBerikut, statusBerikut, ikonBerikut) = switch (o.status) {
      'diterima' when o.makan => ('Makanan sudah diambil', 'dijemput', Symbols.takeout_dining_rounded),
      'diterima' => ('Sudah sampai di titik jemput', 'dijemput', Symbols.where_to_vote_rounded),
      'dijemput' => ('Mulai antar ke tujuan', 'dalam_perjalanan', Symbols.route_rounded),
      _ => ('Selesai · terima ${rupiah(o.totalBayar)}', 'selesai', Symbols.payments_rounded),
    };
    final tujuanNav =
        keJemput || o.tujuanLat == null ? (o.jemputLat, o.jemputLng) : (o.tujuanLat!, o.tujuanLng!);
    final g = _gradasiLayanan[o.layanan] ?? const [Warna.lautTerang, Warna.laut];

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [BoxShadow(color: Warna.navy.withValues(alpha: .06), blurRadius: 14, offset: const Offset(0, 6))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _TileLayanan(kode: o.layanan, ukuran: 46, warna: g),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(namaLayanan[o.layanan] ?? o.layanan,
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Warna.teks)),
                    Container(
                      margin: const EdgeInsets.only(top: 2),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(color: Warna.lautMuda, borderRadius: BorderRadius.circular(99)),
                      child: Text(_statusMitra[o.status] ?? labelStatus[o.status] ?? o.status,
                          style: const TextStyle(fontSize: 12, color: Warna.laut, fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
              ),
              Text(rupiah(o.totalBayar), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Warna.navy)),
            ],
          ),
          if (o.makan) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: const Color(0xFFFBE7E7), borderRadius: BorderRadius.circular(16)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Icon(Symbols.storefront_rounded, color: Warna.tenun, fill: 1, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(o.merchantNama ?? 'Toko',
                        style: const TextStyle(fontWeight: FontWeight.w800, color: Warna.teks)),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(99)),
                    child: Text(
                      switch (o.statusMerchant) { 'siap' => 'Siap diambil', 'diproses' => 'Sedang disiapkan', _ => '-' },
                      style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: o.statusMerchant == 'siap' ? const Color(0xFF0F9A5E) : const Color(0xFFE07A00)),
                    ),
                  ),
                  if (o.merchantHp != null)
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _buka('https://wa.me/${o.merchantHp}'),
                      icon: const Icon(Symbols.chat_rounded, color: Warna.tenun, fill: 1),
                    ),
                ]),
                const SizedBox(height: 6),
                for (final i in o.items)
                  Text('${i.jumlah}x ${i.nama}${(i.catatan ?? '').isEmpty ? '' : ' (${i.catatan})'}',
                      style: const TextStyle(color: Warna.teks)),
                const Divider(height: 14),
                Text('Makanan ${rupiah(o.totalMakanan)} (bayar ke toko) + ongkir ${rupiah(o.tarif)}',
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF8E1F2B))),
              ]),
            ),
          ],
          const SizedBox(height: 14),
          // Pelanggan
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: Warna.pasir, borderRadius: BorderRadius.circular(16)),
            child: Row(
              children: [
                _Avatar(foto: null, nama: o.pelangganNama, ukuran: 40),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Pelanggan', style: TextStyle(fontSize: 11.5, color: Warna.redup)),
                      Text(o.pelangganNama,
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Warna.teks)),
                    ],
                  ),
                ),
                if (o.pelangganHp != null) ...[
                  _tombolBulat(Symbols.call_rounded, 'Telepon', () => _buka('tel:+${o.pelangganHp}')),
                  const SizedBox(width: 6),
                  _tombolBulat(Symbols.chat_rounded, 'WhatsApp', () => _buka('https://wa.me/${o.pelangganHp}')),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),
          _kartuRute(o.alamatJemput, o.alamatTujuan, o.catatan),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            ),
            onPressed: () => _buka(
                'https://www.google.com/maps/dir/?api=1&destination=${tujuanNav.$1},${tujuanNav.$2}&travelmode=driving'),
            icon: const Icon(Symbols.navigation_rounded, fill: 1),
            label: Text(keJemput ? (o.makan ? 'Navigasi ke toko' : 'Navigasi ke titik jemput') : 'Navigasi ke tujuan'),
          ),
          const SizedBox(height: 10),
          TombolGradasi(
            label: labelBerikut,
            ikon: ikonBerikut,
            memuat: _proses,
            onPressed: _proses
                ? null
                : () => _konfirmasi(
                      statusBerikut == 'selesai'
                          ? 'Tandai selesai dan terima pembayaran tunai ${rupiah(o.totalBayar)}?'
                          : (o.makan && statusBerikut == 'dijemput' && o.statusMerchant != 'siap')
                              ? 'Toko belum menandai makanan siap. Sudah benar-benar mengambil makanan?'
                              : null,
                      () async {
                        await _aksi(() => Api.ubahStatus(o.id, statusBerikut));
                        if (statusBerikut == 'selesai' && mounted) _nilaiPelanggan(o);
                      },
                    ),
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

  Widget _tombolBulat(IconData ikon, String tip, VoidCallback onTap) => Tooltip(
        message: tip,
        child: Material(
          color: Warna.lautMuda,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: Padding(padding: const EdgeInsets.all(10), child: Icon(ikon, color: Warna.laut, fill: 1)),
          ),
        ),
      );

  // ================= TAB PROFIL =================
  Widget _tabProfil() {
    final atas = MediaQuery.paddingOf(context).top;
    final m = widget.awal;
    final kendaraan = kendaraanDari(m.kendaraan).label;
    String tgl(DateTime? d) {
      if (d == null) return '-';
      const bln = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];
      return '${d.day} ${bln[d.month - 1]} ${d.year}';
    }

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        Container(
          padding: EdgeInsets.fromLTRB(20, atas + 20, 20, 28),
          decoration: const BoxDecoration(
            gradient: Warna.gradasi,
            borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
          ),
          child: Column(
            children: [
              GestureDetector(
                onTap: _gantiFoto ? null : _ubahFotoProfil,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    _Avatar(foto: _foto, nama: _nama, ukuran: 104, terverifikasi: true, memuat: _gantiFoto),
                    Positioned(
                      left: -2,
                      bottom: 2,
                      child: Container(
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          border: Border.all(color: Warna.lautMuda, width: 2),
                        ),
                        child: const Icon(Symbols.photo_camera_rounded, size: 16, color: Warna.laut, fill: 1),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(_nama.isEmpty ? 'Mitra JSN' : _nama,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _chipPutih(Symbols.verified_rounded, 'Terverifikasi'),
                  const SizedBox(width: 6),
                  _chipPutih(Symbols.star_rounded,
                      _ratingRata == null ? 'Belum ada rating' : '${_ratingRata!.toStringAsFixed(1)} ($_jumlahRating)'),
                ],
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Kendaraan', style: TextStyle(fontWeight: FontWeight.w800, color: Warna.redup)),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        _TileLayanan(
                          kode: 'ojek',
                          ukuran: 48,
                          warna: const [Warna.lautTerang, Warna.laut],
                          ikon: kendaraanDari(m.kendaraan).ikon,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(kendaraan,
                              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Warna.teks)),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: Warna.teks, width: 2.5),
                          ),
                          child: Text(m.plat ?? '-',
                              style: const TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1.5, color: Warna.teks)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    _barisIdentitas(Symbols.two_wheeler_rounded, 'Merk & tipe', m.merk ?? '-'),
                    _barisIdentitas(Symbols.palette_rounded, 'Warna', m.warna ?? '-'),
                    _barisIdentitas(Symbols.calendar_month_rounded, 'Tahun', m.tahun?.toString() ?? '-',
                        akhir: m.kelengkapan.isEmpty),
                    if (m.kelengkapan.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      const Text('Kelengkapan', style: TextStyle(fontSize: 12.5, color: Warna.redup)),
                      const SizedBox(height: 6),
                      Wrap(spacing: 6, runSpacing: 6, children: [
                        for (final k in m.kelengkapan)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(color: Warna.lautMuda, borderRadius: BorderRadius.circular(99)),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              const Icon(Symbols.check_rounded, size: 14, color: Warna.laut),
                              const SizedBox(width: 4),
                              Text(k, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Warna.navy)),
                            ]),
                          ),
                      ]),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                child: Column(
                  children: [
                    _barisIdentitas(Symbols.badge_rounded, 'Nama lengkap', _nama.isEmpty ? '-' : _nama),
                    _barisIdentitas(Symbols.call_rounded, 'Nomor HP / WA', _hp == null ? '-' : '+$_hp'),
                    _barisIdentitas(Symbols.mail_rounded, 'Akun', Api.caraMasuk),
                    _barisIdentitas(Symbols.verified_user_rounded, 'Status', 'Mitra disetujui admin'),
                    _barisIdentitas(Symbols.calendar_month_rounded, 'Bergabung', tgl(_bergabung)),
                    _barisIdentitas(Symbols.task_alt_rounded, 'Order selesai', '$_selesaiTotal (50 terakhir)',
                        akhir: true),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Container(
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Symbols.face_retouching_natural_rounded, color: Warna.laut, fill: 1),
                      title: const Text('Ganti foto profil'),
                      subtitle: const Text('Foto ini dilihat pelanggan'),
                      trailing: const Icon(Symbols.chevron_right_rounded),
                      onTap: _gantiFoto ? null : _ubahFotoProfil,
                    ),
                    if (AppConfig.waAdmin.isNotEmpty)
                      ListTile(
                        leading: const Icon(Symbols.support_agent_rounded, color: Warna.laut, fill: 1),
                        title: const Text('Hubungi admin JSN'),
                        subtitle: const Text('Ubah data kendaraan atau bantuan lain'),
                        trailing: const Icon(Symbols.chevron_right_rounded),
                        onTap: () => _buka('https://wa.me/${AppConfig.waAdmin}?text='
                            '${Uri.encodeComponent('Halo admin JSN, saya mitra $_nama (${m.plat ?? '-'}).')}'),
                      ),
                    ListTile(
                      leading: const Icon(Symbols.logout_rounded, color: Warna.redup),
                      title: const Text('Keluar'),
                      onTap: _keluar,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: Warna.tenun),
                onPressed: () => konfirmasiHapusAkun(context, sebelum: LayananLokasi.berhenti),
                icon: const Icon(Symbols.person_remove_rounded),
                label: const Text('Hapus akun'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _barisIdentitas(IconData ikon, String label, String nilai, {bool akhir = false}) => Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          border: akhir ? null : const Border(bottom: BorderSide(color: Warna.garis)),
        ),
        child: Row(
          children: [
            Icon(ikon, size: 20, color: Warna.laut, fill: 1),
            const SizedBox(width: 12),
            Text(label, style: const TextStyle(color: Warna.redup)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(nilai,
                  textAlign: TextAlign.right,
                  style: const TextStyle(fontWeight: FontWeight.w700, color: Warna.teks)),
            ),
          ],
        ),
      );

  // ---------------- Lain-lain ----------------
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

// ================= Komponen =================

/// Foto profil bulat (atau inisial) dengan bingkai gradasi dan lencana terverifikasi.
class _Avatar extends StatelessWidget {
  final String? foto;
  final String nama;
  final double ukuran;
  final bool terverifikasi;
  final bool memuat;
  const _Avatar({required this.foto, required this.nama, required this.ukuran, this.terverifikasi = false, this.memuat = false});

  @override
  Widget build(BuildContext context) {
    final inisial = nama.trim().isEmpty ? '?' : nama.trim().characters.first.toUpperCase();
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: ukuran,
          height: ukuran,
          padding: EdgeInsets.all(ukuran * .045),
          decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
          child: CircleAvatar(
            backgroundColor: Warna.lautMuda,
            backgroundImage: foto == null ? null : NetworkImage(foto!),
            child: memuat
                ? const CircularProgressIndicator()
                : foto == null
                    ? Text(inisial,
                        style: TextStyle(fontSize: ukuran * .38, fontWeight: FontWeight.w800, color: Warna.laut))
                    : null,
          ),
        ),
        if (terverifikasi)
          Positioned(
            right: -2,
            bottom: 0,
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
              child: Icon(Symbols.verified_rounded, size: ukuran * .28, color: const Color(0xFF12A16B), fill: 1),
            ),
          ),
      ],
    );
  }
}

class _TileLayanan extends StatelessWidget {
  final String kode;
  final double ukuran;
  final List<Color> warna;
  final IconData? ikon;
  const _TileLayanan({required this.kode, required this.ukuran, required this.warna, this.ikon});

  @override
  Widget build(BuildContext context) => Container(
        width: ukuran,
        height: ukuran,
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: warna, begin: Alignment.topLeft, end: Alignment.bottomRight),
          borderRadius: BorderRadius.circular(ukuran * .32),
          boxShadow: [BoxShadow(color: warna.last.withValues(alpha: .35), blurRadius: 10, offset: const Offset(0, 4))],
        ),
        child: Icon(ikon ?? _ikonLayanan[kode] ?? Symbols.home_repair_service_rounded,
            color: Colors.white, size: ukuran * .55, fill: 1),
      );
}

class _Denyut extends StatefulWidget {
  const _Denyut();

  @override
  State<_Denyut> createState() => _DenyutState();
}

class _DenyutState extends State<_Denyut> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, _) => Stack(alignment: Alignment.center, children: [
          Container(
            width: 18 + 22 * _c.value,
            height: 18 + 22 * _c.value,
            decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: .35 * (1 - _c.value))),
          ),
          Container(width: 16, height: 16, decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle)),
        ]),
      );
}
