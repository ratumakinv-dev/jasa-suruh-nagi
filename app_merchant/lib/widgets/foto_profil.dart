import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../theme.dart';

/// Pilih foto profil dari kamera depan atau galeri. null bila dibatalkan.
Future<Uint8List?> pilihFotoProfil(BuildContext context) async {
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
  if (sumber == null) return null;
  final file = await ImagePicker().pickImage(
      source: sumber, maxWidth: 800, maxHeight: 800, imageQuality: 80, preferredCameraDevice: CameraDevice.front);
  return file?.readAsBytes();
}

/// Avatar bulat dengan tombol kamera kecil.
class AvatarUbah extends StatelessWidget {
  final String? foto;
  final String nama;
  final double ukuran;
  final bool memuat;
  final VoidCallback? onTap;
  const AvatarUbah({super.key, this.foto, required this.nama, this.ukuran = 92, this.memuat = false, this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: memuat ? null : onTap,
      child: SizedBox(
        width: ukuran,
        height: ukuran,
        child: Stack(children: [
          Container(
            width: ukuran,
            height: ukuran,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Warna.lautMuda,
              border: Border.all(color: Colors.white, width: 3),
              image: foto == null ? null : DecorationImage(image: NetworkImage(foto!), fit: BoxFit.cover),
            ),
            alignment: Alignment.center,
            child: memuat
                ? const CircularProgressIndicator()
                : foto != null
                    ? null
                    : Text(nama.trim().isEmpty ? '?' : nama.trim().characters.first.toUpperCase(),
                        style: TextStyle(fontSize: ukuran * .4, fontWeight: FontWeight.w800, color: Warna.laut)),
          ),
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: Warna.kuning,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
              ),
              child: const Icon(Symbols.photo_camera_rounded, size: 16, color: Warna.navy, fill: 1),
            ),
          ),
        ]),
      ),
    );
  }
}
