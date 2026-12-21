import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';

import 'api.dart';

/// Notifikasi push (Firebase Cloud Messaging).
class Notif {
  static const _app = 'pelanggan';
  static final _pesanMasuk = StreamController<RemoteMessage>.broadcast();
  static StreamSubscription<String>? _refresh;
  static StreamSubscription<RemoteMessage>? _depan;
  static bool _ketukTerpasang = false;

  /// Pesan yang datang saat aplikasi sedang terbuka.
  static Stream<RemoteMessage> get pesanMasuk => _pesanMasuk.stream;

  /// Panggil setelah login: minta izin, simpan token ke Supabase.
  static Future<void> mulai() async {
    try {
      final fm = FirebaseMessaging.instance;
      await fm.requestPermission(alert: true, badge: true, sound: true);
      final token = await fm.getToken();
      if (token != null) await _simpan(token);
      await _refresh?.cancel();
      _refresh = fm.onTokenRefresh.listen(_simpan);
      await _depan?.cancel();
      _depan = FirebaseMessaging.onMessage.listen(_pesanMasuk.add);
    } catch (_) {
      // Firebase belum disiapkan / tanpa Google Play Services: aplikasi tetap jalan tanpa push.
    }
  }

  /// Notifikasi diketuk (aplikasi tertutup / di latar belakang).
  static Future<void> saatDiketuk(void Function(Map<String, dynamic> data) f) async {
    try {
      final awal = await FirebaseMessaging.instance.getInitialMessage();
      if (awal != null) f(awal.data);
      if (!_ketukTerpasang) {
        _ketukTerpasang = true;
        FirebaseMessaging.onMessageOpenedApp.listen((m) => f(m.data));
      }
    } catch (_) {}
  }

  /// Panggil sebelum keluar supaya HP ini tidak menerima notifikasi akun tersebut.
  static Future<void> berhenti() async {
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null) {
        await supabase.rpc('hapus_token', params: {'p_token': token});
      }
      await _refresh?.cancel();
    } catch (_) {}
  }

  static Future<void> _simpan(String token) async {
    try {
      await supabase.rpc('simpan_token', params: {'p_token': token, 'p_app': _app});
    } catch (_) {}
  }
}
