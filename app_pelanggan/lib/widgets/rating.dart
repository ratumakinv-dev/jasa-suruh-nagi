import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../theme.dart';

const _kataNilai = ['', 'Buruk', 'Kurang', 'Cukup', 'Baik', 'Sangat baik'];

/// Lima bintang yang bisa diketuk.
class PilihBintang extends StatelessWidget {
  final int nilai;
  final ValueChanged<int> onPilih;
  final double ukuran;
  const PilihBintang({super.key, required this.nilai, required this.onPilih, this.ukuran = 40});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 1; i <= 5; i++)
          IconButton(
            iconSize: ukuran,
            padding: const EdgeInsets.symmetric(horizontal: 2),
            constraints: const BoxConstraints(),
            tooltip: '$i bintang',
            onPressed: () => onPilih(i),
            icon: Icon(
              Symbols.star_rounded,
              fill: i <= nilai ? 1 : 0,
              color: i <= nilai ? const Color(0xFFF2A900) : Colors.black26,
            ),
          ),
      ],
    );
  }
}

/// Teks kecil "★ 4.8 (12)".
class LabelRating extends StatelessWidget {
  final double? rata;
  final int jumlah;
  const LabelRating({super.key, required this.rata, required this.jumlah});

  @override
  Widget build(BuildContext context) {
    if (rata == null || jumlah == 0) {
      return const Text('Mitra baru', style: TextStyle(color: Colors.black54));
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Symbols.star_rounded, fill: 1, color: Color(0xFFF2A900), size: 18),
        const SizedBox(width: 2),
        Text('${rata!.toStringAsFixed(1)} ($jumlah)',
            style: const TextStyle(fontWeight: FontWeight.w600)),
      ],
    );
  }
}

/// Kartu penilaian setelah order selesai.
class FormRating extends StatefulWidget {
  final String judul;
  final String petunjukKomentar;
  final Future<void> Function(int nilai, String komentar) onKirim;
  const FormRating({
    super.key,
    required this.judul,
    required this.onKirim,
    this.petunjukKomentar = 'Komentar (boleh kosong)',
  });

  @override
  State<FormRating> createState() => _FormRatingState();
}

class _FormRatingState extends State<FormRating> {
  int _nilai = 0;
  final _komentar = TextEditingController();
  bool _kirim = false;
  bool _selesai = false;

  Future<void> _simpan() async {
    setState(() => _kirim = true);
    try {
      await widget.onKirim(_nilai, _komentar.text);
      if (mounted) setState(() => _selesai = true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal mengirim penilaian: $e')));
      }
    } finally {
      if (mounted) setState(() => _kirim = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
      child: _selesai
          ? const Row(
              children: [
                Icon(Symbols.check_circle_rounded, color: Warna.laut),
                SizedBox(width: 8),
                Expanded(child: Text('Terima kasih atas penilaian Anda!')),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(widget.judul,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                PilihBintang(nilai: _nilai, onPilih: (v) => setState(() => _nilai = v)),
                Text(_kataNilai[_nilai],
                    textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54)),
                const SizedBox(height: 8),
                TextField(
                  controller: _komentar,
                  maxLines: 2,
                  maxLength: 200,
                  decoration: InputDecoration(labelText: widget.petunjukKomentar),
                ),
                FilledButton(
                  onPressed: (_nilai == 0 || _kirim) ? null : _simpan,
                  child: Text(_kirim ? 'Mengirim…' : 'Kirim penilaian'),
                ),
              ],
            ),
    );
  }
}
