import 'package:flutter/material.dart';

import '../services/api.dart';
import '../util.dart';

class RiwayatPage extends StatelessWidget {
  const RiwayatPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Riwayat order')),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: Api.riwayat(),
        builder: (context, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final list = snap.data!;
          if (list.isEmpty) return const Center(child: Text('Belum ada order.'));
          final total = list
              .where((o) => o['status'] == 'selesai')
              .fold<int>(0, (s, o) => s + ((o['tarif'] as num?)?.toInt() ?? 0));
          return ListView(
            children: [
              ListTile(
                title: const Text('Total 50 order terakhir'),
                trailing: Text(rupiah(total),
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              ),
              const Divider(height: 1),
              for (final o in list)
                ListTile(
                  title: Text(namaLayanan[o['layanan']] ?? o['layanan']),
                  subtitle: Text(
                    '${_tgl(o['dibuat_at'] as String)} · ${labelStatus[o['status']] ?? o['status']}\n'
                    '${o['alamat_jemput'] ?? ''} → ${o['alamat_tujuan'] ?? ''}',
                  ),
                  isThreeLine: true,
                  trailing: Text(rupiah(o['tarif'] as num?)),
                ),
            ],
          );
        },
      ),
    );
  }

  static String _tgl(String iso) {
    final t = DateTime.parse(iso).toLocal();
    String d(int n) => n.toString().padLeft(2, '0');
    return '${d(t.day)}/${d(t.month)} ${d(t.hour)}:${d(t.minute)}';
  }
}
