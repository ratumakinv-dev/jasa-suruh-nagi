import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'firebase_options.dart';
import 'theme.dart';
import 'services/api.dart';
import 'pages/login_page.dart';
import 'pages/home_page.dart';
import 'pages/splash_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  } catch (_) {
    // tanpa Firebase: aplikasi tetap jalan, hanya tanpa notifikasi push
  }

  if (AppConfig.supabaseUrl.isEmpty || AppConfig.supabaseKey.isEmpty) {
    runApp(const _ConfigBelumDiisi());
    return;
  }

  await Supabase.initialize(
    url: AppConfig.supabaseUrl,
    publishableKey: AppConfig.supabaseKey,
  );
  runApp(const JasaSuruhNagiApp());
}

class JasaSuruhNagiApp extends StatelessWidget {
  const JasaSuruhNagiApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Jasa Suruh Nagi',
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
      home: const SplashPage(lanjut: AuthGate()),
    );
  }
}

/// Menampilkan Login atau Beranda sesuai status masuk.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: supabase.auth.onAuthStateChange,
      builder: (context, _) {
        final session = supabase.auth.currentSession;
        return session == null ? const LoginPage() : const HomePage();
      },
    );
  }
}

class _ConfigBelumDiisi extends StatelessWidget {
  const _ConfigBelumDiisi();

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      home: Scaffold(
        body: Padding(
          padding: EdgeInsets.all(24),
          child: Center(
            child: Text(
              'config.json belum diisi.\n\nJalankan:\nflutter run --dart-define-from-file=config.json',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
  }
}
