import 'dart:async';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../services/api.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/rating.dart';

const _urutan = ['menunggu', 'diterima', 'dijemput', 'dalam_perjalanan', 'selesai'];
const _berjalan = ['diterima', 'dijemput', 'dalam_perjalanan'];

class StatusPage extends StatefulWidget {
  final String orderId;
  const StatusPage({super.key, required this.orderId});

  @override
  State<StatusPage> createState() => _StatusPageState();
}

class _StatusPageState extends State<StatusPage> {
  late final Stream<Map<String, dynamic>?> _stream = Api.pantauOrder(widget.orderId);
  String? _statusLalu;
  InfoMitra? _mitra;
  Timer? _timer;
  bool? _sudahRating;

  @override
  void initState() {
    super.initState();
    // Tiap 5 detik: saat menunggu -> dorong pencarian mitra; saat berjalan -> posisi mitra.
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _detak());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _detak() async {
    final s = _statusLalu;
    try {
      if (s == 'menunggu') {
        await Api.cekTawaran(widget.orderId);
      } else if (s != null && (_berjalan.contains(s) || _mitra == null && s == 'selesai')) {
        final m = await Api.infoMitra(widget.orderId);
        if (mounted) setState(() => _mitra = m);
      }
    } catch (_) {}
  }

  void _statusBerubah(String status) {
    if (_statusLalu == status) return;
    final sebelumnya = _statusLalu;
    _statusLalu = status;
    if (sebelumnya != null) {
      HapticFeedback.mediumImpact();
      final pesan = switch (status) {
        'diterima' => 'Mitra menerima pesanan Anda dan menuju lokasi.',
        'dijemput' => 'Mitra sudah sampai di titik jemput.',
        'dalam_perjalanan' => 'Dalam perjalanan ke tujuan.',
        'selesai' => 'Pesanan selesai. Terima kasih!',
        'batal' => 'Pesanan dibatalkan.',
        'menunggu' => 'Mencari mitra lain…',
        _ => null,
      };
      if (pesan != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(pesan)));
          }
        });
      }
    }
    if (_berjalan.contains(status)) _detak();
    if (status == 'menunggu') _mitra = null;
    if (status == 'selesai') {
      _detak();
      Api.sudahRating(widget.orderId).then((v) {
        if (mounted) setState(() => _sudahRating = v);
      }).catchError((_) {});
    }
  }

  Future<void> _buka(String url) => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

  Future<void> _batal() async {
    final ya = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Batalkan pesanan?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Tidak')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Ya, batalkan')),
        ],
      ),
    );
    if (ya != true) return;
    try {
      await Api.batalkanOrder(widget.orderId);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal membatalkan: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Status pesanan')),
      body: StreamBuilder<Map<String, dynamic>?>(
        stream: _stream,
        builder: (context, snap) {
          final o = snap.data;
          if (o == null) return const Center(child: CircularProgressIndicator());
          final status = o['status'] as String;
          _statusBerubah(status);
          final idx = _urutan.indexOf(status);
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(namaLayanan[o['layanan']] ?? o['layanan'],
                  style: const TextStyle(color: Colors.black54)),
              Text(
                status == 'menunggu' ? 'Mencari mitra terdekat…' : labelStatus[status] ?? status,
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                  color: status == 'batal' ? Warna.tenun : Warna.laut,
                ),
              ),
              const SizedBox(height: 6),
              Text('Perkiraan tarif: ${rupiah(o['tarif'] as num?)} (tunai)'),
              if (status == 'menunggu') ...[
                const SizedBox(height: 14),
                const LinearProgressIndicator(),
                const SizedBox(height: 8),
                const Text('Pesanan ditawarkan ke mitra terdekat satu per satu. Mohon tunggu.',
                    style: TextStyle(color: Colors.black54)),
              ],
              if (status == 'selesai' && _sudahRating == false && o['mitra_id'] != null) ...[
                const SizedBox(height: 16),
                FormRating(
                  judul: 'Bagaimana layanan ${_mitra?.nama ?? 'mitra'}?',
                  petunjukKomentar: 'Ceritakan pengalaman Anda (boleh kosong)',
                  onKirim: (nilai, komentar) => Api.kirimRating(
                    orderId: widget.orderId,
                    mitraId: o['mitra_id'] as String,
                    nilai: nilai,
                    komentar: komentar,
                  ),
                ),
              ],
              if (_mitra != null && status != 'batal') ...[
                const SizedBox(height: 16),
                _kartuMitra(_mitra!),
                if (_berjalan.contains(status) && _mitra!.posisi != null) ...[
                  const SizedBox(height: 12),
                  _petaMitra(_mitra!.posisi!),
                ],
              ],
              const SizedBox(height: 16),
              if (status != 'batal')
                for (var i = 0; i < _urutan.length; i++)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      i <= idx ? Symbols.check_circle_rounded : Symbols.radio_button_unchecked_rounded,
                      fill: i <= idx ? 1 : 0,
                      color: i <= idx ? Warna.laut : Colors.black26,
                    ),
                    title: Text(labelStatus[_urutan[i]]!,
                        style: TextStyle(fontWeight: i == idx ? FontWeight.bold : FontWeight.normal)),
                  ),
              const SizedBox(height: 16),
              if (AppConfig.waAdmin.isNotEmpty)
                OutlinedButton.icon(
                  onPressed: () => _buka(
                      'https://wa.me/${AppConfig.waAdmin}?text=${Uri.encodeComponent('Halo admin Jasa Suruh Nagi, saya mau tanya pesanan ${widget.orderId.substring(0, 8)}')}'),
                  icon: const Icon(Symbols.support_agent_rounded),
                  label: const Text('Hubungi admin lewat WhatsApp'),
                ),
              if (status == 'menunggu' || status == 'diterima')
                TextButton(
                  onPressed: _batal,
                  child: const Text('Batalkan pesanan', style: TextStyle(color: Warna.tenun)),
                ),
              if (status == 'selesai' || status == 'batal')
                FilledButton(
                  onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst),
                  child: const Text('Kembali ke beranda'),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _kartuMitra(InfoMitra m) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
      child: Row(
        children: [
          const CircleAvatar(
            radius: 26,
            backgroundColor: Warna.lautMuda,
            child: Icon(Symbols.two_wheeler_rounded, fill: 1, color: Warna.laut, size: 30),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(m.nama, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                Text('${m.kendaraan} · ${m.plat ?? '-'}', style: const TextStyle(color: Colors.black54)),
                const SizedBox(height: 2),
                LabelRating(rata: m.ratingRata, jumlah: m.jumlahRating),
              ],
            ),
          ),
          if (m.noHp != null) ...[
            IconButton.filledTonal(
              tooltip: 'Telepon',
              onPressed: () => _buka('tel:+${m.noHp}'),
              icon: const Icon(Symbols.call_rounded),
            ),
            IconButton.filledTonal(
              tooltip: 'WhatsApp',
              onPressed: () => _buka('https://wa.me/${m.noHp}'),
              icon: const Icon(Symbols.chat_rounded),
            ),
          ],
        ],
      ),
    );
  }

  Widget _petaMitra(LatLng posisi) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        height: 220,
        child: FlutterMap(
          key: ValueKey('${posisi.latitude},${posisi.longitude}'),
          options: MapOptions(initialCenter: posisi, initialZoom: 16),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'id.jasasuruhnagi.pelanggan',
            ),
            MarkerLayer(markers: [
              Marker(
                point: posisi,
                width: 44,
                height: 44,
                child: Container(
                  decoration: const BoxDecoration(color: Warna.laut, shape: BoxShape.circle),
                  child: const Icon(Symbols.two_wheeler_rounded, fill: 1, color: Colors.white, size: 26),
                ),
              ),
            ]),
            const RichAttributionWidget(attributions: [TextSourceAttribution('© OpenStreetMap')]),
          ],
        ),
      ),
    );
  }
}
