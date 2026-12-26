import 'dart:async';
import 'dart:convert';

import 'dart:typed_data';
import 'dart:ui' show Color;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Notifikasi tawaran order bergaya "panggilan masuk": muncul di atas layar,
/// berbunyi, dan punya tombol TERIMA / TOLAK — juga saat aplikasi tertutup.
///
/// Server mengirim tawaran sebagai pesan *data* (tanpa blok notification),
/// lalu handler latar belakang FCM memanggil [tampilkan].
class NotifTawaran {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _siap = false;

  static const idTerima = 'terima';
  static const idTolak = 'tolak';

  /// Aksi dari notifikasi (tombol / ketuk) saat aplikasi berjalan.
  static final _aksi = StreamController<({String aksi, Map<String, dynamic> data})>.broadcast();
  static Stream<({String aksi, Map<String, dynamic> data})> get aksi => _aksi.stream;

  /// Aksi yang membuka aplikasi dari keadaan tertutup — diambil sekali oleh beranda.
  static ({String aksi, Map<String, dynamic> data})? tertunda;

  static const _saluran = AndroidNotificationChannel(
    'tawaran_v2',
    'Tawaran order',
    description: 'Order baru dari pelanggan di sekitar Anda',
    importance: Importance.max,
    playSound: true,
    sound: RawResourceAndroidNotificationSound('tawaran'),
    enableVibration: true,
  );

  static Future<void> siapkan({bool latar = false}) async {
    if (_siap) return;
    _siap = true;
    await _plugin.initialize(
      settings: const InitializationSettings(android: AndroidInitializationSettings('ic_notif')),
      onDidReceiveNotificationResponse: latar ? null : _respons,
      onDidReceiveBackgroundNotificationResponse: _responsLatar,
    );
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await android?.createNotificationChannel(_saluran);
    if (!latar) {
      final awal = await _plugin.getNotificationAppLaunchDetails();
      final r = awal?.notificationResponse;
      if ((awal?.didNotificationLaunchApp ?? false) && r != null) {
        final d = _baca(r.payload);
        if (d != null) tertunda = (aksi: r.actionId ?? 'buka', data: d);
      }
    }
  }

  static Map<String, dynamic>? _baca(String? payload) {
    if (payload == null) return null;
    try {
      return jsonDecode(payload) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  static void _respons(NotificationResponse r) {
    final d = _baca(r.payload);
    if (d != null) _aksi.add((aksi: r.actionId ?? 'buka', data: d));
  }

  /// Tombol "Tolak" tidak membuka aplikasi: notifikasi cukup ditutup,
  /// tawaran otomatis pindah ke mitra lain saat waktunya habis.
  @pragma('vm:entry-point')
  static void _responsLatar(NotificationResponse r) {}

  static int _idDari(Map<String, dynamic> data) =>
      int.tryParse('${data['tawaran_id'] ?? ''}') ?? (data['order_id'] ?? '').hashCode & 0x7fffffff;

  static Future<void> tampilkan(Map<String, dynamic> data) async {
    await siapkan(latar: true);
    final detik = int.tryParse('${data['detik'] ?? ''}') ?? 45;
    await _plugin.show(
      id: _idDari(data),
      title: (data['judul'] as String?) ?? 'Order baru',
      body: (data['isi'] as String?) ?? 'Ada pelanggan di sekitar Anda.',
      payload: jsonEncode(data),
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _saluran.id,
          _saluran.name,
          channelDescription: _saluran.description,
          importance: Importance.max,
          priority: Priority.max,
          category: AndroidNotificationCategory.call,
          visibility: NotificationVisibility.public,
          sound: const RawResourceAndroidNotificationSound('tawaran'),
          playSound: true,
          enableVibration: true,
          vibrationPattern: Int64List.fromList([0, 600, 300, 600, 300, 600]),
          additionalFlags: Int32List.fromList([4]), // FLAG_INSISTENT: bunyi berulang sampai disentuh
          ongoing: true,
          autoCancel: true,
          timeoutAfter: detik * 1000,
          color: const Color(0xFF1E74D6),
          colorized: true,
          styleInformation: BigTextStyleInformation((data['isi'] as String?) ?? ''),
          actions: const [
            AndroidNotificationAction(idTolak, 'TOLAK', cancelNotification: true),
            AndroidNotificationAction(idTerima, 'TERIMA', showsUserInterface: true, cancelNotification: true),
          ],
        ),
      ),
    );
  }

  static Future<void> tutup(Map<String, dynamic> data) => _plugin.cancel(id: _idDari(data));
  static Future<void> tutupSemua() => _plugin.cancelAll();
}
