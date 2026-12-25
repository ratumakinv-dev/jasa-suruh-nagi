import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../services/api.dart';
import '../theme.dart';
import '../widgets/hapus_akun.dart';

/// Pendaftaran mitra: data diri + 4 foto dokumen.
/// Bila [awal] berisi pendaftaran yang ditolak, halaman ini menjadi "Perbaiki & ajukan ulang".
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

class _DaftarPageState extends State<DaftarPage> {
  final _form = GlobalKey<FormState>();
  final _nama = TextEditingController();
  final _hp = TextEditingController();
  final _plat = TextEditingController();
  final _picker = ImagePicker();
  final _foto = {for (final d in jenisDokumen) d.kode: _Foto()};
  String _kendaraan = 'motor';
  bool _kirim = false;

  bool get _perbaiki => widget.awal?.statusVerifikasi == 'ditolak';

  @override
  void initState() {
    super.initState();
    Api.profilSaya().then((p) {
      if (p == null || !mounted) return;
      _nama.text = (p['nama'] as String?) ?? '';
      _hp.text = (p['no_hp'] as String?) ?? '';
    });
    final a = widget.awal;
    if (a != null) {
      _kendaraan = a.kendaraan;
      _plat.text = a.plat ?? '';
      for (final e in a.foto.entries) {
        final path = e.value;
        if (path == null) continue;
        _foto[e.key]!.path = path;
        Api.linkDokumen(path).then((l) {
          if (mounted) setState(() => _foto[e.key]!.link = l);
        }).catchError((_) {});
      }
    }
  }

  String _rapikanHp(String v) {
    var s = v.replaceAll(RegExp(r'[^0-9]'), '');
    if (s.startsWith('0')) s = '62${s.substring(1)}';
    return s;
  }

  Future<void> _ambil(String jenis) async {
    final sumber = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Symbols.photo_camera_rounded, fill: 1),
              title: const Text('Ambil dengan kamera'),
              onTap: () => Navigator.pop(c, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Symbols.photo_library_rounded, fill: 1),
              title: const Text('Pilih dari galeri'),
              onTap: () => Navigator.pop(c, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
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
    } catch (e) {
      if (mounted) {
        setState(() => f.bytes = null);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Foto gagal diunggah: $e')));
      }
    } finally {
      if (mounted) setState(() => f.mengunggah = false);
    }
  }

  Future<void> _daftar() async {
    if (!_form.currentState!.validate()) return;
    final kurang = jenisDokumen.where((d) => _foto[d.kode]!.path == null).map((d) => d.label).toList();
    if (kurang.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Lengkapi foto: ${kurang.join(', ')}')));
      return;
    }
    if (_foto.values.any((f) => f.mengunggah)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Tunggu foto selesai diunggah')));
      return;
    }
    setState(() => _kirim = true);
    try {
      await Api.daftar(
        nama: _nama.text.trim(),
        noHp: _rapikanHp(_hp.text),
        kendaraan: _kendaraan,
        plat: _plat.text.trim().toUpperCase(),
        foto: {for (final e in _foto.entries) e.key: e.value.path!},
        ajukanUlang: _perbaiki,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal mengirim: $e')));
      }
    } finally {
      // Selalu periksa ulang: bila data sudah tersimpan, layar pindah ke "Menunggu verifikasi".
      widget.onSelesai();
      if (mounted) setState(() => _kirim = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final selesai = _foto.values.where((f) => f.path != null).length;
    return Scaffold(
      appBar: AppBar(title: Text(_perbaiki ? 'Perbaiki pendaftaran' : 'Daftar jadi mitra')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            if (_perbaiki)
              Container(
                padding: const EdgeInsets.all(14),
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: Warna.tenun.withValues(alpha: .08),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Warna.tenun.withValues(alpha: .3)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Symbols.error_rounded, color: Warna.tenun, fill: 1),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Perlu diperbaiki: ${widget.awal?.alasanTolak ?? '-'}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              )
            else
              const Padding(
                padding: EdgeInsets.only(bottom: 16),
                child: Text(
                  'Isi data dan unggah foto dokumen. Admin akan memeriksa sebelum Anda bisa menerima order.',
                  style: TextStyle(fontSize: 15, color: Warna.redup),
                ),
              ),
            TextFormField(
              controller: _nama,
              decoration: const InputDecoration(labelText: 'Nama lengkap (sesuai KTP)'),
              validator: (v) => (v ?? '').trim().isEmpty ? 'Wajib diisi' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _hp,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Nomor HP / WhatsApp', hintText: '0812…'),
              validator: (v) {
                final s = _rapikanHp(v ?? '');
                return (s.length < 10 || !s.startsWith('62')) ? 'Nomor HP belum benar' : null;
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _kendaraan,
              decoration: const InputDecoration(labelText: 'Kendaraan'),
              items: const [
                DropdownMenuItem(value: 'motor', child: Text('Motor')),
                DropdownMenuItem(value: 'mobil', child: Text('Mobil')),
                DropdownMenuItem(value: 'pickup', child: Text('Pick-up')),
              ],
              onChanged: (v) => setState(() => _kendaraan = v ?? 'motor'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _plat,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(labelText: 'Nomor plat', hintText: 'EB 1234 XX'),
              validator: (v) => (v ?? '').trim().isEmpty ? 'Wajib diisi' : null,
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                const Expanded(
                  child: Text('Foto dokumen', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                ),
                Text('$selesai/4', style: const TextStyle(color: Warna.redup, fontWeight: FontWeight.w600)),
              ],
            ),
            const SizedBox(height: 4),
            const Text('Foto di tempat terang. Data hanya dilihat admin JSN.',
                style: TextStyle(color: Warna.redup, fontSize: 13)),
            const SizedBox(height: 12),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: .82,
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
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _kirim ? null : _daftar,
              child: Text(_kirim ? 'Mengirim…' : (_perbaiki ? 'Ajukan ulang' : 'Kirim pendaftaran')),
            ),
            TextButton(onPressed: Api.keluar, child: const Text('Keluar')),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: Warna.tenun),
              onPressed: _kirim ? null : () => konfirmasiHapusAkun(context),
              child: const Text('Hapus akun'),
            ),
          ],
        ),
      ),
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
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: ada ? Warna.laut : Warna.garis, width: ada ? 1.6 : 1),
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
                          color: Warna.lautMuda,
                          child: const Icon(Symbols.add_a_photo_rounded, size: 34, color: Warna.laut, fill: 1),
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
                          child: Icon(Symbols.check_circle_rounded, color: Warna.laut, fill: 1, size: 24),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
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
