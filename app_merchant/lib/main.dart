import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'firebase_options.dart';
import 'theme.dart';
import 'services/api.dart';
import 'pages/beranda_page.dart';
import 'pages/daftar_toko_page.dart';
import 'pages/login_page.dart';
import 'pages/menunggu_page.dart';
import 'pages/splash_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  } catch (_) {
    // tanpa Firebase: aplikasi tetap jalan, hanya tanpa notifikasi push
  }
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
  runApp(const MerchantApp());
}

class MerchantApp extends StatelessWidget {
  const MerchantApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'JSN Merchant',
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
      home: const SplashPage(lanjut: AuthGate(), slogan: 'Merchant — jualan diantar mitra JSN.'),
    );
  }
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: supabase.auth.onAuthStateChange,
      builder: (context, _) => supabase.auth.currentSession == null ? const LoginPage() : const GerbangToko(),
    );
  }
}

/// Sudah login: arahkan ke Daftar toko / Menunggu verifikasi / Beranda toko.
class GerbangToko extends StatefulWidget {
  const GerbangToko({super.key});

  @override
  State<GerbangToko> createState() => _GerbangTokoState();
}

class _GerbangTokoState extends State<GerbangToko> {
  late Future<Toko?> _toko = Api.tokoSaya();

  void _muatUlang() => setState(() => _toko = Api.tokoSaya());

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Toko?>(
      future: _toko,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        if (snap.hasError) {
          return Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                const Icon(Symbols.wifi_off_rounded, size: 56, color: Warna.redup),
                const SizedBox(height: 12),
                const Text('Tidak bisa memuat data', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Text('${snap.error}', textAlign: TextAlign.center),
                const SizedBox(height: 16),
                FilledButton(onPressed: _muatUlang, child: const Text('Coba lagi')),
                TextButton(onPressed: Api.keluar, child: const Text('Keluar')),
              ]),
            ),
          );
        }
        final t = snap.data;
        if (t == null) return DaftarTokoPage(onSelesai: _muatUlang);
        if (t.statusVerifikasi == 'ditolak') return DaftarTokoPage(awal: t, onSelesai: _muatUlang);
        if (t.statusVerifikasi == 'menunggu' && !t.dokumenLengkap) {
          return DaftarTokoPage(awal: t, onSelesai: _muatUlang);
        }
        if (t.statusVerifikasi == 'menunggu') return MenungguPage(toko: t, onMuatUlang: _muatUlang);
        return BerandaPage(key: ValueKey(t.id), awal: t, onMuatUlang: _muatUlang);
      },
    );
  }
}
