import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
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
import '../widgets/kartu_tawaran.dart';
import '../widgets/pengumuman.dart';
import '../widgets/peta_mitra.dart';
import '../widgets/ui.dart';
import 'order_berjalan.dart';
import 'riwayat_page.dart';
import 'selesai_page.dart';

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
  List<Map<String, dynamic>> _riwayat = [];
  final _petaUtama = MapController();
  bool _petaSiap = false;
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
    if (_aktif) {
      LayananLokasi.mulai();
    } else {
      LayananLokasi.segarkanPosisi();
    }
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
          _riwayat = rows;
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

  Future<bool> _aksi(Future<void> Function() f, {String? berhasil}) async {
    setState(() => _proses = true);
    var ok = false;
    try {
      await f();
      ok = true;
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
    return ok;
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
    if (_orders.isNotEmpty) {
      final o = _orders.first;
      return OrderBerjalan(
        key: ValueKey(o.id),
        order: o,
        proses: _proses,
        orderLain: _orders.length - 1,
        onBuka: _buka,
        onUbahStatus: (status) => _ubahStatus(o, status),
        onAmbilMakanan: (kode) => _aksi(() => Api.ambilMakanan(o.id, kode), berhasil: 'Makanan diambil. Antar ke pelanggan.'),
        onLepas: () => _konfirmasi(
          'Lepas order ini? Order akan ditawarkan ke mitra lain.',
          () => _aksi(() => Api.ubahStatus(o.id, 'menunggu'), berhasil: 'Order dilepas.'),
        ),
      );
    }
    final tawaran = _tawaran.isNotEmpty ? _tawaran.first : null;
    return Scaffold(
      backgroundColor: Warna.pasir,
      body: Stack(
        children: [
          IndexedStack(
            index: _tab,
            children: [
              _tabBeranda(),
              _tabDompet(),
              const RiwayatPage(diTab: true),
              _tabPerforma(),
              _tabProfil(),
            ],
          ),
          if (tawaran != null)
            KartuTawaran(
              tawaran: tawaran,
              sisa: tawaran.kedaluwarsa.difference(DateTime.now()).inSeconds.clamp(0, _detikTawar),
              total: _detikTawar,
              proses: _proses,
              onTolak: () => _aksi(() => Api.tolak(tawaran.id)),
              onTerima: () => _aksi(() => Api.terima(tawaran.id), berhasil: 'Order diterima. Menuju titik jemput.'),
            ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        height: 66,
        selectedIndex: _tab,
        onDestinationSelected: (i) {
          setState(() => _tab = i);
          if (i != 2) _segarkan();
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Symbols.home_rounded),
            selectedIcon: Icon(Symbols.home_rounded, fill: 1, weight: 600),
            label: 'Beranda',
          ),
          NavigationDestination(
            icon: Icon(Symbols.account_balance_wallet_rounded),
            selectedIcon: Icon(Symbols.account_balance_wallet_rounded, fill: 1, weight: 600),
            label: 'Dompet',
          ),
          NavigationDestination(
            icon: Icon(Symbols.history_rounded),
            selectedIcon: Icon(Symbols.history_rounded, fill: 1, weight: 600),
            label: 'Riwayat',
          ),
          NavigationDestination(
            icon: Icon(Symbols.bar_chart_rounded),
            selectedIcon: Icon(Symbols.bar_chart_rounded, fill: 1, weight: 600),
            label: 'Performa',
          ),
          NavigationDestination(
            icon: Icon(Symbols.person_rounded),
            selectedIcon: Icon(Symbols.person_rounded, fill: 1, weight: 600),
            label: 'Akun',
          ),
        ],
      ),
    );
  }

  Future<void> _ubahStatus(OrderAktif o, String status) async {
    final ok = await _aksi(() => Api.ubahStatus(o.id, status));
    if (ok && status == 'selesai' && mounted) {
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => SelesaiPage(order: o), fullscreenDialog: true));
      _segarkan();
    }
  }

  // ================= TAB BERANDA (peta + status) =================
  Widget _tabBeranda() {
    final atas = MediaQuery.paddingOf(context).top;
    return Stack(
      children: [
        Positioned.fill(child: _petaBeranda()),
        // Header biru: logo + foto
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          child: Container(
            padding: EdgeInsets.fromLTRB(18, atas + 10, 18, 46),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Warna.navy, Color(0xFF1A4F9C)],
              ),
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
            ),
            child: Row(children: [
              const _LogoMitra(),
              const Spacer(),
              GestureDetector(
                onTap: () => setState(() => _tab = 4),
                child: _Avatar(foto: _foto, nama: _nama, ukuran: 46, terverifikasi: true),
              ),
            ]),
          ),
        ),
        Positioned(
          left: 16,
          right: 16,
          top: atas + 60,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(child: _saklarOnline()),
              const SizedBox(height: 14),
              _kartuPendapatan(),
              ValueListenableBuilder<String?>(
                valueListenable: Notif.masalah,
                builder: (_, m, _) => m == null ? const SizedBox.shrink() : _bannerNotif(m),
              ),
              const SizedBox(height: 10),
              BannerPengumuman(app: 'mitra', muatUlang: _muatPengumuman, padding: EdgeInsets.zero),
            ],
          ),
        ),
        Positioned(
          right: 16,
          bottom: 96,
          child: TombolPeta(ikon: Symbols.my_location_rounded, onTap: _keLokasiSaya),
        ),
        Positioned(left: 16, right: 16, bottom: 16, child: _kartuMenunggu()),
      ],
    );
  }

  Widget _petaBeranda() {
    return ValueListenableBuilder(
      valueListenable: LayananLokasi.posisi,
      builder: (_, p, _) {
        final saya = p == null ? null : LatLng(p.latitude, p.longitude);
        return FlutterMap(
          mapController: _petaUtama,
          options: MapOptions(
            initialCenter: saya ?? titikAwal,
            initialZoom: 15.5,
            interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
            onMapReady: () => _petaSiap = true,
          ),
          children: [
            lapisanPeta(),
            if (saya != null)
              MarkerLayer(markers: [
                Marker(point: saya, width: 130, height: 130, child: TitikSaya(navigasi: false, arah: p?.heading ?? 0)),
              ]),
          ],
        );
      },
    );
  }

  Future<void> _keLokasiSaya() async {
    await LayananLokasi.segarkanPosisi();
    final p = LayananLokasi.posisi.value;
    if (p == null) {
      _pesan('Lokasi belum didapat. Nyalakan GPS.');
      return;
    }
    if (_petaSiap) _petaUtama.move(LatLng(p.latitude, p.longitude), 16);
  }

  Widget _saklarOnline() {
    return GestureDetector(
      onTap: _ubahAktif ? null : () => _gantiAktif(!_aktif),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        width: 150,
        height: 48,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: _aktif ? const Color(0xFF22B573) : const Color(0xFF8A94A6),
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: Colors.white, width: 2.5),
          boxShadow: [
            BoxShadow(
              color: (_aktif ? const Color(0xFF22B573) : Colors.black).withValues(alpha: .35),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Stack(children: [
          AnimatedAlign(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
            alignment: _aktif ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              width: 36,
              height: 36,
              decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
              child: _ubahAktif
                  ? const Padding(padding: EdgeInsets.all(9), child: CircularProgressIndicator(strokeWidth: 2.2))
                  : null,
            ),
          ),
          Align(
            alignment: _aktif ? const Alignment(-.35, 0) : const Alignment(.4, 0),
            child: Text(_aktif ? 'ONLINE' : 'OFFLINE',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16, letterSpacing: .8)),
          ),
        ]),
      ),
    );
  }

  Widget _kartuPendapatan() {
    return KartuMelayang(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Pendapatan Hari Ini:', style: TextStyle(color: Warna.redup, fontWeight: FontWeight.w600)),
          Text(rupiah(_pendapatanHariIni),
              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: Warna.teks, height: 1.15)),
          const Divider(height: 18, color: Warna.garis),
          IntrinsicHeight(
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Total Order:', style: TextStyle(color: Warna.redup, fontSize: 12.5)),
                  Text('$_selesaiHariIni',
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Warna.teks)),
                ]),
              ),
              const VerticalDivider(width: 20, color: Warna.garis),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Rating:', style: TextStyle(color: Warna.redup, fontSize: 12.5)),
                  Row(children: [
                    const Icon(Symbols.star_rounded, color: Warna.kuning, fill: 1, size: 22),
                    const SizedBox(width: 4),
                    Text(_ratingRata == null ? '-' : _ratingRata!.toStringAsFixed(1),
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Warna.teks)),
                  ]),
                ]),
              ),
            ]),
          ),
        ],
      ),
    );
  }

  Widget _bannerNotif(String m) => Container(
        margin: const EdgeInsets.only(top: 10),
        padding: const EdgeInsets.fromLTRB(12, 10, 4, 6),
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
              const Text('Notifikasi order belum aktif', style: TextStyle(fontWeight: FontWeight.w800, color: Warna.teks)),
              Text(m, style: const TextStyle(fontSize: 12.5, color: Warna.redup, height: 1.3)),
            ]),
          ),
          TextButton(onPressed: Notif.mulai, child: const Text('Coba lagi')),
        ]),
      );

  Widget _kartuMenunggu() {
    return KartuMelayang(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Row(children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: _aktif ? const Color(0xFF22B573) : Warna.redup,
            shape: BoxShape.circle,
          ),
          child: Icon(_aktif ? Symbols.check_rounded : Symbols.bedtime_rounded, color: Colors.white, size: 20, weight: 700),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_aktif ? 'Menunggu Pesanan...' : 'Anda sedang offline',
                style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: Warna.teks)),
            Text(_aktif ? 'Anda sedang online' : 'Geser saklar ke ONLINE untuk menerima order',
                style: const TextStyle(color: Warna.redup, fontSize: 12.5)),
          ]),
        ),
        if (_aktif)
          const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2, color: Warna.laut)),
      ]),
    );
  }

  // ================= TAB DOMPET =================
  Widget _tabDompet() {
    final kini = DateTime.now();
    final awalHari = DateTime(kini.year, kini.month, kini.day);
    final awalMinggu = awalHari.subtract(const Duration(days: 6));
    final awalBulan = DateTime(kini.year, kini.month);
    var minggu = 0, bulan = 0;
    final selesai = <Map<String, dynamic>>[];
    for (final r in _riwayat) {
      if (r['status'] != 'selesai' || r['selesai_at'] == null) continue;
      selesai.add(r);
      final t = DateTime.parse(r['selesai_at'] as String).toLocal();
      final n = (r['tarif'] as num?)?.toInt() ?? 0;
      if (!t.isBefore(awalMinggu)) minggu += n;
      if (!t.isBefore(awalBulan)) bulan += n;
    }
    return RefreshIndicator(
      onRefresh: _segarkan,
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          _judulTab('Dompet', 'Pendapatan dari ongkir (dibayar tunai oleh pelanggan)'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Transform.translate(
                offset: const Offset(0, -28),
                child: KartuMelayang(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Hari ini', style: TextStyle(color: Warna.redup, fontWeight: FontWeight.w600)),
                    Text(rupiah(_pendapatanHariIni),
                        style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: Warna.teks)),
                    const Divider(height: 20, color: Warna.garis),
                    Row(children: [
                      Expanded(child: _angkaKecil('7 hari terakhir', rupiah(minggu))),
                      Expanded(child: _angkaKecil('Bulan ini', rupiah(bulan))),
                    ]),
                  ]),
                ),
              ),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: Warna.kuningMuda, borderRadius: BorderRadius.circular(14)),
                child: const Row(children: [
                  Icon(Symbols.info_rounded, color: Color(0xFF8A6200), fill: 1, size: 20),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text('Komisi aplikasi Rp0 selama masa uji coba. Semua ongkir menjadi milik Anda.',
                        style: TextStyle(color: Color(0xFF8A6200), fontSize: 12.5)),
                  ),
                ]),
              ),
              const SizedBox(height: 16),
              const Text('Pemasukan terakhir',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Warna.teks)),
              const SizedBox(height: 8),
              if (selesai.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Text('Belum ada order selesai.', textAlign: TextAlign.center, style: TextStyle(color: Warna.redup)),
                )
              else
                Container(
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
                  child: Column(children: [
                    for (final r in selesai.take(20))
                      ListTile(
                        dense: true,
                        leading: _TileLayanan(
                            kode: '${r['layanan']}', ukuran: 36, warna: const [Warna.lautTerang, Warna.laut]),
                        title: Text(namaLayanan[r['layanan']] ?? '${r['layanan']}',
                            style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text(_tglJam(r['selesai_at'] as String)),
                        trailing: Text('+${rupiah(r['tarif'] as num?)}',
                            style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF0F9A5E))),
                      ),
                  ]),
                ),
            ]),
          ),
        ],
      ),
    );
  }

  // ================= TAB PERFORMA =================
  Widget _tabPerforma() {
    final batal = _riwayat.where((r) => r['status'] == 'batal').length;
    final total = _selesaiTotal + batal;
    final persen = total == 0 ? null : (_selesaiTotal * 100 / total).round();
    return RefreshIndicator(
      onRefresh: _segarkan,
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          _judulTab('Performa', 'Dihitung dari 50 order terakhir'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Transform.translate(
                offset: const Offset(0, -28),
                child: KartuMelayang(
                  child: Row(children: [
                    const Icon(Symbols.star_rounded, color: Warna.kuning, fill: 1, size: 48),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(_ratingRata == null ? 'Belum ada rating' : _ratingRata!.toStringAsFixed(1),
                            style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: Warna.teks)),
                        Text('$_jumlahRating penilaian dari pelanggan', style: const TextStyle(color: Warna.redup)),
                      ]),
                    ),
                  ]),
                ),
              ),
              Row(children: [
                Expanded(child: _kotakAngka(Symbols.task_alt_rounded, const Color(0xFF0F9A5E), 'Selesai', '$_selesaiTotal')),
                const SizedBox(width: 10),
                Expanded(child: _kotakAngka(Symbols.cancel_rounded, Warna.tenun, 'Batal', '$batal')),
                const SizedBox(width: 10),
                Expanded(
                    child: _kotakAngka(Symbols.percent_rounded, Warna.laut, 'Tingkat selesai', persen == null ? '-' : '$persen%')),
              ]),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
                child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Tips rating tinggi', style: TextStyle(fontWeight: FontWeight.w800, color: Warna.teks)),
                  SizedBox(height: 6),
                  Text('• Terima order dengan cepat dan datang tepat waktu\n'
                      '• Hubungi pelanggan bila sulit menemukan lokasi\n'
                      '• Pakai helm & atribut, berkendara dengan aman\n'
                      '• Siapkan uang kembalian',
                      style: TextStyle(color: Warna.redup, height: 1.5)),
                ]),
              ),
            ]),
          ),
        ],
      ),
    );
  }

  Widget _judulTab(String judul, String sub) {
    final atas = MediaQuery.paddingOf(context).top;
    return Container(
      padding: EdgeInsets.fromLTRB(20, atas + 18, 20, 48),
      decoration: const BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Warna.navy, Color(0xFF1A4F9C)]),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(judul, style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
        Text(sub, style: const TextStyle(color: Colors.white70)),
      ]),
    );
  }

  Widget _angkaKecil(String label, String nilai) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(color: Warna.redup, fontSize: 12.5)),
        Text(nilai, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Warna.teks)),
      ]);

  Widget _kotakAngka(IconData ikon, Color warna, String label, String nilai) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(ikon, color: warna, fill: 1),
          const SizedBox(height: 6),
          Text(nilai, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: Warna.teks)),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Warna.redup, fontSize: 11.5)),
        ]),
      );

  static String _tglJam(String iso) {
    final d = DateTime.parse(iso).toLocal();
    const bln = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];
    String dua(int n) => n.toString().padLeft(2, '0');
    return '${d.day} ${bln[d.month - 1]}, ${dua(d.hour)}:${dua(d.minute)}';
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

/// Logo "MITRA JSN" di header beranda.
class _LogoMitra extends StatelessWidget {
  const _LogoMitra();

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: .12), borderRadius: BorderRadius.circular(10)),
          child: const Icon(Symbols.two_wheeler_rounded, color: Warna.kuning, fill: 1, size: 22),
        ),
        const SizedBox(width: 8),
        const Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text('MITRA',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13, letterSpacing: 1.5, height: 1)),
          MerekJsn(ukuran: 22),
        ]),
      ]);
}
