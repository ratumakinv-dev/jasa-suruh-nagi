import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'firebase_options.dart';
import 'theme.dart';
import 'services/api.dart';
import 'services/notif_tawaran.dart';
import 'widgets/hapus_akun.dart';
import 'pages/menunggu_page.dart';
import 'pages/login_page.dart';
import 'pages/daftar_page.dart';
import 'pages/beranda_page.dart';
import 'pages/splash_page.dart';

/// Pesan FCM saat aplikasi di latar belakang / tertutup.
/// Tawaran order datang sebagai pesan data → tampilkan notifikasi bertombol.
@pragma('vm:entry-point')
Future<void> latarBelakangFcm(RemoteMessage m) async {
  if (m.data['jenis'] != 'tawaran') return;
  await NotifTawaran.tampilkan(m.data);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    FirebaseMessaging.onBackgroundMessage(latarBelakangFcm);
  } catch (_) {
    // tanpa Firebase: aplikasi tetap jalan, hanya tanpa notifikasi push
  }
  try {
    await NotifTawaran.siapkan();
  } catch (_) {}
  if (AppConfig.supabaseUrl.isEmpty || AppConfig.supabaseKey.isEmpty) {
    runApp(const MaterialApp(
      home: Scaffold(
        body: Center(
          child: Text('config.json belum diisi.\nflutter run --dart-define-from-file=config.json',
              textAlign: TextAlign.center),
        ),
      ),
    ));
    return;
  }
  await Supabase.initialize(url: AppConfig.supabaseUrl, publishableKey: AppConfig.supabaseKey);
  runApp(const MitraApp());
}

class MitraApp extends StatelessWidget {
  const MitraApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Jasa Suruh Nagi Mitra',
      debugShowCheckedModeBanner: false,
      theme: buatTema(),
      // Batasi pembesaran huruf dari pengaturan HP supaya tampilan tidak menumpuk / overflow.
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(textScaler: mq.textScaler.clamp(minScaleFactor: .9, maxScaleFactor: 1.1)),
          // Android 15+ menggambar aplikasi sampai ke bawah tombol navigasi HP (edge-to-edge).
          // Sisihkan ruang di bawah untuk SEMUA halaman supaya tombol paling bawah tidak tertutup.
          child: ColoredBox(
            color: Colors.white,
            child: SafeArea(top: false, left: false, right: false, child: child!),
          ),
        );
      },
      home: const SplashPage(lanjut: AuthGateMitra(), slogan: 'Mitra — terima order di sekitar Anda.'),
    );
  }
}

class AuthGateMitra extends StatelessWidget {
  const AuthGateMitra({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: supabase.auth.onAuthStateChange,
      builder: (context, _) =>
          supabase.auth.currentSession == null ? const LoginPage() : const GerbangMitra(),
    );
  }
}

/// Sudah login: arahkan ke Daftar / Menunggu verifikasi / Beranda.
class GerbangMitra extends StatefulWidget {
  const GerbangMitra({super.key});

  @override
  State<GerbangMitra> createState() => _GerbangMitraState();
}

class _GerbangMitraState extends State<GerbangMitra> {
  late Future<DataMitra?> _mitra = Api.mitraSaya();

  void _muatUlang() => setState(() => _mitra = Api.mitraSaya());

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<DataMitra?>(
      future: _mitra,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        if (snap.hasError) {
          return _Pesan(
            judul: 'Tidak bisa memuat data',
            isi: '${snap.error}',
            onCobaLagi: _muatUlang,
          );
        }
        final m = snap.data;
        if (m == null) return DaftarPage(onSelesai: _muatUlang);
        if (m.statusVerifikasi == 'menunggu') {
          final lengkap = m.foto.values.where((p) => p != null).length >= jenisDokumen.length;
          // Pendaftaran lama / belum lengkap: langsung minta foto dokumen.
          if (!lengkap) return DaftarPage(awal: m, onSelesai: _muatUlang);
          return MenungguPage(mitra: m, onMuatUlang: _muatUlang);
        }
        if (m.statusVerifikasi == 'ditolak') return DaftarPage(awal: m, onSelesai: _muatUlang);
        return BerandaPage(awal: m);
      },
    );
  }
}

class _Pesan extends StatelessWidget {
  final String judul;
  final String isi;
  final VoidCallback onCobaLagi;
  const _Pesan({required this.judul, required this.isi, required this.onCobaLagi});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Jasa Suruh Nagi Mitra')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Symbols.hourglass_top_rounded, size: 64, color: Warna.laut),
            const SizedBox(height: 16),
            Text(judul, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(isi, textAlign: TextAlign.center),
            const SizedBox(height: 24),
            FilledButton(onPressed: onCobaLagi, child: const Text('Periksa lagi')),
            TextButton(onPressed: Api.keluar, child: const Text('Keluar')),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: const Color(0xFFD64545)),
              onPressed: () => konfirmasiHapusAkun(context),
              child: const Text('Hapus akun'),
            ),
          ],
        ),
      ),
    );
  }
}
