import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../services/api.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/jsn_ui.dart';

/// Tambah / ubah satu menu.
class MenuFormPage extends StatefulWidget {
  final String tokoId;
  final Menu? awal;
  final List<String> kategoriAda;
  const MenuFormPage({super.key, required this.tokoId, this.awal, this.kategoriAda = const []});

  @override
  State<MenuFormPage> createState() => _MenuFormPageState();
}

class _MenuFormPageState extends State<MenuFormPage> {
  final _form = GlobalKey<FormState>();
  final _nama = TextEditingController();
  final _harga = TextEditingController();
  final _deskripsi = TextEditingController();
  final _kategori = TextEditingController();
  final _stok = TextEditingController();
  String? _foto;
  Uint8List? _fotoBaru;
  bool _unggah = false;
  bool _tersedia = true;
  bool _simpan = false;

  static const _saranKategori = ['Makanan', 'Minuman', 'Lauk', 'Jajanan', 'Paket'];

  @override
  void initState() {
    super.initState();
    final a = widget.awal;
    if (a != null) {
      _nama.text = a.nama;
      _harga.text = a.harga.toString();
      _deskripsi.text = a.deskripsi ?? '';
      _kategori.text = a.kategori ?? '';
      _foto = a.foto;
      _tersedia = a.tersedia;
      _stok.text = a.stok?.toString() ?? '';
    }
    _harga.addListener(() => setState(() {}));
  }

  void _pesan(String s) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));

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
    final file = await ImagePicker().pickImage(source: sumber, maxWidth: 1000, maxHeight: 1000, imageQuality: 75);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    setState(() {
      _fotoBaru = bytes;
      _unggah = true;
    });
    try {
      final url = await Api.unggahFoto('menu', bytes);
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

  Future<void> _simpanMenu() async {
    if (!_form.currentState!.validate()) return;
    if (_unggah) {
      _pesan('Tunggu foto selesai diunggah.');
      return;
    }
    setState(() => _simpan = true);
    try {
      await Api.simpanMenu(
        id: widget.awal?.id,
        tokoId: widget.tokoId,
        nama: _nama.text.trim(),
        harga: int.parse(_harga.text.replaceAll(RegExp(r'[^0-9]'), '')),
        deskripsi: _deskripsi.text.trim().isEmpty ? null : _deskripsi.text.trim(),
        kategori: _kategori.text.trim().isEmpty ? null : _kategori.text.trim(),
        foto: _foto,
        tersedia: _tersedia && (int.tryParse(_stok.text.trim()) ?? 1) > 0,
        stok: int.tryParse(_stok.text.trim()),
      );
      HapticFeedback.mediumImpact();
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      _pesan('Gagal menyimpan: $e');
    } finally {
      if (mounted) setState(() => _simpan = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ImageProvider? gambar;
    if (_fotoBaru != null) {
      gambar = MemoryImage(_fotoBaru!);
    } else if (_foto != null) {
      gambar = NetworkImage(_foto!);
    }
    final harga = int.tryParse(_harga.text.replaceAll(RegExp(r'[^0-9]'), ''));
    final saran = {...widget.kategoriAda, ..._saranKategori}.toList();
    return Scaffold(
      backgroundColor: Warna.pasir,
      appBar: AppBar(backgroundColor: Colors.white, title: Text(widget.awal == null ? 'Tambah Menu Baru' : 'Ubah Menu')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            GestureDetector(
              onTap: _ambilFoto,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: AspectRatio(
                  aspectRatio: 4 / 3,
                  child: Stack(fit: StackFit.expand, children: [
                    gambar == null
                        ? Container(
                            color: Warna.lautMuda,
                            child: const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                              Icon(Symbols.add_a_photo_rounded, size: 40, color: Warna.laut, fill: 1),
                              SizedBox(height: 6),
                              Text('Foto menu', style: TextStyle(fontWeight: FontWeight.w800, color: Warna.laut)),
                              Text('Foto yang menggugah selera lebih laris',
                                  style: TextStyle(fontSize: 12, color: Warna.redup)),
                            ]),
                          )
                        : Image(image: gambar, fit: BoxFit.cover),
                    if (_unggah)
                      Container(color: Colors.black38, child: const Center(child: CircularProgressIndicator(color: Colors.white))),
                  ]),
                ),
              ),
            ),
            const SizedBox(height: 18),
            TextFormField(
              controller: _nama,
              textCapitalization: TextCapitalization.sentences,
              decoration: _dekor(Symbols.restaurant_rounded, 'Nama menu, mis. Ikan kuah asam'),
              validator: (v) => (v ?? '').trim().isEmpty ? 'Tulis nama menu' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _harga,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: _dekor(Symbols.payments_rounded, 'Harga, mis. 25000').copyWith(
                helperText: harga == null ? null : 'Tampil sebagai ${rupiah(harga)}',
              ),
              validator: (v) {
                final n = int.tryParse((v ?? '').trim());
                return (n == null || n <= 0) ? 'Tulis harga' : null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _kategori,
              textCapitalization: TextCapitalization.words,
              decoration: _dekor(Symbols.category_rounded, 'Kategori (boleh kosong)'),
            ),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final k in saran)
                ActionChip(
                  label: Text(k),
                  onPressed: () => setState(() => _kategori.text = k),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(99)),
                ),
            ]),
            const SizedBox(height: 12),
            TextFormField(
              controller: _deskripsi,
              maxLines: 2,
              maxLength: 200,
              decoration: _dekor(Symbols.description_rounded, 'Keterangan (boleh kosong), mis. porsi besar, pedas'),
            ),
            Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              child: SwitchListTile(
                value: _tersedia,
                onChanged: (v) => setState(() => _tersedia = v),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                title: Text(_tersedia ? 'Tersedia' : 'Habis', style: const TextStyle(fontWeight: FontWeight.w800)),
                subtitle: const Text('Menu yang habis tidak bisa dipesan pelanggan'),
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _stok,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: _dekor(Symbols.inventory_2_rounded, 'Stok, mis. 50 (kosongkan bila tidak dihitung)').copyWith(
                suffixText: 'porsi',
                helperText: 'Stok berkurang otomatis setiap dipesan. Saat habis, menu otomatis "Habis".',
                helperMaxLines: 2,
              ),
              validator: (v) {
                if ((v ?? '').trim().isEmpty) return null;
                final n = int.tryParse(v!.trim());
                return (n == null || n > 99999) ? 'Stok tidak valid' : null;
              },
            ),
            const SizedBox(height: 20),
            TombolBiru(label: 'SIMPAN & PUBLIKASIKAN', memuat: _simpan, onPressed: _simpanMenu),
          ],
        ),
      ),
    );
  }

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
