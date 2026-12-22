import 'package:supabase_flutter/supabase_flutter.dart';

import 'api.dart';

/// Masuk / daftar dengan email & password, dan reset password dengan kode email.
class Auth {
  static final _polaEmail = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  static String? cekEmail(String? v) {
    final s = (v ?? '').trim();
    if (s.isEmpty) return 'Email wajib diisi';
    if (!_polaEmail.hasMatch(s)) return 'Format email belum benar';
    return null;
  }

  static String? cekSandi(String? v) {
    if ((v ?? '').isEmpty) return 'Password wajib diisi';
    if (v!.length < 6) return 'Minimal 6 karakter';
    return null;
  }

  static String rapikanHp(String v) {
    var s = v.replaceAll(RegExp(r'[^0-9]'), '');
    if (s.startsWith('0')) s = '62${s.substring(1)}';
    return s;
  }

  static Future<void> masuk(String email, String sandi) async {
    await supabase.auth.signInWithPassword(email: email.trim(), password: sandi);
  }

  /// Mengembalikan true bila pengguna harus konfirmasi email dulu.
  static Future<bool> daftar({
    required String nama,
    required String noHp,
    required String email,
    required String sandi,
  }) async {
    final hp = rapikanHp(noHp);
    final r = await supabase.auth.signUp(
      email: email.trim(),
      password: sandi,
      data: {'full_name': nama.trim(), 'no_hp': hp},
    );
    if (r.session != null && r.user != null) {
      await supabase.from('profiles').update({'nama': nama.trim(), 'no_hp': hp}).eq('id', r.user!.id);
    }
    return r.session == null;
  }

  static Future<void> kirimKodeReset(String email) =>
      supabase.auth.resetPasswordForEmail(email.trim());

  static Future<void> resetDenganKode({
    required String email,
    required String kode,
    required String sandiBaru,
  }) async {
    await supabase.auth.verifyOTP(email: email.trim(), token: kode.trim(), type: OtpType.recovery);
    await supabase.auth.updateUser(UserAttributes(password: sandiBaru));
  }

  /// Pesan galat yang mudah dipahami.
  static String pesan(Object e) {
    final s = e is AuthException ? e.message : e.toString();
    final k = s.toLowerCase();
    if (k.contains('invalid login credentials')) return 'Email atau password salah.';
    if (k.contains('email not confirmed')) return 'Email belum dikonfirmasi. Cek kotak masuk email Anda.';
    if (k.contains('already registered') || k.contains('already been registered')) {
      return 'Email ini sudah terdaftar. Silakan masuk.';
    }
    if (k.contains('rate limit')) return 'Terlalu banyak percobaan. Coba lagi beberapa saat lagi.';
    if (k.contains('not authorized')) {
      return 'Email belum bisa dikirim ke alamat ini. Hubungi admin.';
    }
    if (k.contains('token has expired') || k.contains('invalid') && k.contains('otp')) {
      return 'Kode salah atau sudah kedaluwarsa.';
    }
    if (k.contains('network') || k.contains('socket') || k.contains('failed host lookup')) {
      return 'Tidak ada koneksi internet.';
    }
    if (k.contains('canceled') || k.contains('cancelled')) return 'Dibatalkan.';
    return s;
  }
}
