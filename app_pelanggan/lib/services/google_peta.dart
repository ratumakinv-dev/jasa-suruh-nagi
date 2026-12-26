import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:uuid/uuid.dart';

import '../config.dart';
import 'rute.dart';

/// Panggilan Google Maps Platform yang BERBAYAR per permintaan
/// (Geocoding, Routes, Places) — dibuat hemat kuota:
///
///  * Cache di memori dengan koordinat dibulatkan 4 desimal (± 11 m).
///  * Permintaan yang sama yang sedang berjalan tidak dikirim dua kali.
///  * Coba ulang maksimal 1x, hanya untuk galat jaringan / server (5xx).
///  * Kuota habis (HTTP 429 / OVER_QUERY_LIMIT / RESOURCE_EXHAUSTED) → berhenti memanggil
///    selama 10 menit ("pemutus"), aplikasi memakai cadangan gratis, pengguna diberi pesan ramah.
///  * Tanpa kunci (GOOGLE_MAPS_KEY kosong) → otomatis memakai cadangan gratis
///    (OSRM untuk rute, tanpa alamat otomatis).
///
/// Tidak ada fungsi di sini yang boleh dipanggil dari build().
class GooglePeta {
  GooglePeta._();

  static String get _kunci => AppConfig.googleMapsKey;
  static bool get aktif => _kunci.isNotEmpty;

  /// Header pembatas aplikasi Android (kunci API dibatasi ke paket + SHA-1 aplikasi).
  static Map<String, String> get _headerAndroid => {
        'X-Android-Package': AppConfig.androidPackage,
        if (AppConfig.androidCertSha1.isNotEmpty) 'X-Android-Cert': AppConfig.androidCertSha1.replaceAll(':', ''),
      };

  // ------------------------------------------------------------------ pemutus kuota
  static DateTime? _jedaSampai;

  /// Pesan ramah terakhir bila kuota habis / ditolak (untuk ditampilkan sekali).
  static String? pesanKuota;

  static bool get _sedangJeda => _jedaSampai != null && DateTime.now().isBefore(_jedaSampai!);

  static void _jeda(String alasan) {
    _jedaSampai = DateTime.now().add(const Duration(minutes: 10));
    pesanKuota = alasan;
  }

  static bool _kuotaHabis(int status, String body) =>
      status == 429 || body.contains('OVER_QUERY_LIMIT') || body.contains('RESOURCE_EXHAUSTED');

  /// Kirim permintaan dengan maksimal 1x coba ulang (hanya jaringan / 5xx).
  static Future<http.Response?> _kirim(Future<http.Response> Function() f) async {
    if (_sedangJeda) return null;
    for (var percobaan = 0; percobaan < 2; percobaan++) {
      try {
        final r = await f().timeout(const Duration(seconds: 8));
        if (_kuotaHabis(r.statusCode, r.body)) {
          _jeda('Layanan peta sedang ramai. Alamat & rute otomatis dijeda sebentar — '
              'Anda tetap bisa memesan dengan menggeser peta.');
          return null;
        }
        if (r.statusCode == 403 || r.body.contains('REQUEST_DENIED') || r.body.contains('PERMISSION_DENIED')) {
          _jeda('Layanan peta belum diizinkan untuk aplikasi ini. Hubungi admin JSN.');
          return null;
        }
        if (r.statusCode >= 500 && percobaan == 0) continue; // coba ulang sekali
        return r;
      } on TimeoutException {
        if (percobaan == 0) continue;
      } catch (_) {
        if (percobaan == 0) continue;
      }
    }
    return null;
  }

  static String _kunciTitik(LatLng p) => '${p.latitude.toStringAsFixed(4)},${p.longitude.toStringAsFixed(4)}';

  // ------------------------------------------------------------------ Geocoding (koordinat → alamat)
  static final _cacheAlamat = <String, String>{};
  static final _alamatBerjalan = <String, Future<String?>>{};

  /// Alamat dari cache saja (tanpa memanggil API) — aman dipakai di build().
  static String? alamatTersimpan(LatLng p) => _cacheAlamat[_kunciTitik(p)];

  /// Alamat singkat untuk titik [p]. null bila tidak tersedia (tanpa kunci / jeda / gagal).
  static Future<String?> alamatDari(LatLng p) {
    final k = _kunciTitik(p);
    final ada = _cacheAlamat[k];
    if (ada != null) return Future.value(ada);
    if (!aktif) return Future.value(null);
    return _alamatBerjalan[k] ??= _ambilAlamat(p, k).whenComplete(() => _alamatBerjalan.remove(k));
  }

  static Future<String?> _ambilAlamat(LatLng p, String k) async {
    final r = await _kirim(() => http.get(
          Uri.https('maps.googleapis.com', '/maps/api/geocode/json', {
            'latlng': k,
            'language': 'id',
            'key': _kunci,
          }),
          headers: _headerAndroid,
        ));
    if (r == null || r.statusCode != 200) return null;
    final j = jsonDecode(r.body) as Map<String, dynamic>;
    if (j['status'] != 'OK') return null;
    final hasil = (j['results'] as List).cast<Map<String, dynamic>>();
    if (hasil.isEmpty) return null;
    final alamat = _rapikanAlamat(hasil.first['formatted_address'] as String? ?? '');
    if (alamat.isEmpty) return null;
    _cacheAlamat[k] = alamat;
    return alamat;
  }

  /// "Jl. X No.1, Desa, Kec., Kabupaten, Nusa Tenggara Tim. 86213, Indonesia" → 3 bagian pertama.
  static String _rapikanAlamat(String a) {
    final bagian = a
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty && e != 'Indonesia' && !RegExp(r'^\d{5}$').hasMatch(e))
        .toList();
    return bagian.take(3).join(', ');
  }

  // ------------------------------------------------------------------ Routes API (Essentials)
  static final _cacheRute = <String, Rute>{};

  /// Rute jalan raya [dari] → [ke]. Satu permintaan per pasangan titik (dibulatkan ± 11 m);
  /// bila Google tidak tersedia, memakai cadangan gratis (OSRM / garis lurus).
  static Future<Rute> rute(LatLng dari, LatLng ke) async {
    final k = '${_kunciTitik(dari)}>${_kunciTitik(ke)}';
    final ada = _cacheRute[k];
    if (ada != null) return ada;
    Rute? hasil;
    if (aktif) hasil = await _ruteGoogle(dari, ke);
    hasil ??= await cariRute(dari, ke); // cadangan gratis
    if (hasil.dariJalan) _cacheRute[k] = hasil;
    return hasil;
  }

  static Future<Rute?> _ruteGoogle(LatLng dari, LatLng ke) async {
    Map<String, dynamic> titik(LatLng p) => {
          'location': {
            'latLng': {'latitude': p.latitude, 'longitude': p.longitude},
          },
        };
    final r = await _kirim(() => http.post(
          Uri.https('routes.googleapis.com', '/directions/v2:computeRoutes'),
          headers: {
            'Content-Type': 'application/json',
            'X-Goog-Api-Key': _kunci,
            // hanya kolom dasar → tetap di SKU Essentials
            'X-Goog-FieldMask': 'routes.distanceMeters,routes.duration,routes.polyline.encodedPolyline',
            ..._headerAndroid,
          },
          body: jsonEncode({
            'origin': titik(dari),
            'destination': titik(ke),
            'travelMode': 'DRIVE',
            'routingPreference': 'TRAFFIC_UNAWARE', // tanpa lalu lintas = Essentials
            'languageCode': 'id',
            'units': 'METRIC',
          }),
        ));
    if (r == null || r.statusCode != 200) return null;
    final j = jsonDecode(r.body) as Map<String, dynamic>;
    final routes = (j['routes'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
    if (routes.isEmpty) return null;
    final rt = routes.first;
    final meter = (rt['distanceMeters'] as num?)?.toDouble() ?? 0;
    final detik = int.tryParse('${rt['duration'] ?? '0s'}'.replaceAll('s', '')) ?? 0;
    final garis = (rt['polyline'] as Map?)?['encodedPolyline'] as String?;
    final pts = garis == null ? [dari, ke] : uraikanPolyline(garis);
    return Rute(pts, meter / 1000, math.max(1, (detik / 60).round()));
  }

  // ------------------------------------------------------------------ Places Autocomplete (New)
  static const _uuid = Uuid();
  static String? _sesi;

  /// Token sesi: SAMA untuk semua ketikan dalam satu pencarian, diganti setelah tempat dipilih.
  static String get tokenSesi => _sesi ??= _uuid.v4();
  static void selesaiSesi() => _sesi = null;

  static final _cacheSaran = <String, List<SaranTempat>>{};

  static Future<List<SaranTempat>> saranTempat(String kata, LatLng dekat) async {
    final q = kata.trim();
    if (!aktif || q.length < 3) return const [];
    final k = '${q.toLowerCase()}@${dekat.latitude.toStringAsFixed(2)},${dekat.longitude.toStringAsFixed(2)}';
    final ada = _cacheSaran[k];
    if (ada != null) return ada;
    final r = await _kirim(() => http.post(
          Uri.https('places.googleapis.com', '/v1/places:autocomplete'),
          headers: {'Content-Type': 'application/json', 'X-Goog-Api-Key': _kunci, ..._headerAndroid},
          body: jsonEncode({
            'input': q,
            'sessionToken': tokenSesi,
            'languageCode': 'id',
            'includedRegionCodes': ['id'],
            'locationBias': {
              'circle': {
                'center': {'latitude': dekat.latitude, 'longitude': dekat.longitude},
                'radius': 50000.0,
              },
            },
          }),
        ));
    if (r == null || r.statusCode != 200) return const [];
    final j = jsonDecode(r.body) as Map<String, dynamic>;
    final daftar = <SaranTempat>[];
    for (final s in (j['suggestions'] as List?) ?? const []) {
      final p = (s as Map)['placePrediction'] as Map?;
      if (p == null) continue;
      final f = p['structuredFormat'] as Map?;
      daftar.add(SaranTempat(
        p['placeId'] as String,
        ((f?['mainText'] as Map?)?['text'] ?? (p['text'] as Map?)?['text'] ?? '') as String,
        (f?['secondaryText'] as Map?)?['text'] as String?,
      ));
    }
    _cacheSaran[k] = daftar;
    return daftar;
  }

  static final _cacheTempat = <String, LatLng>{};

  /// Koordinat tempat yang dipilih (menutup sesi autocomplete).
  static Future<LatLng?> titikTempat(String placeId) async {
    final ada = _cacheTempat[placeId];
    if (ada != null) {
      selesaiSesi();
      return ada;
    }
    final token = tokenSesi;
    final r = await _kirim(() => http.get(
          Uri.https('places.googleapis.com', '/v1/places/$placeId', {'sessionToken': token, 'languageCode': 'id'}),
          headers: {'X-Goog-Api-Key': _kunci, 'X-Goog-FieldMask': 'id,location', ..._headerAndroid},
        ));
    selesaiSesi();
    if (r == null || r.statusCode != 200) return null;
    final loc = (jsonDecode(r.body) as Map<String, dynamic>)['location'] as Map?;
    if (loc == null) return null;
    final p = LatLng((loc['latitude'] as num).toDouble(), (loc['longitude'] as num).toDouble());
    _cacheTempat[placeId] = p;
    return p;
  }
}

class SaranTempat {
  final String placeId;
  final String nama;
  final String? alamat;
  const SaranTempat(this.placeId, this.nama, this.alamat);
}

/// Mengurai "encoded polyline" Google menjadi daftar titik (tanpa panggilan API).
List<LatLng> uraikanPolyline(String s) {
  final hasil = <LatLng>[];
  var i = 0, lat = 0, lng = 0;
  while (i < s.length) {
    for (var k = 0; k < 2; k++) {
      var geser = 0, nilai = 0, b = 0;
      do {
        b = s.codeUnitAt(i++) - 63;
        nilai |= (b & 0x1f) << geser;
        geser += 5;
      } while (b >= 0x20);
      final d = (nilai & 1) != 0 ? ~(nilai >> 1) : (nilai >> 1);
      if (k == 0) {
        lat += d;
      } else {
        lng += d;
      }
    }
    hasil.add(LatLng(lat / 1e5, lng / 1e5));
  }
  return hasil;
}
