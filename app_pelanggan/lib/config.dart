// Nilai diisi saat build/run:
//   flutter run --dart-define-from-file=config.json
// (salin config.example.json menjadi config.json lalu isi)

class AppConfig {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  /// Web client ID dari Google Cloud (OAuth client tipe "Web application").
  static const googleWebClientId = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');

  /// Nomor WhatsApp admin untuk cadangan pesan, format 62xxxxxxxxxx.
  static const waAdmin = String.fromEnvironment('WA_ADMIN', defaultValue: '');

  /// Opsional: kunci API TomTom untuk lapisan lalu lintas di peta (kosong = tidak ditampilkan).
  static const tomtomKey = String.fromEnvironment('TOMTOM_KEY', defaultValue: '');

  /// Kunci Google Maps Platform untuk Geocoding, Routes & Places (dipanggil hemat, lihat services/google_peta.dart).
  /// Kosong = memakai cadangan gratis (OSRM / OpenStreetMap). Peta Google sendiri memakai MAPS_API_KEY di
  /// android/local.properties (lihat docs/GOOGLE-MAPS.md).
  static const googleMapsKey = String.fromEnvironment('GOOGLE_MAPS_KEY', defaultValue: '');

  /// SHA-1 sertifikat aplikasi (debug / rilis) untuk pembatasan kunci API Android. Boleh kosong.
  static const androidCertSha1 = String.fromEnvironment('ANDROID_CERT_SHA1', defaultValue: '');
  static const androidPackage = 'id.jasasuruhnagi.app_pelanggan';

  /// Titik awal peta: Larantuka.
  static const awalLat = -8.3402;
  static const awalLng = 122.9822;
}
