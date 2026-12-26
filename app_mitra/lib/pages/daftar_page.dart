import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../kendaraan.dart';
import '../services/api.dart';
import '../theme.dart';
import '../widgets/hapus_akun.dart';
import '../widgets/ui.dart';

/// Pendaftaran mitra 4 langkah: Data diri · Kendaraan · Dokumen · Kirim.
///  - [awal] null              : pendaftaran baru
///  - [awal] status 'menunggu' : lengkapi / ubah data sebelum diperiksa admin
///  - [awal] status 'ditolak'  : perbaiki lalu ajukan ulang
class DaftarPage extends StatefulWidget {
  final VoidCallback onSelesai;
  final DataMitra? awal;
  const DaftarPage({super.key, required this.onSelesai, this.awal});

  @override
  State<DaftarPage> createState() => _DaftarPageState();
}

class _Foto {
  String? path; // sudah tersimpan di server
  Uint8List? bytes; // pratinjau foto baru
  String? link; // link sementara foto lama
  bool mengunggah = false;
}

const _langkah = [
  ('Data diri', Symbols.badge_rounded),
  ('Kendaraan', Symbols.two_wheeler_rounded),
  ('Dokumen', Symbols.photo_camera_rounded),
  ('Kirim', Symbols.task_alt_rounded),
];


class _DaftarPageState extends State<DaftarPage> {
  final _halaman = PageController();
  final _formDiri = GlobalKey<FormState>();
  final _formKendaraan = GlobalKey<FormState>();
  final _nama = TextEditingController();
  final _hp = TextEditingController();
  final _plat = TextEditingController();
  final _merk = TextEditingController();
  final _warna = TextEditingController();
  final _tahun = TextEditingController();
  final _lengkap = <String>{};
  final _picker = ImagePicker();
  final _foto = {for (final d in jenisDokumen) d.kode: _Foto()};
  String _jenis = 'motor';
  String? _fotoProfil; // alamat publik foto wajah
  Uint8List? _fotoProfilBaru;
  bool _unggahProfil = false;
  int _ke = 0;
  bool _setuju = false;
  bool _kirim = false;

  bool get _perbaiki => widget.awal?.statusVerifikasi == 'ditolak';
  bool get _lengkapi => widget.awal?.statusVerifikasi == 'menunggu';

  @override
  void initState() {
    super.initState();
    Api.profilSaya().then((p) {
      if (p == null || !mounted) return;
      setState(() {
        _nama.text = (p['nama'] as String?) ?? '';
        _hp.text = _tampilHp((p['no_hp'] as String?) ?? '');
        _fotoProfil = p['foto_url'] as String?;
      });
    });
    final a = widget.awal;
    if (a != null) {
      _jenis = a.kendaraan;
      _plat.text = a.plat ?? '';
      _merk.text = a.merk ?? '';
      _warna.text = a.warna ?? '';
      _tahun.text = a.tahun?.toString() ?? '';
      _lengkap.addAll(a.kelengkapan);
      for (final e in a.foto.entries) {
        final path = e.value;
        if (path == null) continue;
        _foto[e.key]!.path = path;
        Api.linkDokumen(path).then((l) {
          if (mounted) setState(() => _foto[e.key]!.link = l);
        }).catchError((_) {});
      }
    }
    _plat.addListener(() => setState(() {}));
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

  int get _fotoSiap => _foto.values.where((f) => f.path != null).length;

  void _pesan(String s) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));

  // ---------------- Navigasi langkah ----------------
  void _keLangkah(int i) {
    FocusScope.of(context).unfocus();
    setState(() => _ke = i);
    _halaman.animateToPage(i, duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
  }

  void _lanjut() {
    switch (_ke) {
      case 0:
        if (!_formDiri.currentState!.validate()) return;
        if (_unggahProfil) {
          _pesan('Tunggu foto profil selesai diunggah.');
          return;
        }
        if (_fotoProfil == null) {
          _pesan('Tambahkan foto wajah Anda. Foto ini dilihat pelanggan saat Anda menjemput.');
          return;
        }
      case 1:
        if (!_formKendaraan.currentState!.validate()) return;
      case 2:
        if (_foto.values.any((f) => f.mengunggah)) {
          _pesan('Tunggu foto selesai diunggah.');
          return;
        }
        final kurang = jenisDokumen.where((d) => _foto[d.kode]!.path == null).map((d) => d.label);
        if (kurang.isNotEmpty) {
          _pesan('Lengkapi foto: ${kurang.join(', ')}');
          return;
        }
      case 3:
        _daftar();
        return;
    }
    HapticFeedback.lightImpact();
    _keLangkah(_ke + 1);
  }

  void _mundur() {
    if (_ke > 0) _keLangkah(_ke - 1);
  }

  // ---------------- Foto ----------------
  Future<void> _ambil(String jenis) async {
    final sumber = await _pilihSumberFoto();
    if (sumber == null) return;
    final file = await _picker.pickImage(source: sumber, maxWidth: 1600, maxHeight: 1600, imageQuality: 75);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    final f = _foto[jenis]!;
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

  Future<void> _ambilProfil() async {
    final sumber = await _pilihSumberFoto();
    if (sumber == null) return;
    final file = await _picker.pickImage(
        source: sumber, maxWidth: 800, maxHeight: 800, imageQuality: 80, preferredCameraDevice: CameraDevice.front);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    setState(() {
      _fotoProfilBaru = bytes;
      _unggahProfil = true;
    });
    try {
      final url = await Api.unggahFotoProfil(bytes);
      if (mounted) setState(() => _fotoProfil = url);
      HapticFeedback.selectionClick();
    } catch (e) {
      if (mounted) {
        setState(() => _fotoProfilBaru = null);
        _pesan('Foto profil gagal diunggah: $e');
      }
    } finally {
      if (mounted) setState(() => _unggahProfil = false);
    }
  }

  Future<ImageSource?> _pilihSumberFoto() => showModalBottomSheet<ImageSource>(
        context: context,
        showDragHandle: true,
        builder: (c) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Row(
              children: [
                Expanded(child: _pilihSumber(c, Symbols.photo_camera_rounded, 'Kamera', ImageSource.camera)),
                const SizedBox(width: 12),
                Expanded(child: _pilihSumber(c, Symbols.photo_library_rounded, 'Galeri', ImageSource.gallery)),
              ],
            ),
          ),
        ),
      );

  Widget _avatarProfil() {
    ImageProvider? gambar;
    if (_fotoProfilBaru != null) {
      gambar = MemoryImage(_fotoProfilBaru!);
    } else if (_fotoProfil != null) {
      gambar = NetworkImage(_fotoProfil!);
    }
    return Center(
      child: Column(
        children: [
          GestureDetector(
            onTap: _kirim ? null : _ambilProfil,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 112,
                  height: 112,
                  padding: const EdgeInsets.all(4),
                  decoration: const BoxDecoration(gradient: Warna.gradasi, shape: BoxShape.circle),
                  child: CircleAvatar(
                    backgroundColor: Warna.lautMuda,
                    backgroundImage: gambar,
                    child: gambar == null
                        ? const Icon(Symbols.face_rounded, size: 52, color: Warna.laut, fill: 1)
                        : (_unggahProfil ? const CircularProgressIndicator(color: Colors.white) : null),
                  ),
                ),
                Positioned(
                  right: -2,
                  bottom: 2,
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Warna.kuning,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 3),
                    ),
                    child: const Icon(Symbols.photo_camera_rounded, size: 18, color: Warna.navy, fill: 1),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(_fotoProfil == null ? 'Tambah foto wajah' : 'Ganti foto wajah',
              style: const TextStyle(fontWeight: FontWeight.w800, color: Warna.laut)),
          const Text('Wajah jelas, tanpa masker/kacamata hitam · dilihat pelanggan',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Warna.redup)),
          const SizedBox(height: 18),
        ],
      ),
    );
  }

  Widget _pilihSumber(BuildContext c, IconData ikon, String label, ImageSource s) => Material(
        color: Warna.lautMuda,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => Navigator.pop(c, s),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Column(children: [
              Icon(ikon, size: 32, color: Warna.laut, fill: 1),
              const SizedBox(height: 6),
              Text(label, style: const TextStyle(fontWeight: FontWeight.w700, color: Warna.navy)),
            ]),
          ),
        ),
      );

  // ---------------- Kirim ----------------
  Future<void> _daftar() async {
    if (!_setuju) {
      _pesan('Centang pernyataan terlebih dahulu.');
      return;
    }
    setState(() => _kirim = true);
    try {
      await Api.daftar(
        nama: _nama.text.trim(),
        noHp: _rapikanHp(_hp.text),
        kendaraan: _jenis,
        plat: _plat.text.trim().toUpperCase(),
        merk: _merk.text.trim(),
        warna: _warna.text.trim(),
        tahun: int.parse(_tahun.text.trim()),
        kelengkapan: [for (final k in kelengkapanUntuk(_jenis)) if (_lengkap.contains(k)) k],
        foto: {for (final e in _foto.entries) e.key: e.value.path!},
        ajukanUlang: _perbaiki,
      );
      HapticFeedback.mediumImpact();
    } catch (e) {
      if (mounted) _pesan('Gagal mengirim: $e');
    } finally {
      // Periksa ulang: bila sudah tersimpan, layar pindah ke "Menunggu verifikasi".
      widget.onSelesai();
      if (mounted) setState(() => _kirim = false);
    }
  }

  // ---------------- Tampilan ----------------
  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _ke == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _ke > 0) _mundur();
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
                children: [_langkahDiri(), _langkahKendaraan(), _langkahDokumen(), _langkahKirim()],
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
    final judul = _perbaiki
        ? 'Perbaiki pendaftaran'
        : _lengkapi
            ? 'Lengkapi pendaftaran'
            : 'Daftar jadi Mitra JSN';
    return Container(
      padding: EdgeInsets.fromLTRB(20, atas + 12, 8, 18),
      decoration: const BoxDecoration(
        gradient: Warna.gradasi,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(judul,
                        style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                    Text('Langkah ${_ke + 1} dari 4 · ${_langkah[_ke].$1}',
                        style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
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
            ],
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Row(
              children: [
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
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _barBawah() {
    return Container(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 12 + MediaQuery.paddingOf(context).bottom),
      decoration: const BoxDecoration(
        color: Colors.white,
        boxShadow: [BoxShadow(color: Color(0x14000000), blurRadius: 12, offset: Offset(0, -3))],
      ),
      child: Row(
        children: [
          if (_ke > 0) ...[
            SizedBox(
              height: 54,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(54, 54),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                ),
                onPressed: _kirim ? null : _mundur,
                child: const Icon(Symbols.arrow_back_rounded),
              ),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: TombolGradasi(
              label: _ke < 3 ? 'Lanjut' : (_perbaiki ? 'Ajukan ulang' : 'Kirim pendaftaran'),
              ikon: _ke < 3 ? Symbols.arrow_forward_rounded : Symbols.send_rounded,
              memuat: _kirim,
              onPressed: _kirim || (_ke == 3 && !_setuju) ? null : _lanjut,
            ),
          ),
        ],
      ),
    );
  }

  // ----- Langkah 1 -----
  Widget _langkahDiri() {
    return Form(
      key: _formDiri,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        children: [
          if (_perbaiki) _kotakAlasan(),
          if (_lengkapi) _kotakInfo('Lengkapi foto dokumen Anda agar admin bisa memeriksa pendaftaran.'),
          if (!_perbaiki && !_lengkapi) ...[
            const Text('Hasilkan uang dari kendaraan Anda',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Warna.teks)),
            const SizedBox(height: 10),
            const _Keuntungan(ikon: Symbols.schedule_rounded, teks: 'Atur jam kerja sendiri — aktifkan saat siap'),
            const _Keuntungan(ikon: Symbols.near_me_rounded, teks: 'Order otomatis dari pelanggan terdekat'),
            const _Keuntungan(ikon: Symbols.payments_rounded, teks: 'Dibayar tunai langsung oleh pelanggan'),
            const SizedBox(height: 18),
          ],
          _avatarProfil(),
          _label('Nama lengkap', 'Sesuai KTP'),
          TextFormField(
            controller: _nama,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            decoration: _dekor(Symbols.person_rounded, 'mis. Yohanes Kopong'),
            validator: (v) => (v ?? '').trim().length < 3 ? 'Tulis nama lengkap' : null,
          ),
          const SizedBox(height: 16),
          _label('Nomor HP / WhatsApp', 'Untuk dihubungi pelanggan dan admin'),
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

  // ----- Langkah 2 -----
  Widget _langkahKendaraan() {
    return Form(
      key: _formKendaraan,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        children: [
          _label('Jenis kendaraan', 'Pilih kendaraan yang dipakai untuk order'),
          const SizedBox(height: 4),
          for (final k in jenisKendaraan)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _KartuPilih(
                ikon: k.ikon,
                judul: k.label,
                sub: k.sub,
                dipilih: _jenis == k.kode,
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() {
                    _jenis = k.kode;
                    _lengkap.retainAll(kelengkapanUntuk(k.kode));
                  });
                },
              ),
            ),
          const SizedBox(height: 8),
          _label('Kelengkapan', 'Centang yang Anda punya — tampil ke pelanggan'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final k in kelengkapanUntuk(_jenis))
                FilterChip(
                  label: Text(k),
                  selected: _lengkap.contains(k),
                  showCheckmark: true,
                  selectedColor: Warna.lautMuda,
                  checkmarkColor: Warna.laut,
                  side: BorderSide(color: _lengkap.contains(k) ? Warna.laut : Warna.garis),
                  onSelected: (v) => setState(() => v ? _lengkap.add(k) : _lengkap.remove(k)),
                ),
            ],
          ),
          const SizedBox(height: 16),
          _label('Merk & tipe', 'Contoh: Honda Vario 125, Toyota Avanza'),
          TextFormField(
            controller: _merk,
            textCapitalization: TextCapitalization.words,
            decoration: _dekor(Symbols.badge_rounded, 'Merk & tipe kendaraan'),
            validator: (v) => (v ?? '').trim().length < 3 ? 'Tulis merk & tipe kendaraan' : null,
          ),
          const SizedBox(height: 12),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              flex: 3,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _label('Warna', 'Sesuai STNK'),
                TextFormField(
                  controller: _warna,
                  textCapitalization: TextCapitalization.words,
                  decoration: _dekor(Symbols.palette_rounded, 'Hitam'),
                  validator: (v) => (v ?? '').trim().length < 3 ? 'Tulis warna' : null,
                ),
              ]),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _label('Tahun', 'Pembuatan'),
                TextFormField(
                  controller: _tahun,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
                  decoration: _dekor(Symbols.calendar_month_rounded, '2020'),
                  validator: (v) {
                    final t = int.tryParse((v ?? '').trim());
                    return (t == null || t < 1980 || t > DateTime.now().year + 1) ? 'Tahun salah' : null;
                  },
                ),
              ]),
            ),
          ]),
          const SizedBox(height: 12),
          _label('Nomor plat', 'Sesuai STNK'),
          TextFormField(
            controller: _plat,
            textCapitalization: TextCapitalization.characters,
            decoration: _dekor(Symbols.pin_rounded, 'EB 1234 XX'),
            validator: (v) => (v ?? '').trim().length < 3 ? 'Tulis nomor plat' : null,
          ),
          const SizedBox(height: 14),
          Center(child: _Plat(teks: _plat.text.trim().isEmpty ? 'EB 1234 XX' : _plat.text.trim().toUpperCase())),
        ],
      ),
    );
  }

  // ----- Langkah 3 -----
  Widget _langkahDokumen() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
      children: [
        Row(
          children: [
            const Expanded(
              child: Text('Foto dokumen',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Warna.teks)),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: _fotoSiap == jenisDokumen.length ? const Color(0xFFE3F7EE) : Warna.lautMuda,
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text('$_fotoSiap/${jenisDokumen.length}',
                  style: TextStyle(
                      fontWeight: FontWeight.w800, color: _fotoSiap == jenisDokumen.length ? const Color(0xFF0B6B47) : Warna.laut)),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: Warna.kuningMuda, borderRadius: BorderRadius.circular(16)),
          child: const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Symbols.lightbulb_rounded, color: Color(0xFFB98500), fill: 1),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Foto di tempat terang, tidak buram, dan seluruh kartu terlihat. '
                  'Foto hanya dilihat admin JSN untuk verifikasi.',
                  style: TextStyle(color: Color(0xFF6B4E00), height: 1.35),
                ),
              ),
            ],
          ),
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
            for (final d in jenisDokumen)
              _KotakFoto(
                label: d.label,
                petunjuk: d.petunjuk,
                foto: _foto[d.kode]!,
                onTap: _kirim ? null : () => _ambil(d.kode),
              ),
          ],
        ),
      ],
    );
  }

  // ----- Langkah 4 -----
  Widget _langkahKirim() {
    final k = kendaraanDari(_jenis);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
      children: [
        const Text('Periksa sebelum dikirim',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Warna.teks)),
        const SizedBox(height: 12),
        _kartuRingkas('Data diri', 0, [
          if (_fotoProfil != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(children: [
                CircleAvatar(radius: 24, backgroundImage: NetworkImage(_fotoProfil!)),
                const SizedBox(width: 10),
                const Text('Foto wajah', style: TextStyle(color: Warna.redup)),
              ]),
            ),
          _barisRingkas(Symbols.person_rounded, _nama.text.trim()),
          _barisRingkas(Symbols.call_rounded, _hp.text.trim()),
        ]),
        const SizedBox(height: 10),
        _kartuRingkas('Kendaraan', 1, [
          _barisRingkas(k.ikon, k.label),
          _barisRingkas(Symbols.badge_rounded,
              '${_merk.text.trim()} · ${_warna.text.trim()} · ${_tahun.text.trim()}'),
          _barisRingkas(Symbols.pin_rounded, _plat.text.trim().toUpperCase()),
          if (_lengkap.isNotEmpty) _barisRingkas(Symbols.checklist_rounded, _lengkap.join(', ')),
        ]),
        const SizedBox(height: 10),
        _kartuRingkas('Dokumen', 2, [
          const SizedBox(height: 4),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            children: [for (final d in jenisDokumen) _MiniFoto(foto: _foto[d.kode]!)],
          ),
        ]),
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
              'Saya menyatakan data dan dokumen ini benar, dan setuju dengan Syarat & Ketentuan serta '
              'Kebijakan Privasi Jasa Suruh Nagi.',
              style: TextStyle(fontSize: 13.5, height: 1.35),
            ),
          ),
        ),
        const SizedBox(height: 12),
        const Row(
          children: [
            Icon(Symbols.notifications_active_rounded, size: 18, color: Warna.redup, fill: 1),
            SizedBox(width: 6),
            Expanded(
              child: Text('Anda akan mendapat notifikasi setelah admin memeriksa pendaftaran.',
                  style: TextStyle(fontSize: 12.5, color: Warna.redup)),
            ),
          ],
        ),
      ],
    );
  }

  // ----- komponen -----
  Widget _kotakAlasan() => Container(
        padding: const EdgeInsets.all(14),
        margin: const EdgeInsets.only(bottom: 18),
        decoration: BoxDecoration(
          color: Warna.tenun.withValues(alpha: .08),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Warna.tenun.withValues(alpha: .3)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Symbols.error_rounded, color: Warna.tenun, fill: 1),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Pendaftaran perlu diperbaiki',
                      style: TextStyle(fontWeight: FontWeight.w800, color: Warna.tenun)),
                  const SizedBox(height: 2),
                  Text(widget.awal?.alasanTolak ?? '-', style: const TextStyle(color: Warna.teks)),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _kotakInfo(String teks) => Container(
        padding: const EdgeInsets.all(14),
        margin: const EdgeInsets.only(bottom: 18),
        decoration: BoxDecoration(color: Warna.lautMuda, borderRadius: BorderRadius.circular(18)),
        child: Row(
          children: [
            const Icon(Symbols.info_rounded, color: Warna.laut, fill: 1),
            const SizedBox(width: 10),
            Expanded(child: Text(teks, style: const TextStyle(color: Warna.navy, fontWeight: FontWeight.w600))),
          ],
        ),
      );

  Widget _label(String judul, String sub) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(judul, style: const TextStyle(fontWeight: FontWeight.w800, color: Warna.teks)),
            Text(sub, style: const TextStyle(fontSize: 12.5, color: Warna.redup)),
          ],
        ),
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

  Widget _kartuRingkas(String judul, int langkah, List<Widget> isi) => Container(
        padding: const EdgeInsets.fromLTRB(14, 8, 4, 12),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(judul, style: const TextStyle(fontWeight: FontWeight.w800, color: Warna.redup))),
                TextButton(onPressed: () => _keLangkah(langkah), child: const Text('Ubah')),
              ],
            ),
            Padding(padding: const EdgeInsets.only(right: 10), child: Column(children: isi)),
          ],
        ),
      );

  Widget _barisRingkas(IconData ikon, String teks) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            Icon(ikon, size: 19, color: Warna.laut, fill: 1),
            const SizedBox(width: 10),
            Expanded(
              child: Text(teks.isEmpty ? '-' : teks,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Warna.teks)),
            ),
          ],
        ),
      );
}

// ===================== Komponen =====================

class _TitikLangkah extends StatelessWidget {
  final IconData ikon;
  final String label;
  final bool aktif;
  final bool selesai;
  const _TitikLangkah({required this.ikon, required this.label, required this.aktif, required this.selesai});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          width: aktif ? 40 : 34,
          height: aktif ? 40 : 34,
          decoration: BoxDecoration(
            color: selesai ? Warna.kuning : (aktif ? Colors.white : Colors.white24),
            shape: BoxShape.circle,
            boxShadow: aktif ? const [BoxShadow(color: Color(0x40000000), blurRadius: 10, offset: Offset(0, 3))] : null,
          ),
          child: Icon(
            selesai ? Symbols.check_rounded : ikon,
            size: aktif ? 21 : 18,
            fill: 1,
            weight: 600,
            color: selesai ? Warna.navy : (aktif ? Warna.laut : Colors.white),
          ),
        ),
        const SizedBox(height: 4),
        Text(label,
            style: TextStyle(
                fontSize: 11,
                color: aktif || selesai ? Colors.white : Colors.white60,
                fontWeight: aktif ? FontWeight.w800 : FontWeight.w500)),
      ],
    );
  }
}

class _Keuntungan extends StatelessWidget {
  final IconData ikon;
  final String teks;
  const _Keuntungan({required this.ikon, required this.teks});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(color: Warna.lautMuda, borderRadius: BorderRadius.circular(10)),
              child: Icon(ikon, size: 18, color: Warna.laut, fill: 1),
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(teks, style: const TextStyle(color: Warna.teks))),
          ],
        ),
      );
}

class _KartuPilih extends StatelessWidget {
  final IconData ikon;
  final String judul;
  final String sub;
  final bool dipilih;
  final VoidCallback onTap;
  const _KartuPilih(
      {required this.ikon, required this.judul, required this.sub, required this.dipilih, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: dipilih ? Warna.laut : Warna.garis, width: dipilih ? 2 : 1),
        boxShadow: dipilih
            ? [BoxShadow(color: Warna.laut.withValues(alpha: .18), blurRadius: 14, offset: const Offset(0, 5))]
            : null,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    gradient: dipilih ? Warna.gradasi : null,
                    color: dipilih ? null : Warna.lautMuda,
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: Icon(ikon, color: dipilih ? Colors.white : Warna.laut, fill: 1, size: 28),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(judul, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Warna.teks)),
                      Text(sub, style: const TextStyle(color: Warna.redup, fontSize: 13)),
                    ],
                  ),
                ),
                Icon(
                  dipilih ? Symbols.radio_button_checked_rounded : Symbols.radio_button_unchecked_rounded,
                  color: dipilih ? Warna.laut : Warna.garis,
                  fill: 1,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Pratinjau plat nomor (gaya plat putih Indonesia).
class _Plat extends StatelessWidget {
  final String teks;
  const _Plat({required this.teks});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Warna.teks, width: 3),
        boxShadow: const [BoxShadow(color: Color(0x1A000000), blurRadius: 8, offset: Offset(0, 3))],
      ),
      child: Text(teks,
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: 2, color: Warna.teks)),
    );
  }
}

class _KotakFoto extends StatelessWidget {
  final String label;
  final String petunjuk;
  final _Foto foto;
  final VoidCallback? onTap;
  const _KotakFoto({required this.label, required this.petunjuk, required this.foto, this.onTap});

  @override
  Widget build(BuildContext context) {
    final ada = foto.path != null;
    Widget? gambar;
    if (foto.bytes != null) {
      gambar = Image.memory(foto.bytes!, fit: BoxFit.cover);
    } else if (foto.link != null) {
      gambar = Image.network(foto.link!, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox());
    }
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: ada ? const Color(0xFF12A16B) : Warna.garis, width: ada ? 2 : 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    gambar ??
                        Container(
                          margin: const EdgeInsets.all(8),
                          decoration: BoxDecoration(color: Warna.lautMuda, borderRadius: BorderRadius.circular(14)),
                          child: const Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Symbols.add_a_photo_rounded, size: 32, color: Warna.laut, fill: 1),
                              SizedBox(height: 4),
                              Text('Ketuk untuk foto',
                                  style: TextStyle(fontSize: 12, color: Warna.laut, fontWeight: FontWeight.w700)),
                            ],
                          ),
                        ),
                    if (foto.mengunggah)
                      Container(
                        color: Colors.black38,
                        child: const Center(child: CircularProgressIndicator(color: Colors.white)),
                      ),
                    if (ada && !foto.mengunggah)
                      const Positioned(
                        top: 8,
                        right: 8,
                        child: CircleAvatar(
                          radius: 13,
                          backgroundColor: Colors.white,
                          child: Icon(Symbols.check_circle_rounded, color: Color(0xFF12A16B), fill: 1, size: 24),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: const TextStyle(fontWeight: FontWeight.w800, color: Warna.teks)),
                    const SizedBox(height: 2),
                    Text(
                      ada ? 'Ketuk untuk ganti' : petunjuk,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5, color: Warna.redup, height: 1.25),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniFoto extends StatelessWidget {
  final _Foto foto;
  const _MiniFoto({required this.foto});

  @override
  Widget build(BuildContext context) {
    Widget isi;
    if (foto.bytes != null) {
      isi = Image.memory(foto.bytes!, fit: BoxFit.cover);
    } else if (foto.link != null) {
      isi = Image.network(foto.link!, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox());
    } else {
      isi = Container(
        color: Warna.lautMuda,
        child: Icon(foto.path != null ? Symbols.check_rounded : Symbols.image_rounded, color: Warna.laut),
      );
    }
    return AspectRatio(aspectRatio: 1, child: ClipRRect(borderRadius: BorderRadius.circular(12), child: isi));
  }
}
