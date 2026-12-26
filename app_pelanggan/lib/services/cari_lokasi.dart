import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import 'api.dart';

/// Satu hasil pencarian lokasi.
class HasilLokasi {
  final String nama;
  final String? alamat;
  final LatLng titik;
  /// true = toko / warung terdaftar di JSN.
  final bool tokoJsn;
  const HasilLokasi(this.nama, this.alamat, this.titik, {this.tokoJsn = false});
}

const _jarak = Distance();

/// Cari alamat / tempat di sekitar [dekat]:
///  * toko JSN yang namanya cocok (paling atas),
///  * alamat & tempat dari OpenStreetMap (Nominatim), diutamakan yang dekat.
/// Catatan: server Nominatim publik dibatasi ±1 permintaan/detik — cocok untuk uji coba;
/// untuk banyak pengguna pakai server geocoding sendiri / berbayar.
Future<List<HasilLokasi>> cariLokasi(String kata, LatLng dekat) async {
  final q = kata.trim();
  if (q.length < 3) return const [];
  final hasil = <HasilLokasi>[];

  try {
    final toko = await Api.tokoSekitar(dekat);
    final k = q.toLowerCase();
    for (final t in toko) {
      if (t.nama.toLowerCase().contains(k)) {
        hasil.add(HasilLokasi(t.nama, t.alamat ?? 'Toko di JSN', t.lokasi, tokoJsn: true));
      }
    }
  } catch (_) {}

  try {
    const d = 0.6; // ± 60 km di sekitar titik peta
    final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
      'q': q,
      'format': 'jsonv2',
      'limit': '10',
      'countrycodes': 'id',
      'accept-language': 'id',
      'addressdetails': '0',
      'viewbox': '${dekat.longitude - d},${dekat.latitude + d},${dekat.longitude + d},${dekat.latitude - d}',
      'bounded': '0',
    });
    final res = await http
        .get(uri, headers: {'User-Agent': 'JasaSuruhNagi/1.0 (id.jasasuruhnagi.app_pelanggan)'})
        .timeout(const Duration(seconds: 8));
    if (res.statusCode == 200) {
      final rows = jsonDecode(res.body) as List;
      final osm = <HasilLokasi>[];
      for (final r in rows) {
        final m = r as Map<String, dynamic>;
        final lat = double.tryParse('${m['lat']}');
        final lon = double.tryParse('${m['lon']}');
        if (lat == null || lon == null) continue;
        final lengkap = (m['display_name'] as String?) ?? '';
        final nama = ((m['name'] as String?)?.trim().isNotEmpty ?? false) ? m['name'] as String : lengkap.split(',').first;
        osm.add(HasilLokasi(nama, lengkap, LatLng(lat, lon)));
      }
      osm.sort((a, b) => _jarak(a.titik, dekat).compareTo(_jarak(b.titik, dekat)));
      hasil.addAll(osm);
    }
  } catch (_) {}
  return hasil;
}

/// Teks jarak singkat dari [dari] ke [ke], mis. "850 m" / "3,2 km".
String jarakSingkat(LatLng dari, LatLng ke) {
  final m = _jarak(dari, ke);
  if (m < 1000) return '${m.round()} m';
  return '${(m / 1000).toStringAsFixed(1).replaceAll('.', ',')} km';
}
