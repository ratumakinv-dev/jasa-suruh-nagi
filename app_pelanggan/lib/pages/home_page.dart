import 'package:flutter/material.dart';

import '../services/api.dart';
import '../services/notif.dart';
import '../theme.dart';
import 'pesan_page.dart';
import 'profil_page.dart';
import 'riwayat_page.dart';
import 'status_page.dart';

/// Ikon & keterangan tiap layanan. Kode harus sama dengan tabel `layanan`.
const _tampilan = {
  'ojek': (Icons.two_wheeler, 'Antar Anda ke tujuan'),
  'antar': (Icons.inventory_2, 'Kirim barang / paket'),
  'beli': (Icons.shopping_basket, 'Titip belanja di toko'),
  'suruh': (Icons.handshake, 'Suruh apa saja'),
};

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late Future<List<Layanan>> _layanan;
  String _nama = '';

  @override
  void initState() {
    super.initState();
    _layanan = Api.daftarLayanan();
    _cekProfil();
    Notif.mulai();
    Notif.saatDiketuk((data) {
      final id = data['order_id'] as String?;
      if (id == null || !mounted) return;
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => StatusPage(orderId: id)));
    });
  }

  /// Minta nomor HP kalau belum ada.
  Future<void> _cekProfil() async {
    final p = await Api.profilSaya();
    if (!mounted) return;
    setState(() => _nama = (p?['nama'] as String?) ?? '');
    final noHp = p?['no_hp'] as String?;
    if (noHp == null || noHp.isEmpty) {
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const ProfilPage(wajib: true)),
      );
      _cekProfil();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Jasa Suruh Nagi'),
        actions: [
          IconButton(
            tooltip: 'Riwayat',
            icon: const Icon(Icons.receipt_long),
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const RiwayatPage())),
          ),
          IconButton(
            tooltip: 'Profil',
            icon: const Icon(Icons.person),
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const ProfilPage())),
          ),
        ],
      ),
      body: FutureBuilder<List<Layanan>>(
        future: _layanan,
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(child: Text('Tidak bisa memuat layanan.\n${snap.error}'));
          }
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final list = snap.data!;
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                _nama.isEmpty ? 'Mau suruh apa hari ini?' : 'Halo $_nama, mau suruh apa?',
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 14,
                crossAxisSpacing: 14,
                childAspectRatio: 1,
                children: [for (final l in list) _KartuLayanan(l)],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _KartuLayanan extends StatelessWidget {
  final Layanan layanan;
  const _KartuLayanan(this.layanan);

  @override
  Widget build(BuildContext context) {
    final t = _tampilan[layanan.kode] ?? (Icons.miscellaneous_services, '');
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => PesanPage(layanan: layanan)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircleAvatar(
                radius: 32,
                backgroundColor: Warna.lautMuda,
                child: Icon(t.$1, size: 34, color: Warna.laut),
              ),
              const SizedBox(height: 10),
              Text(layanan.nama,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text(t.$2,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13, color: Colors.black54)),
            ],
          ),
        ),
      ),
    );
  }
}
