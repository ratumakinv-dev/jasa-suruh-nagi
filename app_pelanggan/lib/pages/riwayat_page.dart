import 'package:flutter/material.dart';

import '../services/api.dart';
import '../util.dart';
import 'status_page.dart';

class RiwayatPage extends StatefulWidget {
  const RiwayatPage({super.key});

  @override
  State<RiwayatPage> createState() => _RiwayatPageState();
}

class _RiwayatPageState extends State<RiwayatPage> {
  late Future<List<Map<String, dynamic>>> _data = Api.riwayatOrder();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Riwayat pesanan')),
      body: RefreshIndicator(
        onRefresh: () async => setState(() => _data = Api.riwayatOrder()),
        child: FutureBuilder<List<Map<String, dynamic>>>(
          future: _data,
          builder: (context, snap) {
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final list = snap.data!;
            if (list.isEmpty) {
              return ListView(children: const [
                SizedBox(height: 120),
                Center(child: Text('Belum ada pesanan.')),
              ]);
            }
            return ListView.separated(
              itemCount: list.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, i) {
                final o = list[i];
                final tgl = DateTime.parse(o['dibuat_at'] as String).toLocal();
                return ListTile(
                  title: Text(namaLayanan[o['layanan']] ?? o['layanan']),
                  subtitle: Text(
                      '${tgl.day}/${tgl.month}/${tgl.year} · ${labelStatus[o['status']] ?? o['status']}'),
                  trailing: Text(rupiah(o['tarif'] as num?)),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => StatusPage(orderId: o['id'] as String)),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
