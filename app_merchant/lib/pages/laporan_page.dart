import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/api.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/jsn_ui.dart';

/// Laporan & keuangan toko per bulan.
class LaporanPage extends StatefulWidget {
  final Toko toko;
  const LaporanPage({super.key, required this.toko});

  @override
  State<LaporanPage> createState() => _LaporanPageState();
}

class _LaporanPageState extends State<LaporanPage> {
  late DateTime _bulan = DateTime(DateTime.now().year, DateTime.now().month);
  List<Pesanan> _data = [];
  bool _muat = true;
  String? _galat;

  @override
  void initState() {
    super.initState();
    _ambil();
  }

  Future<void> _ambil() async {
    setState(() {
      _muat = true;
      _galat = null;
    });
    try {
      final d = await Api.riwayat(_bulan, DateTime(_bulan.year, _bulan.month + 1));
      if (mounted) setState(() => _data = d);
    } catch (e) {
      if (mounted) setState(() => _galat = '$e');
    } finally {
      if (mounted) setState(() => _muat = false);
    }
  }

  List<Pesanan> get _terjual => _data.where((p) => p.diambil).toList();

  @override
  Widget build(BuildContext context) {
    final terjual = _terjual;
    final kotor = terjual.fold<int>(0, (s, p) => s + p.totalMakanan);
    final komisi = terjual.fold<int>(0, (s, p) => s + komisiAplikasi(p.totalMakanan));
    final batal = _data.where((p) => p.status == 'batal').length;

    // per minggu (M1 = tgl 1–7, dst.)
    final jumlahMinggu = ((DateTime(_bulan.year, _bulan.month + 1, 0).day) / 7).ceil();
    final penjualan = List<int>.filled(jumlahMinggu, 0);
    final pesanan = List<int>.filled(jumlahMinggu, 0);
    for (final p in terjual) {
      final m = ((p.dibuat.day - 1) ~/ 7).clamp(0, jumlahMinggu - 1);
      penjualan[m] += p.totalMakanan;
      pesanan[m]++;
    }

    // menu terlaris
    final laris = <String, int>{};
    for (final p in terjual) {
      for (final i in p.items) {
        laris[i.nama] = (laris[i.nama] ?? 0) + i.jumlah;
      }
    }
    final urutLaris = laris.entries.toList()..sort((a, b) => b.value.compareTo(a.value));

    return Scaffold(
      backgroundColor: Warna.pasir,
      appBar: AppBar(backgroundColor: Colors.white, title: const Text('Laporan & Keuangan')),
      body: RefreshIndicator(
        onRefresh: _ambil,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Align(alignment: Alignment.centerLeft, child: _pilihBulan()),
          const SizedBox(height: 12),
          if (_muat)
            const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
          else if (_galat != null)
            Kartu(child: Text('Gagal memuat laporan: $_galat', style: const TextStyle(color: Warna.tenun)))
          else ...[
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Color(0xFF1E5FD6), Warna.laut]),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Total Pendapatan Bersih', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
                Text(rupiah(kotor - komisi),
                    style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Text('Total Pesanan: ${terjual.length}  •  Dibatalkan: $batal',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                Text('Komisi Aplikasi: ${komisi == 0 ? 'Rp0 (gratis masa uji coba)' : '-${rupiah(komisi)}'}',
                    style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
              ]),
            ),
            const SizedBox(height: 14),
            Kartu(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Grafik Penjualan Mingguan', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                const SizedBox(height: 4),
                const Row(children: [
                  _Legenda(Warna.laut, 'Penjualan (Rp)'),
                  SizedBox(width: 14),
                  _Legenda(Warna.kuning, 'Jumlah pesanan'),
                ]),
                const SizedBox(height: 12),
                SizedBox(height: 180, child: _Grafik(penjualan: penjualan, pesanan: pesanan)),
              ]),
            ),
            if (urutLaris.isNotEmpty) ...[
              const SizedBox(height: 14),
              Kartu(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Menu Terlaris', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                  const SizedBox(height: 8),
                  for (var i = 0; i < math.min(5, urutLaris.length); i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(children: [
                        SizedBox(
                            width: 22,
                            child: Text('${i + 1}.', style: const TextStyle(fontWeight: FontWeight.w800, color: Warna.redup))),
                        Expanded(child: Text(urutLaris[i].key, style: const TextStyle(fontWeight: FontWeight.w600))),
                        Text('${urutLaris[i].value} terjual', style: const TextStyle(color: Warna.redup)),
                      ]),
                    ),
                ]),
              ),
            ],
            const SizedBox(height: 16),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
                foregroundColor: Warna.laut,
                side: const BorderSide(color: Warna.laut, width: 1.5),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: _data.isEmpty ? null : _salinCsv,
              icon: const Icon(Symbols.download_rounded),
              label: const Text('Unduh Laporan (salin ke Excel)'),
            ),
            const SizedBox(height: 10),
            TombolBiru(
              label: 'Bagikan Ringkasan (WhatsApp)',
              ikon: Symbols.share_rounded,
              onPressed: () => _bagikan(kotor, komisi, terjual.length, batal),
            ),
            const SizedBox(height: 14),
            const Kartu(
              warna: Warna.kuningMuda,
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Symbols.info_rounded, color: Color(0xFF8A6200), fill: 1, size: 20),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                      'Pembayaran makanan diterima tunai langsung dari kurir saat serah terima, '
                      'jadi belum ada saldo yang perlu ditarik. Fitur saldo & pencairan menyusul.',
                      style: TextStyle(color: Color(0xFF8A6200), fontSize: 12.5)),
                ),
              ]),
            ),
          ],
        ]),
      ),
    );
  }

  Widget _pilihBulan() {
    final kini = DateTime.now();
    final pilihan = [for (var i = 0; i < 12; i++) DateTime(kini.year, kini.month - i)];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Warna.garis),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<DateTime>(
          value: _bulan,
          icon: const Icon(Symbols.expand_more_rounded),
          items: [
            for (final b in pilihan)
              DropdownMenuItem(
                value: b,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Symbols.calendar_month_rounded, size: 18, color: Warna.laut),
                  const SizedBox(width: 6),
                  Text(b.year == kini.year && b.month == kini.month
                      ? 'Bulan Ini / ${namaBulan[b.month - 1]} ${b.year}'
                      : '${namaBulanPanjang[b.month - 1]} ${b.year}'),
                ]),
              ),
          ],
          onChanged: (b) {
            if (b == null) return;
            setState(() => _bulan = b);
            _ambil();
          },
        ),
      ),
    );
  }

  Future<void> _salinCsv() async {
    String esc(String? s) => '"${(s ?? '').replaceAll('"', '""')}"';
    final b = StringBuffer('Nomor,Tanggal,Jam,Pelanggan,Kurir,Item,Total,Komisi,Bersih,Status\n');
    for (final p in _data) {
      final (status, _) = statusPesanan(p.status, p.statusMerchant);
      final komisi = p.diambil ? komisiAplikasi(p.totalMakanan) : 0;
      b.writeln([
        p.kode,
        '${p.dibuat.year}-${duaAngka(p.dibuat.month)}-${duaAngka(p.dibuat.day)}',
        jamMenit(p.dibuat),
        esc(p.pelangganNama),
        esc(p.mitraNama),
        esc(ringkasItem(p.items, maks: 50)),
        p.totalMakanan,
        komisi,
        p.diambil ? p.totalMakanan - komisi : 0,
        status,
      ].join(','));
    }
    await Clipboard.setData(ClipboardData(text: b.toString()));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('Laporan CSV disalin. Tempel di Excel / Google Sheets.'),
    ));
  }

  Future<void> _bagikan(int kotor, int komisi, int jumlah, int batal) async {
    final teks = 'Laporan ${widget.toko.nama} — ${namaBulanPanjang[_bulan.month - 1]} ${_bulan.year}\n'
        'Pendapatan bersih: ${rupiah(kotor - komisi)}\n'
        'Total pesanan: $jumlah (dibatalkan: $batal)\n'
        'Komisi aplikasi: ${rupiah(komisi)}\n'
        '— JSN Merchant';
    await launchUrl(Uri.parse('https://wa.me/?text=${Uri.encodeComponent(teks)}'), mode: LaunchMode.externalApplication);
  }
}

class _Legenda extends StatelessWidget {
  final Color warna;
  final String teks;
  const _Legenda(this.warna, this.teks);

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: warna, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 5),
        Text(teks, style: const TextStyle(fontSize: 11.5, color: Warna.redup)),
      ]);
}

/// Grafik batang berpasangan per minggu: penjualan (biru) & jumlah pesanan (kuning).
class _Grafik extends StatelessWidget {
  final List<int> penjualan;
  final List<int> pesanan;
  const _Grafik({required this.penjualan, required this.pesanan});

  @override
  Widget build(BuildContext context) {
    final maksRp = penjualan.fold<int>(0, math.max);
    final maksN = pesanan.fold<int>(0, math.max);
    return LayoutBuilder(builder: (_, c) {
      final tinggi = c.maxHeight - 34;
      return Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < penjualan.length; i++)
            Expanded(
              child: Tooltip(
                message: 'M${i + 1}: ${rupiah(penjualan[i])} · ${pesanan[i]} pesanan',
                child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                  Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                    _batang(maksRp == 0 ? 0 : tinggi * penjualan[i] / maksRp, Warna.laut),
                    const SizedBox(width: 4),
                    _batang(maksN == 0 ? 0 : tinggi * pesanan[i] / maksN, Warna.kuning),
                  ]),
                  const SizedBox(height: 6),
                  Text('M${i + 1}', style: const TextStyle(fontSize: 12, color: Warna.redup, fontWeight: FontWeight.w700)),
                ]),
              ),
            ),
        ],
      );
    });
  }

  Widget _batang(double h, Color warna) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: math.max(h, 3)),
        duration: const Duration(milliseconds: 600),
        curve: Curves.easeOutCubic,
        builder: (_, v, _) => Container(
          width: 16,
          height: v,
          decoration: BoxDecoration(color: warna, borderRadius: const BorderRadius.vertical(top: Radius.circular(4))),
        ),
      );
}
