import 'package:flutter/material.dart';

import '../services/api.dart';
import '../theme.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  bool _proses = false;

  Future<void> _masuk() async {
    setState(() => _proses = true);
    try {
      await Api.masukDenganGoogle();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal masuk: $e')),
      );
    } finally {
      if (mounted) setState(() => _proses = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Warna.laut,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            children: [
              const Spacer(),
              const Icon(Icons.two_wheeler, size: 88, color: Colors.white),
              const SizedBox(height: 16),
              const Text(
                'Jasa Suruh Nagi',
                style: TextStyle(fontSize: 34, fontWeight: FontWeight.bold, color: Colors.white),
              ),
              const SizedBox(height: 8),
              const Text(
                'Ojek, antar, titip beli, apa saja — di Flores Timur.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 17, color: Colors.white70),
              ),
              const Spacer(),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Warna.laut,
                ),
                onPressed: _proses ? null : _masuk,
                icon: _proses
                    ? const SizedBox(
                        width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.login),
                label: const Text('Masuk dengan Google'),
              ),
              const SizedBox(height: 12),
              const Text(
                'Dengan masuk, Anda setuju nomor HP Anda dipakai mitra untuk menghubungi Anda.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white60, fontSize: 13),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
