import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/api.dart';
import '../services/rute.dart';
import '../theme.dart';
import '../util.dart';
import 'makanan_ui.dart';

/// Formulir ulasan toko (bintang + komentar singkat).
class FormUlasanToko extends StatefulWidget {
  final String orderId;
  final String namaToko;
  final VoidCallback? onTerkirim;
  const FormUlasanToko({super.key, required this.orderId, required this.namaToko, this.onTerkirim});

  @override
  State<FormUlasanToko> createState() => _FormUlasanTokoState();
}

class _FormUlasanTokoState extends State<FormUlasanToko> {
  int _nilai = 0;
  final _komentar = TextEditingController();
  bool _kirim = false;
  bool? _sudah;
  final Set<String> _cepat = {};
  static const _pilihanCepat = ['Enak', 'Porsi pas', 'Masih hangat', 'Kemasan rapi', 'Harga bersahabat'];

  @override
  void initState() {
    super.initState();
    Api.sudahUlasToko(widget.orderId).then((v) {
      if (mounted) setState(() => _sudah = v);
    }).catchError((_) {
      if (mounted) setState(() => _sudah = false);
    });
  }

  @override
  void dispose() {
    _komentar.dispose();
    super.dispose();
  }

  Future<void> _kirimUlasan() async {
    setState(() => _kirim = true);
    try {
      final teks = [..._cepat, if (_komentar.text.trim().isNotEmpty) _komentar.text.trim()].join('. ');
      await Api.ulasToko(widget.orderId, _nilai, teks.isEmpty ? null : teks);
      HapticFeedback.mediumImpact();
      if (mounted) setState(() => _sudah = true);
      widget.onTerkirim?.call();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Ulasan gagal dikirim: $e')));
    } finally {
      if (mounted) setState(() => _kirim = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_sudah == null) return const SizedBox.shrink();
    if (_sudah!) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: const Color(0xFFE3F7EE), borderRadius: BorderRadius.circular(16)),
        child: Row(children: [
          const Icon(Symbols.check_circle_rounded, color: hijauMakan, fill: 1),
          const SizedBox(width: 10),
          Expanded(child: Text('Terima kasih atas ulasan untuk ${widget.namaToko}!', style: const TextStyle(fontWeight: FontWeight.w700))),
        ]),
      );
    }
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Bagaimana makanan dari ${widget.namaToko}?',
            textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
        const SizedBox(height: 6),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var i = 1; i <= 5; i++)
            IconButton(
              visualDensity: VisualDensity.compact,
              onPressed: () {
                HapticFeedback.selectionClick();
                setState(() => _nilai = i);
              },
              icon: Icon(Symbols.star_rounded, size: 36, fill: i <= _nilai ? 1 : 0, color: i <= _nilai ? Warna.kuning : Warna.redup),
            ),
        ]),
        if (_nilai > 0) ...[
          const SizedBox(height: 4),
          Wrap(spacing: 6, runSpacing: 6, alignment: WrapAlignment.center, children: [
            for (final p in _pilihanCepat)
              FilterChip(
                label: Text(p),
                selected: _cepat.contains(p),
                showCheckmark: false,
                selectedColor: const Color(0xFFE3F7EE),
                side: BorderSide(color: _cepat.contains(p) ? hijauMakan : Warna.garis),
                onSelected: (v) => setState(() => v ? _cepat.add(p) : _cepat.remove(p)),
              ),
          ]),
          const SizedBox(height: 8),
          TextField(
            controller: _komentar,
            maxLength: 200,
            maxLines: 2,
            decoration: InputDecoration(
              hintText: 'Ceritakan pengalaman Anda (boleh kosong)',
              filled: true,
              fillColor: Warna.pasir,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
            ),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48), backgroundColor: hijauMakan),
            onPressed: _kirim ? null : _kirimUlasan,
            child: Text(_kirim ? 'Mengirim…' : 'Kirim ulasan'),
          ),
        ],
      ]),
    );
  }
}

/// Tampilan lacak pesanan AMBIL SENDIRI (tanpa kurir).
class LacakAmbilSendiri extends StatelessWidget {
  final Map<String, dynamic> order;
  final List<Map<String, dynamic>> items;
  final VoidCallback onBatalkan;
  final bool membatalkan;
  const LacakAmbilSendiri({
    super.key,
    required this.order,
    required this.items,
    required this.onBatalkan,
    this.membatalkan = false,
  });

  @override
  Widget build(BuildContext context) {
    final o = order;
    final status = o['status'] as String;
    final sm = o['status_merchant'] as String?;
    final kode = o['kode_ambil'] as String?;
    final total = (o['total_makanan'] as num?)?.toInt() ?? 0;
    final selesai = status == 'selesai';
    final tahap = selesai ? 3 : (sm == 'siap' ? 2 : (sm == 'diproses' ? 1 : 0));
    final estimasi = (o['estimasi_menit'] as num?)?.toInt();
    final diproses = o['diproses_at'] == null ? null : DateTime.parse(o['diproses_at'] as String).toLocal();
    final target = diproses != null && estimasi != null ? diproses.add(Duration(minutes: estimasi)) : null;
    String jam(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    final (judul, sub, ikon, warna) = switch (tahap) {
      0 => ('Menunggu toko menerima', 'Toko punya waktu 5 menit untuk menjawab.', Symbols.hourglass_top_rounded, const Color(0xFFE07A00)),
      1 => (
          'Sedang disiapkan',
          target == null ? 'Toko sedang menyiapkan pesanan Anda.' : 'Perkiraan siap pukul ${jam(target)}. Silakan menuju toko.',
          Symbols.skillet_rounded,
          Warna.laut,
        ),
      2 => ('Pesanan siap diambil!', 'Datang ke kasir dan tunjukkan kode di bawah.', Symbols.shopping_bag_rounded, hijauMakan),
      _ => ('Pesanan sudah diambil', 'Selamat menikmati!', Symbols.check_circle_rounded, hijauMakan),
    };
    final lokasi = bacaTitik(o['titik_jemput']);

    return ListView(padding: const EdgeInsets.all(16), children: [
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
        child: Column(children: [
          Icon(ikon, color: warna, size: 46, fill: 1),
          const SizedBox(height: 8),
          Text(judul, textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(sub, textAlign: TextAlign.center, style: const TextStyle(color: Warna.redup)),
          const SizedBox(height: 14),
          Row(children: [
            for (var i = 0; i < 4; i++) ...[
              Expanded(
                child: Container(
                  height: 6,
                  decoration: BoxDecoration(color: i <= tahap ? hijauMakan : Warna.garis, borderRadius: BorderRadius.circular(6)),
                ),
              ),
              if (i < 3) const SizedBox(width: 4),
            ],
          ]),
          const SizedBox(height: 6),
          const Row(children: [
            Expanded(child: Text('Dikirim', style: TextStyle(fontSize: 11, color: Warna.redup))),
            Expanded(child: Text('Disiapkan', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: Warna.redup))),
            Expanded(child: Text('Siap', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: Warna.redup))),
            Expanded(child: Text('Diambil', textAlign: TextAlign.end, style: TextStyle(fontSize: 11, color: Warna.redup))),
          ]),
        ]),
      ),
      if (kode != null && !selesai) ...[
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFF0F9A5E), Color(0xFF22B573)]),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(children: [
            const Text('Kode pengambilan', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
            Text(kode, style: const TextStyle(color: Colors.white, fontSize: 52, fontWeight: FontWeight.w800, letterSpacing: 8)),
            const Text('Tunjukkan ke kasir saat mengambil pesanan', style: TextStyle(color: Colors.white70, fontSize: 12.5)),
          ]),
        ),
      ],
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Symbols.storefront_rounded, color: merahMakan, fill: 1),
            const SizedBox(width: 8),
            Expanded(
              child: Text('${o['alamat_jemput'] ?? 'Toko'}', style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
            if (lokasi != null && !selesai)
              TextButton.icon(
                style: TextButton.styleFrom(minimumSize: const Size(0, 36)),
                onPressed: () => launchUrl(
                  Uri.parse('https://www.google.com/maps/dir/?api=1&destination=${lokasi.latitude},${lokasi.longitude}'),
                  mode: LaunchMode.externalApplication,
                ),
                icon: const Icon(Symbols.directions_rounded, size: 18),
                label: const Text('Rute'),
              ),
          ]),
          const Divider(height: 20, color: Warna.garis),
          for (final i in items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${i['jumlah']}x ', style: const TextStyle(fontWeight: FontWeight.w800, color: hijauMakan)),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${i['nama']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                    if (teksOpsiItem(i).isNotEmpty) Text(teksOpsiItem(i), style: const TextStyle(fontSize: 12, color: Warna.redup)),
                  ]),
                ),
                Text(rupiah(((i['harga'] as num?) ?? 0) * ((i['jumlah'] as num?) ?? 0))),
              ]),
            ),
          const Divider(height: 20, color: Warna.garis),
          Row(children: [
            const Expanded(child: Text('Bayar tunai di kasir', style: TextStyle(fontWeight: FontWeight.w800))),
            Text(rupiah(total), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: Warna.navy)),
          ]),
          if (o['alat_makan'] == true)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text('Minta alat makan', style: TextStyle(fontSize: 12.5, color: Warna.redup)),
            ),
        ]),
      ),
      if (selesai) ...[
        const SizedBox(height: 12),
        FormUlasanToko(orderId: o['id'] as String, namaToko: '${o['alamat_jemput'] ?? 'toko'}'.split(' · ').first),
      ] else if (tahap == 0) ...[
        const SizedBox(height: 16),
        OutlinedButton(
          style: OutlinedButton.styleFrom(foregroundColor: Warna.tenun, side: const BorderSide(color: Warna.tenun)),
          onPressed: membatalkan ? null : onBatalkan,
          child: Text(membatalkan ? 'Membatalkan…' : 'Batalkan pesanan'),
        ),
      ],
    ]);
  }
}

/// Teks varian dari order_item.opsi (list {grup, nama, harga}).
String teksOpsiItem(Map<String, dynamic> i) {
  final o = i['opsi'];
  if (o is! List || o.isEmpty) return '';
  return o.map((e) => (e as Map)['nama']).join(', ');
}
