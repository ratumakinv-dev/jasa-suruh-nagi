import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../services/api.dart';
import '../theme.dart';
import '../util.dart';
import 'jsn_ui.dart';

/// Kartu "PESANAN BARU!" di tengah layar dengan hitung mundur sampai batas jawab toko.
class KartuPesananBaru extends StatelessWidget {
  final Pesanan pesanan;
  final int jumlahBaru;
  final bool proses;
  final VoidCallback onTolak;
  final VoidCallback onTerima;
  final VoidCallback onTutup;
  const KartuPesananBaru({
    super.key,
    required this.pesanan,
    required this.jumlahBaru,
    required this.proses,
    required this.onTolak,
    required this.onTerima,
    required this.onTutup,
  });

  static const _batas = 300; // detik, sama dengan _batas_jawab_toko() di database

  @override
  Widget build(BuildContext context) {
    final p = pesanan;
    final batas = p.batasJawab ?? p.dibuat.add(const Duration(seconds: _batas));
    final sisa = batas.difference(DateTime.now()).inSeconds.clamp(0, _batas);
    final teks = sisa >= 60 ? '${sisa ~/ 60}:${duaAngka(sisa % 60)}' : '${sisa}d';
    return Positioned.fill(
      child: Container(
        color: const Color(0xB3081A33),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 22),
        child: SafeArea(
          child: SingleChildScrollView(
            child: Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(children: [
                      if (jumlahBaru > 1) Lencana('$jumlahBaru pesanan baru', const Color(0xFFE07A00)),
                      const Spacer(),
                      IconButton(
                        tooltip: 'Nanti saja',
                        visualDensity: VisualDensity.compact,
                        onPressed: onTutup,
                        icon: const Icon(Symbols.close_rounded, color: Warna.redup),
                      ),
                    ]),
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      const Sinyal(),
                      const SizedBox(width: 8),
                      CincinHitung(nilai: sisa / _batas, teks: teks, genting: sisa <= 60),
                      const SizedBox(width: 8),
                      const Sinyal(kanan: true),
                    ]),
                    const SizedBox(height: 12),
                    const Text('PESANAN BARU!',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Warna.navy, letterSpacing: .5)),
                    Text('#${p.kode}', textAlign: TextAlign.center, style: const TextStyle(color: Warna.redup)),
                    if (p.ambilSendiri || p.alatMakan) ...[
                      const SizedBox(height: 8),
                      Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 4, children: [
                        if (p.ambilSendiri) const Lencana('AMBIL SENDIRI · tanpa kurir', hijauTua),
                        if (p.alatMakan) const Lencana('Minta alat makan', Warna.laut),
                      ]),
                    ],
                    const SizedBox(height: 14),
                    const Divider(height: 1, color: Warna.garis),
                    const SizedBox(height: 10),
                    const Text('Pelanggan:', style: TextStyle(fontSize: 12, color: Warna.redup)),
                    const SizedBox(height: 4),
                    Row(children: [
                      CircleAvatar(
                        radius: 14,
                        backgroundColor: Warna.lautMuda,
                        backgroundImage: p.pelangganFoto == null ? null : NetworkImage(p.pelangganFoto!),
                        child: p.pelangganFoto == null
                            ? Text(p.pelangganNama.characters.first.toUpperCase(),
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Warna.laut))
                            : null,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(p.pelangganNama,
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: Warna.teks)),
                      ),
                    ]),
                    const SizedBox(height: 10),
                    const Divider(height: 1, color: Warna.garis),
                    const SizedBox(height: 10),
                    for (final i in p.items.take(6))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text('•  ${i.jumlah}x ${i.nama}${(i.opsi ?? '').isEmpty ? '' : ' — ${i.opsi}'}'
                            '${(i.catatan ?? '').isEmpty ? '' : ' (${i.catatan})'}',
                            style: const TextStyle(color: Warna.teks, fontSize: 14.5)),
                      ),
                    if (p.items.length > 6)
                      Text('…dan ${p.items.length - 6} menu lain', style: const TextStyle(color: Warna.redup)),
                    const SizedBox(height: 4),
                    Text('Total: ${rupiah(p.totalMakanan)}',
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: Warna.teks)),
                    if ((p.catatan ?? '').trim().isNotEmpty) ...[
                      const SizedBox(height: 10),
                      const Divider(height: 1, color: Warna.garis),
                      const SizedBox(height: 10),
                      const Text('Catatan:', style: TextStyle(fontSize: 12, color: Warna.redup)),
                      Text(p.catatan!.trim(), style: const TextStyle(color: Warna.teks)),
                    ],
                    const SizedBox(height: 18),
                    Row(children: [
                      SizedBox(
                        height: 52,
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(92, 52),
                            foregroundColor: Warna.tenun,
                            side: const BorderSide(color: Warna.tenun, width: 1.5),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: proses ? null : onTolak,
                          child: const Text('Tolak', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: TombolBiru(label: 'TERIMA PESANAN', memuat: proses, onPressed: proses ? null : onTerima)),
                    ]),
                    if (sisa == 0)
                      const Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: Text('Waktu habis — pesanan akan dibatalkan otomatis.',
                            textAlign: TextAlign.center, style: TextStyle(color: Warna.tenun, fontSize: 12.5)),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
