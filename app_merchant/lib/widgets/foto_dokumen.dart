import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../theme.dart';

/// Status satu foto dokumen di formulir.
class FotoDok {
  String? path; // sudah tersimpan di server
  Uint8List? bytes; // pratinjau foto baru
  String? link; // link sementara foto lama
  bool mengunggah = false;
}

class KotakFoto extends StatelessWidget {
  final String label;
  final String petunjuk;
  final FotoDok foto;
  final VoidCallback? onTap;
  const KotakFoto({required this.label, required this.petunjuk, required this.foto, this.onTap});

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

class MiniFoto extends StatelessWidget {
  final FotoDok foto;
  const MiniFoto({required this.foto});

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
