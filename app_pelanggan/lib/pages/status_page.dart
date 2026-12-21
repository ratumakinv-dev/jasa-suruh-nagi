import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../services/api.dart';
import '../theme.dart';
import '../util.dart';

const _urutan = ['menunggu', 'diterima', 'dijemput', 'dalam_perjalanan', 'selesai'];

class StatusPage extends StatelessWidget {
  final String orderId;
  const StatusPage({super.key, required this.orderId});

  Future<void> _waAdmin(BuildContext context) async {
    if (AppConfig.waAdmin.isEmpty) return;
    final teks = Uri.encodeComponent(
        'Halo admin Jasa Suruh Nagi, saya mau tanya pesanan ${orderId.substring(0, 8)}');
    final uri = Uri.parse('https://wa.me/${AppConfig.waAdmin}?text=$teks');
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _batal(BuildContext context) async {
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
    if (ya == true) await Api.batalkanOrder(orderId);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Status pesanan')),
      body: StreamBuilder<Map<String, dynamic>?>(
        stream: Api.pantauOrder(orderId),
        builder: (context, snap) {
          final o = snap.data;
          if (o == null) return const Center(child: CircularProgressIndicator());
          final status = o['status'] as String;
          final idx = _urutan.indexOf(status);
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(namaLayanan[o['layanan']] ?? o['layanan'],
                  style: const TextStyle(color: Colors.black54)),
              Text(labelStatus[status] ?? status,
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                    color: status == 'batal' ? Warna.tenun : Warna.laut,
                  )),
              const SizedBox(height: 6),
              Text('Perkiraan tarif: ${rupiah(o['tarif'] as num?)} (tunai)'),
              const SizedBox(height: 20),
              if (status != 'batal')
                for (var i = 0; i < _urutan.length; i++)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      i <= idx ? Icons.check_circle : Icons.radio_button_unchecked,
                      color: i <= idx ? Warna.laut : Colors.black26,
                    ),
                    title: Text(labelStatus[_urutan[i]]!,
                        style: TextStyle(
                          fontWeight: i == idx ? FontWeight.bold : FontWeight.normal,
                        )),
                  ),
              const SizedBox(height: 20),
              if (AppConfig.waAdmin.isNotEmpty)
                OutlinedButton.icon(
                  onPressed: () => _waAdmin(context),
                  icon: const Icon(Icons.chat),
                  label: const Text('Hubungi admin lewat WhatsApp'),
                ),
              if (status == 'menunggu') ...[
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => _batal(context),
                  child: const Text('Batalkan pesanan', style: TextStyle(color: Warna.tenun)),
                ),
              ],
              if (status == 'selesai' || status == 'batal') ...[
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst),
                  child: const Text('Kembali ke beranda'),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
