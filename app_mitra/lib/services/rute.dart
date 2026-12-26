import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

/// Satu langkah belokan dari OSRM.
class Langkah {
  final String jenis; // turn, depart, arrive, roundabout, ...
  final String? arah; // left, right, slight left, straight, ...
  final String jalan;
  final double meter; // panjang langkah ini
  final LatLng titik; // titik belokan
  const Langkah(this.jenis, this.arah, this.jalan, this.meter, this.titik);

  /// Kalimat petunjuk bahasa Indonesia, mis. "Belok kiri ke Jalan Oe Aen Tuan".
  String get kalimat {
    final ke = jalan.isEmpty ? '' : ' ke $jalan';
    final arahTeks = switch (arah) {
      'left' => 'Belok kiri',
      'right' => 'Belok kanan',
      'slight left' => 'Serong kiri',
      'slight right' => 'Serong kanan',
      'sharp left' => 'Belok tajam kiri',
      'sharp right' => 'Belok tajam kanan',
      'uturn' => 'Putar balik',
      _ => 'Lurus',
    };
    return switch (jenis) {
      'arrive' => 'Tiba di tujuan',
      'depart' => 'Mulai jalan${jalan.isEmpty ? '' : ' di $jalan'}',
      'roundabout' || 'rotary' => 'Masuk bundaran$ke',
      'exit roundabout' || 'exit rotary' => 'Keluar bundaran$ke',
      'fork' => '${arah?.contains('left') == true ? 'Ambil kiri' : 'Ambil kanan'} di persimpangan$ke',
      'end of road' => '$arahTeks di ujung jalan$ke',
      'continue' || 'new name' => 'Lurus terus$ke',
      _ => '$arahTeks$ke',
    };
  }
}

class RuteMitra {
  final List<LatLng> titik;
  final double meter;
  final double detik;
  final List<Langkah> langkah;
  final bool dariJalan;
  const RuteMitra(this.titik, this.meter, this.detik, this.langkah, {this.dariJalan = true});

  int get menit => (detik / 60).ceil().clamp(1, 999);
  String get teksJarak => meter < 1000 ? '${meter.round()} m' : '${(meter / 1000).toStringAsFixed(1)} km';

  /// Belokan berikutnya (lewati langkah "depart").
  Langkah? get berikut {
    for (final l in langkah) {
      if (l.jenis != 'depart') return l;
    }
    return null;
  }

  /// Jarak dari posisi sekarang ke belokan berikutnya.
  double? get meterKeBerikut => langkah.isEmpty ? null : (langkah.first.jenis == 'depart' ? langkah.first.meter : 0);
}

const _jarak = Distance();
double jarakMeter(LatLng a, LatLng b) => _jarak.as(LengthUnit.Meter, a, b);

/// Rute jalan raya + petunjuk belokan (OSRM publik, gratis). Bila gagal: garis lurus.
Future<RuteMitra> cariRuteMitra(LatLng dari, LatLng ke) async {
  try {
    final uri = Uri.parse('https://router.project-osrm.org/route/v1/driving/'
        '${dari.longitude},${dari.latitude};${ke.longitude},${ke.latitude}'
        '?overview=full&geometries=geojson&steps=true');
    final res = await http.get(uri, headers: {'User-Agent': 'JasaSuruhNagi-Mitra/1.0'}).timeout(const Duration(seconds: 8));
    if (res.statusCode == 200) {
      final j = jsonDecode(res.body) as Map<String, dynamic>;
      final routes = j['routes'] as List?;
      if (routes != null && routes.isNotEmpty) {
        final r = routes.first as Map<String, dynamic>;
        final koor = [
          for (final c in r['geometry']['coordinates'] as List)
            LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()),
        ];
        final langkah = <Langkah>[];
        for (final leg in (r['legs'] as List? ?? [])) {
          for (final s in ((leg as Map)['steps'] as List? ?? [])) {
            final m = (s as Map)['maneuver'] as Map;
            final loc = m['location'] as List;
            langkah.add(Langkah(
              '${m['type'] ?? ''}',
              m['modifier'] as String?,
              '${s['name'] ?? ''}',
              (s['distance'] as num?)?.toDouble() ?? 0,
              LatLng((loc[1] as num).toDouble(), (loc[0] as num).toDouble()),
            ));
          }
        }
        return RuteMitra(koor, (r['distance'] as num).toDouble(), (r['duration'] as num).toDouble(), langkah);
      }
    }
  } catch (_) {}
  final m = jarakMeter(dari, ke) * 1.3;
  return RuteMitra([dari, ke], m, m / (25000 / 3600), const [], dariJalan: false);
}
