import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../services/api.dart';
import '../theme.dart';
import '../util.dart';

/// Riwayat 50 order terakhir mitra. [diTab] = ditampilkan sebagai tab (tanpa tombol kembali).
class RiwayatPage extends StatefulWidget {
  final bool diTab;
  const RiwayatPage({super.key, this.diTab = false});

  @override
  State<RiwayatPage> createState() => _RiwayatPageState();
}

class _RiwayatPageState extends State<RiwayatPage> {
  late Future<List<Map<String, dynamic>>> _data = Api.riwayat();

  Future<void> _segarkan() async {
    setState(() => _data = Api.riwayat());
    await _data;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Warna.pasir,
      appBar: AppBar(
        title: const Text('Riwayat order'),
        automaticallyImplyLeading: !widget.diTab,
      ),
      body: RefreshIndicator(
        onRefresh: _segarkan,
        child: FutureBuilder<List<Map<String, dynamic>>>(
          future: _data,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snap.hasError) {
              return ListView(children: [
                const SizedBox(height: 120),
                const Icon(Symbols.wifi_off_rounded, size: 48, color: Warna.redup),
                const SizedBox(height: 8),
                const Center(child: Text('Riwayat belum bisa dimuat. Tarik ke bawah untuk mencoba lagi.')),
              ]);
            }
            final list = snap.data ?? [];
            final selesai = list.where((o) => o['status'] == 'selesai').toList();
            final total = selesai.fold<int>(0, (s, o) => s + ((o['tarif'] as num?)?.toInt() ?? 0));
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    gradient: Warna.gradasi,
                    borderRadius: BorderRadius.circular(22),
                    boxShadow: [BoxShadow(color: Warna.laut.withValues(alpha: .3), blurRadius: 16, offset: const Offset(0, 6))],
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Pendapatan (50 order terakhir)',
                                style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
                            Text(rupiah(total),
                                style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800)),
                          ],
                        ),
                      ),
                      Column(children: [
                        Text('${selesai.length}',
                            style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
                        const Text('selesai', style: TextStyle(color: Colors.white70)),
                      ]),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                if (list.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 60),
                    child: Column(children: [
                      Icon(Symbols.receipt_long_rounded, size: 56, color: Warna.redup),
                      SizedBox(height: 8),
                      Text('Belum ada order.', style: TextStyle(color: Warna.redup)),
                    ]),
                  ),
                for (final o in list) _kartu(o),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _kartu(Map<String, dynamic> o) {
    final ok = o['status'] == 'selesai';
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: ok ? const Color(0xFFE3F7EE) : const Color(0xFFFBE7E7),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(ok ? Symbols.task_alt_rounded : Symbols.cancel_rounded,
                color: ok ? const Color(0xFF0F9A5E) : Warna.tenun, fill: 1),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(namaLayanan[o['layanan']] ?? '${o['layanan']}',
                    style: const TextStyle(fontWeight: FontWeight.w800, color: Warna.teks)),
                Text('${_tgl(o['dibuat_at'] as String)} · ${labelStatus[o['status']] ?? o['status']}',
                    style: const TextStyle(fontSize: 12, color: Warna.redup)),
                Text(
                  '${(o['alamat_jemput'] as String?)?.trim().isNotEmpty == true ? o['alamat_jemput'] : 'Titik di peta'}'
                  ' → ${(o['alamat_tujuan'] as String?)?.trim().isNotEmpty == true ? o['alamat_tujuan'] : 'Titik di peta'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12.5, color: Warna.teks),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(rupiah(o['tarif'] as num?),
              style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: ok ? Warna.navy : Warna.redup,
                  decoration: ok ? null : TextDecoration.lineThrough)),
        ],
      ),
    );
  }

  static String _tgl(String iso) {
    final t = DateTime.parse(iso).toLocal();
    String d(int n) => n.toString().padLeft(2, '0');
    return '${d(t.day)}/${d(t.month)} ${d(t.hour)}.${d(t.minute)}';
  }
}
