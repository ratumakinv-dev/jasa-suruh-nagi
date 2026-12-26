import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import 'api.dart';

/// Mengirim lokasi mitra selama status Aktif.
/// Memakai foreground service Android (notifikasi tetap) supaya tetap jalan
/// saat aplikasi di latar belakang atau layar mati.
class LayananLokasi {
  static StreamSubscription<Position>? _sub;
  static Timer? _detak;
  static Position? terakhir;
  /// Posisi terbaru untuk tampilan peta (diperbarui setiap lokasi baru).
  static final posisi = ValueNotifier<Position?>(null);
  static DateTime _kirimTerakhir = DateTime.fromMillisecondsSinceEpoch(0);

  static bool get jalan => _sub != null;

  /// Minta izin lokasi. Mengembalikan pesan galat, atau null bila berhasil.
  static Future<String?> mintaIzin() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      return 'Nyalakan GPS / Lokasi di HP Anda.';
    }
    var izin = await Geolocator.checkPermission();
    if (izin == LocationPermission.denied) izin = await Geolocator.requestPermission();
    if (izin == LocationPermission.denied) return 'Izin lokasi ditolak.';
    if (izin == LocationPermission.deniedForever) {
      return 'Izin lokasi diblokir. Buka Setelan → Aplikasi → Jasa Suruh Nagi Mitra → Izin → Lokasi.';
    }
    return null;
  }

  static Future<String?> mulai() async {
    final galat = await mintaIzin();
    if (galat != null) return galat;
    if (_sub != null) return null;

    final settings = AndroidSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 15,
      intervalDuration: const Duration(seconds: 10),
      foregroundNotificationConfig: const ForegroundNotificationConfig(
        notificationTitle: 'Jasa Suruh Nagi Mitra',
        notificationText: 'Anda sedang Aktif menerima order',
        enableWakeLock: true,
      ),
    );

    _sub = Geolocator.getPositionStream(locationSettings: settings).listen(
      (p) {
        terakhir = p;
        posisi.value = p;
        _kirim(p);
      },
      onError: (_) {},
    );

    // Detak tiap 60 detik walau tidak bergerak, supaya tetap dianggap aktif.
    _detak = Timer.periodic(const Duration(seconds: 60), (_) {
      final p = terakhir;
      if (p != null) _kirim(p, paksa: true);
    });

    try {
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );
      terakhir = p;
      posisi.value = p;
      _kirim(p, paksa: true);
    } catch (_) {}
    return null;
  }

  /// Ambil satu posisi untuk peta (tanpa mulai mengirim lokasi).
  static Future<void> segarkanPosisi() async {
    try {
      if (await mintaIzin() != null) return;
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );
      terakhir = p;
      posisi.value = p;
    } catch (_) {}
  }

  static Future<void> berhenti() async {
    await _sub?.cancel();
    _sub = null;
    _detak?.cancel();
    _detak = null;
  }

  static Future<void> _kirim(Position p, {bool paksa = false}) async {
    final now = DateTime.now();
    if (!paksa && now.difference(_kirimTerakhir) < const Duration(seconds: 8)) return;
    _kirimTerakhir = now;
    try {
      await Api.kirimLokasi(p.latitude, p.longitude);
    } catch (_) {
      // sinyal lemah: coba lagi pada lokasi berikutnya
    }
  }
}
