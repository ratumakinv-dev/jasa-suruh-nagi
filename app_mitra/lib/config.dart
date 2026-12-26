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

  static const paketAndroid = 'id.jasasuruhnagi.app_mitra';

  /// Titik awal peta: Larantuka.
  static const awalLat = -8.3402;
  static const awalLng = 122.9822;
}
