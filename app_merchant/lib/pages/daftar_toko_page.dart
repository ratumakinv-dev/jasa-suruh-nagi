import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../config.dart';
import '../services/api.dart';
import '../theme.dart';
import '../widgets/foto_dokumen.dart';
import '../widgets/pin_lokasi.dart';
import '../widgets/hapus_akun.dart';
import '../widgets/ui.dart';

/// Pendaftaran toko 3 langkah: Info toko · Lokasi · Kirim.
///  - [awal] null        : toko baru
///  - [awal] 'ditolak'   : perbaiki lalu ajukan ulang
///  - [awal] lainnya     : ubah data toko
class DaftarTokoPage extends StatefulWidget {
  final VoidCallback onSelesai;
  final Toko? awal;
  const DaftarTokoPage({super.key, required this.onSelesai, this.awal});

  @override
  State<DaftarTokoPage> createState() => _DaftarTokoPageState();
}

const _langkah = [
  ('Info toko', Symbols.storefront_rounded),
  ('Lokasi', Symbols.location_on_rounded),
  ('Dokumen', Symbols.verified_rounded),
  ('Kirim', Symbols.task_alt_rounded),
];

class _DaftarTokoPageState extends State<DaftarTokoPage> {
  final _halaman = PageController();
  final _formInfo = GlobalKey<FormState>();
  final _formLokasi = GlobalKey<FormState>();
  final _nama = TextEditingController();
  final _deskripsi = TextEditingController();
  final _jam = TextEditingController(text: '08.00–21.00');
  final _hp = TextEditingController();
  final _alamat = TextEditingController();
  final _peta = MapController();
  String _kategori = 'makanan';
  String? _foto;
  Uint8List? _fotoBaru;
  bool _unggah = false;
  LatLng _lokasi = const LatLng(AppConfig.awalLat, AppConfig.awalLng);
  bool _lokasiDipilih = false;
  int _ke = 0;
  bool _setuju = false;
  bool _kirim = false;
  final _dok = {for (final d in jenisDokumenUsaha) d.kode: FotoDok()};

  bool get _baru => widget.awal == null;
  bool get _perbaiki => widget.awal?.statusVerifikasi == 'ditolak';
  int get _dokSiap => _dok.values.where((f) => f.path != null).length;

  @override
  void initState() {
    super.initState();
    final a = widget.awal;
    if (a != null) {
      _nama.text = a.nama;
      _kategori = a.kategori;
      _deskripsi.text = a.deskripsi ?? '';
      _jam.text = a.jamBuka ?? '';
      _hp.text = _tampilHp(a.noHp ?? '');
      _alamat.text = a.alamat ?? '';
      _foto = a.foto;
      if (a.lokasi != null) {
        _lokasi = a.lokasi!;
        _lokasiDipilih = true;
      }
      _setuju = true;
      for (final e in a.dokumen.entries) {
        final path = e.value;
        if (path == null) continue;
        _dok[e.key]!.path = path;
        Api.linkDokumen(path).then((l) {
          if (mounted) setState(() => _dok[e.key]!.link = l);
        }).catchError((_) {});
      }
    } else {
      Api.profilSaya().then((p) {
        if (p != null && mounted && _hp.text.isEmpty) {
          setState(() => _hp.text = _tampilHp((p['no_hp'] as String?) ?? ''));
        }
      }).catchError((_) {});
      _lokasiSaya(diam: true);
    }
  }

  @override
  void dispose() {
    _halaman.dispose();
    super.dispose();
  }

  String _tampilHp(String s) => s.startsWith('62') ? '0${s.substring(2)}' : s;
  String _rapikanHp(String v) {
    var s = v.replaceAll(RegExp(r'[^0-9]'), '');
    if (s.startsWith('0')) s = '62${s.substring(1)}';
    return s;
  }

  void _pesan(String s) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));

  Future<void> _lokasiSaya({bool diam = false}) async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        if (!diam) _pesan('Nyalakan GPS di HP Anda.');
        return;
      }
      var izin = await Geolocator.checkPermission();
      if (izin == LocationPermission.denied) izin = await Geolocator.requestPermission();
      if (izin == LocationPermission.denied || izin == LocationPermission.deniedForever) {
        if (!diam) _pesan('Izin lokasi ditolak. Geser peta secara manual.');
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(accuracy: LocationAccuracy.high));
      final p = LatLng(pos.latitude, pos.longitude);
      if (!mounted) return;
      setState(() {
        _lokasi = p;
        _lokasiDipilih = true;
      });
      try {
        _peta.move(p, 17);
      } catch (_) {}
    } catch (_) {
      if (!diam) _pesan('Lokasi belum didapat. Geser peta secara manual.');
    }
  }

  Future<void> _ambilFoto() async {
    final sumber = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Symbols.photo_camera_rounded, fill: 1, color: Warna.laut),
            title: const Text('Ambil foto'),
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
    final file = await ImagePicker().pickImage(source: sumber, maxWidth: 1400, maxHeight: 1400, imageQuality: 75);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    setState(() {
      _fotoBaru = bytes;
      _unggah = true;
    });
    try {
      final url = await Api.unggahFoto('toko', bytes);
      if (mounted) setState(() => _foto = url);
    } catch (e) {
      if (mounted) {
        setState(() => _fotoBaru = null);
        _pesan('Foto gagal diunggah: $e');
      }
    } finally {
      if (mounted) setState(() => _unggah = false);
    }
  }

  Future<void> _ambilDokumen(String jenis) async {
    final sumber = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Symbols.photo_camera_rounded, fill: 1, color: Warna.laut),
            title: const Text('Ambil foto'),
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
    final file = await ImagePicker().pickImage(source: sumber, maxWidth: 1600, maxHeight: 1600, imageQuality: 75);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    final f = _dok[jenis]!;
    setState(() {
      f.bytes = bytes;
      f.mengunggah = true;
    });
    try {
      final path = await Api.unggahDokumen(jenis, bytes);
      if (mounted) setState(() => f.path = path);
      HapticFeedback.selectionClick();
    } catch (e) {
      if (mounted) {
        setState(() => f.bytes = null);
        _pesan('Foto gagal diunggah: $e');
      }
    } finally {
      if (mounted) setState(() => f.mengunggah = false);
    }
  }

  void _keLangkah(int i) {
    FocusScope.of(context).unfocus();
    setState(() => _ke = i);
    _halaman.animateToPage(i, duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
  }

  void _lanjut() {
    switch (_ke) {
      case 0:
        if (!_formInfo.currentState!.validate()) return;
        if (_unggah) {
          _pesan('Tunggu foto selesai diunggah.');
          return;
        }
        if (_foto == null) {
          _pesan('Tambahkan foto toko atau makanan andalan Anda.');
          return;
        }
      case 1:
        if (!_formLokasi.currentState!.validate()) return;
        if (!_lokasiDipilih) {
          _pesan('Geser peta sampai pin tepat di lokasi toko.');
          return;
        }
      case 2:
        if (_dok.values.any((f) => f.mengunggah)) {
          _pesan('Tunggu foto selesai diunggah.');
          return;
        }
        final kurang = jenisDokumenUsaha.where((d) => _dok[d.kode]!.path == null).map((d) => d.label);
        if (kurang.isNotEmpty) {
          _pesan('Lengkapi foto: ${kurang.join(', ')}');
          return;
        }
      case 3:
        _simpan();
        return;
    }
    HapticFeedback.lightImpact();
    _keLangkah(_ke + 1);
  }

  Future<void> _simpan() async {
    setState(() => _kirim = true);
    try {
      await Api.simpanToko(
        id: widget.awal?.id,
        nama: _nama.text.trim(),
        kategori: _kategori,
        deskripsi: _deskripsi.text.trim().isEmpty ? null : _deskripsi.text.trim(),
        noHp: _rapikanHp(_hp.text),
        alamat: _alamat.text.trim(),
        lokasi: _lokasi,
        foto: _foto,
        jamBuka: _jam.text.trim().isEmpty ? null : _jam.text.trim(),
        dokumen: {for (final e in _dok.entries) e.key: e.value.path!},
        ajukanUlang: _perbaiki,
      );
      HapticFeedback.mediumImpact();
      widget.onSelesai();
    } on PostgrestException catch (e) {
      if (mounted) _pesan('Gagal menyimpan: ${e.message}');
    } catch (e) {
      if (mounted) _pesan('Gagal menyimpan. Periksa sinyal internet lalu coba lagi. ($e)');
    } finally {
      if (mounted) setState(() => _kirim = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _ke == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _ke > 0) _keLangkah(_ke - 1);
      },
      child: Scaffold(
        backgroundColor: Warna.pasir,
        body: Column(
          children: [
            _header(),
            Expanded(
              child: PageView(
                controller: _halaman,
                physics: const NeverScrollableScrollPhysics(),
                children: [_langkahInfo(), _langkahLokasi(), _langkahDokumen(), _langkahKirim()],
              ),
            ),
            _barBawah(),
          ],
        ),
      ),
    );
  }

  Widget _header() {
    final atas = MediaQuery.paddingOf(context).top;
    final judul = _baru ? 'Daftarkan toko Anda' : (_perbaiki ? 'Perbaiki pendaftaran toko' : 'Ubah data toko');
    return Container(
      padding: EdgeInsets.fromLTRB(20, atas + 12, 8, 18),
      decoration: const BoxDecoration(
        gradient: Warna.gradasi,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            if (!_baru && !_perbaiki)
              IconButton(
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Symbols.arrow_back_rounded, color: Colors.white),
              ),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(judul, style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                Text('Langkah ${_ke + 1} dari ${_langkah.length} · ${_langkah[_ke].$1}',
                    style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
              ]),
            ),
            if (_baru || _perbaiki)
              PopupMenuButton<String>(
                icon: const Icon(Symbols.more_vert_rounded, color: Colors.white),
                onSelected: (v) {
                  if (v == 'keluar') Api.keluar();
                  if (v == 'hapus') konfirmasiHapusAkun(context);
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'keluar', child: Text('Keluar')),
                  PopupMenuItem(value: 'hapus', child: Text('Hapus akun', style: TextStyle(color: Warna.tenun))),
                ],
              ),
          ]),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Row(children: [
              for (var i = 0; i < _langkah.length; i++) ...[
                _TitikLangkah(ikon: _langkah[i].$2, label: _langkah[i].$1, aktif: i == _ke, selesai: i < _ke),
                if (i < _langkah.length - 1)
                  Expanded(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      height: 3,
                      margin: const EdgeInsets.only(bottom: 20),
                      decoration: BoxDecoration(
                        color: i < _ke ? Warna.kuning : Colors.white24,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
              ],
            ]),
          ),
        ],
      ),
    );
  }

  Widget _barBawah() => Container(
        padding: EdgeInsets.fromLTRB(20, 12, 20, 12 + MediaQuery.paddingOf(context).bottom),
        decoration: const BoxDecoration(
          color: Colors.white,
          boxShadow: [BoxShadow(color: Color(0x14000000), blurRadius: 12, offset: Offset(0, -3))],
        ),
        child: Row(children: [
          if (_ke > 0) ...[
            SizedBox(
              height: 54,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(54, 54),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                ),
                onPressed: _kirim ? null : () => _keLangkah(_ke - 1),
                child: const Icon(Symbols.arrow_back_rounded),
              ),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: TombolGradasi(
              label: _ke < 3
                  ? 'Lanjut'
                  : (_baru ? 'Kirim pendaftaran' : (_perbaiki ? 'Ajukan ulang' : 'Simpan perubahan')),
              ikon: _ke < 3 ? Symbols.arrow_forward_rounded : Symbols.send_rounded,
              memuat: _kirim,
              onPressed: _kirim || (_ke == 3 && !_setuju) ? null : _lanjut,
            ),
          ),
        ]),
      );

  // ----- Langkah 1: info toko -----
  Widget _langkahInfo() {
    ImageProvider? gambar;
    if (_fotoBaru != null) {
      gambar = MemoryImage(_fotoBaru!);
    } else if (_foto != null) {
      gambar = NetworkImage(_foto!);
    }
    return Form(
      key: _formInfo,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        children: [
          if (_perbaiki)
            Container(
              padding: const EdgeInsets.all(14),
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: Warna.tenun.withValues(alpha: .08),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Warna.tenun.withValues(alpha: .3)),
              ),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Icon(Symbols.error_rounded, color: Warna.tenun, fill: 1),
                const SizedBox(width: 10),
                Expanded(child: Text('Perlu diperbaiki: ${widget.awal?.alasanTolak ?? '-'}')),
              ]),
            ),
          if (_baru) ...[
            const Text('Jualan lebih luas di Flores Timur',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Warna.teks)),
            const SizedBox(height: 10),
            const _Keuntungan(ikon: Symbols.storefront_rounded, teks: 'Toko tampil di aplikasi pelanggan terdekat'),
            const _Keuntungan(ikon: Symbols.two_wheeler_rounded, teks: 'Mitra JSN yang mengantar ke pelanggan'),
            const _Keuntungan(ikon: Symbols.payments_rounded, teks: 'Mitra membayar tunai saat mengambil pesanan'),
            const SizedBox(height: 18),
          ],
          // Foto toko
          GestureDetector(
            onTap: _kirim ? null : _ambilFoto,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Stack(fit: StackFit.expand, children: [
                  gambar == null
                      ? Container(
                          color: Warna.lautMuda,
                          child: const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                            Icon(Symbols.add_a_photo_rounded, size: 40, color: Warna.laut, fill: 1),
                            SizedBox(height: 6),
                            Text('Foto toko / makanan andalan',
                                style: TextStyle(fontWeight: FontWeight.w800, color: Warna.laut)),
                            Text('Tampil di aplikasi pelanggan', style: TextStyle(fontSize: 12, color: Warna.redup)),
                          ]),
                        )
                      : Image(image: gambar, fit: BoxFit.cover),
                  if (_unggah)
                    Container(color: Colors.black38, child: const Center(child: CircularProgressIndicator(color: Colors.white))),
                  if (gambar != null && !_unggah)
                    Positioned(
                      right: 10,
                      bottom: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(99)),
                        child: const Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Symbols.photo_camera_rounded, color: Colors.white, size: 16, fill: 1),
                          SizedBox(width: 4),
                          Text('Ganti', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                        ]),
                      ),
                    ),
                ]),
              ),
            ),
          ),
          const SizedBox(height: 18),
          _label('Nama toko', 'Nama yang dikenal pelanggan'),
          TextFormField(
            controller: _nama,
            textCapitalization: TextCapitalization.words,
            decoration: _dekor(Symbols.storefront_rounded, 'mis. Warung Mama Ina'),
            validator: (v) => (v ?? '').trim().length < 2 ? 'Tulis nama toko' : null,
          ),
          const SizedBox(height: 16),
          _label('Jenis toko', 'Pilih yang paling sesuai'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final e in kategoriToko.entries)
                ChoiceChip(
                  label: Text(e.value),
                  selected: _kategori == e.key,
                  onSelected: (_) => setState(() => _kategori = e.key),
                  selectedColor: Warna.lautMuda,
                  labelStyle: TextStyle(
                      fontWeight: FontWeight.w700, color: _kategori == e.key ? Warna.laut : Warna.teks),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(99)),
                ),
            ],
          ),
          const SizedBox(height: 16),
          _label('Deskripsi singkat', 'Boleh kosong'),
          TextFormField(
            controller: _deskripsi,
            maxLines: 2,
            maxLength: 200,
            decoration: _dekor(Symbols.description_rounded, 'mis. Ikan bakar, jagung titi, kopi Flores'),
          ),
          const SizedBox(height: 8),
          _label('Jam buka', 'Ditampilkan ke pelanggan'),
          TextFormField(
            controller: _jam,
            decoration: _dekor(Symbols.schedule_rounded, 'mis. 08.00–21.00'),
          ),
        ],
      ),
    );
  }

  // ----- Langkah 2: lokasi -----
  Widget _langkahLokasi() {
    return Form(
      key: _formLokasi,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        children: [
          _label('Lokasi toko', 'Mitra akan menjemput pesanan di titik ini'),
          ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: SizedBox(
              height: 260,
              child: Stack(children: [
                FlutterMap(
                  mapController: _peta,
                  options: MapOptions(
                    initialCenter: _lokasi,
                    initialZoom: 16,
                    onPositionChanged: (camera, gerak) {
                      _lokasi = camera.center;
                      if (gerak && !_lokasiDipilih) setState(() => _lokasiDipilih = true);
                    },
                  ),
                  children: [
                    TileLayer(
                      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'id.jasasuruhnagi.merchant',
                    ),
                    const RichAttributionWidget(attributions: [TextSourceAttribution('© OpenStreetMap')]),
                  ],
                ),
                const IgnorePointer(
                  child: Center(
                    child: Padding(
                      padding: EdgeInsets.only(bottom: PinLokasi.tinggi),
                      child: SizedBox(
                        width: PinLokasi.lebar,
                        height: PinLokasi.tinggi,
                        child: PinLokasi(warna: Warna.tenun, ikon: Symbols.storefront_rounded, label: 'Toko Anda'),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: 10,
                  top: 10,
                  child: FloatingActionButton.small(
                    heroTag: 'gps',
                    backgroundColor: Colors.white,
                    onPressed: _lokasiSaya,
                    child: const Icon(Symbols.my_location_rounded, color: Warna.laut),
                  ),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 6),
          const Text('Geser peta sampai pin merah tepat di toko Anda.',
              style: TextStyle(fontSize: 12.5, color: Warna.redup)),
          const SizedBox(height: 16),
          _label('Alamat / patokan', 'Bantu mitra menemukan toko'),
          TextFormField(
            controller: _alamat,
            maxLines: 2,
            decoration: _dekor(Symbols.signpost_rounded, 'mis. Jl. Soekarno, depan pasar Inpres'),
            validator: (v) => (v ?? '').trim().length < 5 ? 'Tulis alamat atau patokan' : null,
          ),
          const SizedBox(height: 16),
          _label('Nomor HP / WA toko', 'Untuk dihubungi mitra dan admin'),
          TextFormField(
            controller: _hp,
            keyboardType: TextInputType.phone,
            decoration: _dekor(Symbols.call_rounded, '0812…'),
            validator: (v) {
              final s = _rapikanHp(v ?? '');
              return (s.length < 10 || !s.startsWith('62')) ? 'Nomor HP belum benar' : null;
            },
          ),
        ],
      ),
    );
  }

  // ----- Langkah 3: kirim -----
  Widget _langkahDokumen() {
    final n = jenisDokumenUsaha.length;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
      children: [
        Row(children: [
          const Expanded(
            child: Text('Dokumen usaha',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Warna.teks)),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: _dokSiap == n ? const Color(0xFFE3F7EE) : Warna.lautMuda,
              borderRadius: BorderRadius.circular(99),
            ),
            child: Text('$_dokSiap/$n',
                style: TextStyle(
                    fontWeight: FontWeight.w800, color: _dokSiap == n ? const Color(0xFF0B6B47) : Warna.laut)),
          ),
        ]),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: Warna.kuningMuda, borderRadius: BorderRadius.circular(16)),
          child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Symbols.lock_rounded, color: Color(0xFFB98500), fill: 1),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Dokumen ini hanya dilihat admin JSN untuk memastikan usaha Anda benar ada. '
                'Belum punya NIB? Surat keterangan usaha dari desa/kelurahan juga boleh.',
                style: TextStyle(color: Color(0xFF6B4E00), height: 1.35),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 14),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: .8,
          children: [
            for (final d in jenisDokumenUsaha)
              KotakFoto(
                label: d.label,
                petunjuk: d.petunjuk,
                foto: _dok[d.kode]!,
                onTap: _kirim ? null : () => _ambilDokumen(d.kode),
              ),
          ],
        ),
      ],
    );
  }

  Widget _langkahKirim() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
      children: [
        const Text('Periksa sebelum dikirim',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Warna.teks)),
        const SizedBox(height: 12),
        Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (_foto != null) AspectRatio(aspectRatio: 16 / 7, child: Image.network(_foto!, fit: BoxFit.cover)),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_nama.text.trim(), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                Text('${kategoriToko[_kategori]} · ${_jam.text.trim().isEmpty ? 'jam buka belum diisi' : _jam.text.trim()}',
                    style: const TextStyle(color: Warna.redup)),
                if (_deskripsi.text.trim().isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(_deskripsi.text.trim()),
                ],
                const Divider(height: 22),
                _baris(Symbols.signpost_rounded, _alamat.text.trim()),
                _baris(Symbols.call_rounded, _hp.text.trim()),
                const SizedBox(height: 8),
                GridView.count(
                  crossAxisCount: 4,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  children: [for (final d in jenisDokumenUsaha) MiniFoto(foto: _dok[d.kode]!)],
                ),
                Wrap(children: [
                  TextButton(onPressed: () => _keLangkah(0), child: const Text('Ubah info')),
                  TextButton(onPressed: () => _keLangkah(1), child: const Text('Ubah lokasi')),
                  TextButton(onPressed: () => _keLangkah(2), child: const Text('Ubah dokumen')),
                ]),
              ]),
            ),
          ]),
        ),
        if (_baru || _perbaiki) ...[
          const SizedBox(height: 14),
          Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            child: CheckboxListTile(
              value: _setuju,
              onChanged: (v) => setState(() => _setuju = v ?? false),
              controlAffinity: ListTileControlAffinity.leading,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              title: const Text(
                'Saya menyatakan data toko ini benar, dan setuju dengan Syarat & Ketentuan serta Kebijakan Privasi '
                'Jasa Suruh Nagi.',
                style: TextStyle(fontSize: 13.5, height: 1.35),
              ),
            ),
          ),
          const SizedBox(height: 10),
          const Text('Admin JSN akan memeriksa toko Anda. Anda akan mendapat notifikasi setelah disetujui.',
              style: TextStyle(fontSize: 12.5, color: Warna.redup)),
        ],
      ],
    );
  }

  Widget _baris(IconData ikon, String teks) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Icon(ikon, size: 19, color: Warna.laut, fill: 1),
          const SizedBox(width: 10),
          Expanded(child: Text(teks.isEmpty ? '-' : teks, style: const TextStyle(fontWeight: FontWeight.w600))),
        ]),
      );

  Widget _label(String judul, String sub) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(judul, style: const TextStyle(fontWeight: FontWeight.w800, color: Warna.teks)),
          Text(sub, style: const TextStyle(fontSize: 12.5, color: Warna.redup)),
        ]),
      );

  InputDecoration _dekor(IconData ikon, String hint) {
    OutlineInputBorder tepi(Color c, [double w = 1]) =>
        OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: c, width: w));
    return InputDecoration(
      prefixIcon: Icon(ikon, color: Warna.laut),
      hintText: hint,
      filled: true,
      fillColor: Colors.white,
      border: tepi(Warna.garis),
      enabledBorder: tepi(Warna.garis),
      focusedBorder: tepi(Warna.laut, 1.6),
    );
  }
}

class _TitikLangkah extends StatelessWidget {
  final IconData ikon;
  final String label;
  final bool aktif;
  final bool selesai;
  const _TitikLangkah({required this.ikon, required this.label, required this.aktif, required this.selesai});

  @override
  Widget build(BuildContext context) => Column(children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          width: aktif ? 40 : 34,
          height: aktif ? 40 : 34,
          decoration: BoxDecoration(
            color: selesai ? Warna.kuning : (aktif ? Colors.white : Colors.white24),
            shape: BoxShape.circle,
          ),
          child: Icon(selesai ? Symbols.check_rounded : ikon,
              size: aktif ? 21 : 18, fill: 1, color: selesai ? Warna.navy : (aktif ? Warna.laut : Colors.white)),
        ),
        const SizedBox(height: 4),
        Text(label,
            style: TextStyle(
                fontSize: 11,
                color: aktif || selesai ? Colors.white : Colors.white60,
                fontWeight: aktif ? FontWeight.w800 : FontWeight.w500)),
      ]);
}

class _Keuntungan extends StatelessWidget {
  final IconData ikon;
  final String teks;
  const _Keuntungan({required this.ikon, required this.teks});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(color: Warna.lautMuda, borderRadius: BorderRadius.circular(10)),
            child: Icon(ikon, size: 18, color: Warna.laut, fill: 1),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(teks)),
        ]),
      );
}
