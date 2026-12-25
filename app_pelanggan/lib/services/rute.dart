import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

/// Hasil rute jalan raya antara dua titik.
class Rute {
  final List<LatLng> titik;
  final double jarakKm;
  final int menit;
  /// false = server rute tidak bisa dihubungi; garis lurus + perkiraan kasar.
  final bool dariJalan;
  const Rute(this.titik, this.jarakKm, this.menit, {this.dariJalan = true});
}

const _jarak = Distance();

/// Rute lewat jalan raya (OSRM, data OpenStreetMap).
/// Bila gagal, kembali ke garis lurus dengan perkiraan 1,3x jarak lurus, 25 km/jam.
/// Catatan: server OSRM publik cocok untuk uji coba; untuk banyak pengguna pakai server sendiri.
Future<Rute> cariRute(LatLng dari, LatLng ke) async {
  try {
    final uri = Uri.parse('https://router.project-osrm.org/route/v1/driving/'
        '${dari.longitude},${dari.latitude};${ke.longitude},${ke.latitude}'
        '?overview=full&geometries=geojson');
    final res = await http.get(uri, headers: {'User-Agent': 'JasaSuruhNagi/1.0'}).timeout(const Duration(seconds: 8));
    if (res.statusCode == 200) {
      final j = jsonDecode(res.body) as Map<String, dynamic>;
      final routes = j['routes'] as List?;
      if (routes != null && routes.isNotEmpty) {
        final r = routes.first as Map<String, dynamic>;
        final koor = (r['geometry']['coordinates'] as List)
            .map((c) => LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()))
            .toList();
        final km = (r['distance'] as num).toDouble() / 1000;
        final mnt = ((r['duration'] as num).toDouble() / 60).ceil();
        return Rute(koor, km, mnt < 1 ? 1 : mnt);
      }
    }
  } catch (_) {
    // jatuh ke perkiraan garis lurus
  }
  final km = _jarak.as(LengthUnit.Meter, dari, ke) / 1000 * 1.3;
  final mnt = (km / 25 * 60).ceil();
  return Rute([dari, ke], km, mnt < 1 ? 1 : mnt, dariJalan: false);
}

/// Jarak dua titik dalam meter.
double jarakMeter(LatLng a, LatLng b) => _jarak.as(LengthUnit.Meter, a, b);

/// Membaca kolom geography(point) dari Supabase: hex EWKB, teks "POINT(x y)", atau GeoJSON.
LatLng? bacaTitik(dynamic v) {
  if (v == null) return null;
  if (v is Map && v['coordinates'] is List) {
    final c = v['coordinates'] as List;
    return LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble());
  }
  if (v is! String || v.isEmpty) return null;
  final teks = RegExp(r'POINT\s*\(\s*([-\d.eE]+)\s+([-\d.eE]+)\s*\)').firstMatch(v);
  if (teks != null) {
    return LatLng(double.parse(teks.group(2)!), double.parse(teks.group(1)!));
  }
  try {
    final bytes = Uint8List(v.length ~/ 2);
    for (var i = 0; i < bytes.length; i++) {
      bytes[i] = int.parse(v.substring(i * 2, i * 2 + 2), radix: 16);
    }
    final bd = ByteData.sublistView(bytes);
    final urutan = bytes[0] == 1 ? Endian.little : Endian.big;
    final jenis = bd.getUint32(1, urutan);
    var o = 5;
    if (jenis & 0x20000000 != 0) o += 4; // ada SRID
    final x = bd.getFloat64(o, urutan);
    final y = bd.getFloat64(o + 8, urutan);
    return LatLng(y, x);
  } catch (_) {
    return null;
  }
}

/// "5 mnt", "1 j 10 mnt"
String teksMenit(int m) => m < 60 ? '$m mnt' : '${m ~/ 60} j ${m % 60} mnt';

/// "850 m", "2,4 km"
String teksJarak(double km) =>
    km < 1 ? '${(km * 1000 / 10).round() * 10} m' : '${km.toStringAsFixed(1).replaceAll('.', ',')} km';
