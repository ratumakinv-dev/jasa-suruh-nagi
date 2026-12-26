import 'dart:typed_data';

import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';
import 'notif.dart';

SupabaseClient get supabase => Supabase.instance.client;
String get uid => supabase.auth.currentUser!.id;

/// Data mitra milik pengguna yang login (null = belum mendaftar).
class DataMitra {
  final String kendaraan;
  final String? plat;
  final String statusVerifikasi; // menunggu | disetujui | ditolak
  final bool aktif;
  final String? alasanTolak;
  final String? merk, warna;
  final int? tahun;
  final List<String> kelengkapan;
  /// Path foto di bucket dokumen-mitra, kunci: lihat [jenisDokumen]
  final Map<String, String?> foto;
  DataMitra(this.kendaraan, this.plat, this.statusVerifikasi, this.aktif,
      {this.alasanTolak, this.merk, this.warna, this.tahun, this.kelengkapan = const [], this.foto = const {}});
}

/// Jenis foto dokumen pendaftaran mitra.
const jenisDokumen = <({String kode, String label, String petunjuk})>[
  (kode: 'diri', label: 'Foto wajah + KTP', petunjuk: 'Foto diri Anda sambil memegang KTP di samping wajah'),
  (kode: 'ktp', label: 'KTP', petunjuk: 'Seluruh KTP terlihat jelas, tidak buram'),
  (kode: 'sim', label: 'SIM', petunjuk: 'SIM yang masih berlaku, sesuai jenis kendaraan'),
  (kode: 'stnk', label: 'STNK', petunjuk: 'STNK kendaraan, nama & nomor plat terbaca'),
  (kode: 'pajak', label: 'Bukti pajak', petunjuk: 'Lembar pajak / tanda lunas pajak kendaraan tahun ini'),
  (kode: 'kendaraan', label: 'Kendaraan lengkap', petunjuk: 'Kendaraan dari samping: plat, spion, lampu & helm terlihat'),
];

class Tawaran {
  final int id;
  final String orderId;
  final String layanan;
  final String? alamatJemput;
  final String? alamatTujuan;
  final String? catatan;
  final int? tarif;
  final double? jarakKm;
  final double jemputLat, jemputLng;
  final double? tujuanLat, tujuanLng;
  final double? jarakKeJemputM;
  final DateTime kedaluwarsa;
  final String? merchantNama;
  final int? totalMakanan;

  Tawaran.dari(Map<String, dynamic> r)
      : id = (r['tawaran_id'] as num).toInt(),
        orderId = r['order_id'] as String,
        layanan = r['layanan'] as String,
        alamatJemput = r['alamat_jemput'] as String?,
        alamatTujuan = r['alamat_tujuan'] as String?,
        catatan = r['catatan'] as String?,
        tarif = (r['tarif'] as num?)?.toInt(),
        jarakKm = (r['jarak_km'] as num?)?.toDouble(),
        jemputLat = (r['jemput_lat'] as num).toDouble(),
        jemputLng = (r['jemput_lng'] as num).toDouble(),
        tujuanLat = (r['tujuan_lat'] as num?)?.toDouble(),
        tujuanLng = (r['tujuan_lng'] as num?)?.toDouble(),
        jarakKeJemputM = (r['jarak_ke_jemput_m'] as num?)?.toDouble(),
        kedaluwarsa = DateTime.parse(r['kedaluwarsa_at'] as String).toLocal(),
        merchantNama = r['merchant_nama'] as String?,
        totalMakanan = (r['total_makanan'] as num?)?.toInt();
}

class OrderAktif {
  final String id;
  final String layanan;
  final String status;
  final String? alamatJemput;
  final String? alamatTujuan;
  final String? catatan;
  final int? tarif;
  final double jemputLat, jemputLng;
  final double? tujuanLat, tujuanLng;
  final String pelangganNama;
  final String? pelangganHp;
  final String? merchantNama;
  final String? merchantHp;
  final int? totalMakanan;
  final String? statusMerchant;
  final List<({String nama, int jumlah, String? catatan})> items;

  bool get makan => layanan == 'makan';
  int get totalBayar => (tarif ?? 0) + (totalMakanan ?? 0);

  OrderAktif.dari(Map<String, dynamic> r)
      : id = r['order_id'] as String,
        layanan = r['layanan'] as String,
        status = r['status'] as String,
        alamatJemput = r['alamat_jemput'] as String?,
        alamatTujuan = r['alamat_tujuan'] as String?,
        catatan = r['catatan'] as String?,
        tarif = (r['tarif'] as num?)?.toInt(),
        jemputLat = (r['jemput_lat'] as num).toDouble(),
        jemputLng = (r['jemput_lng'] as num).toDouble(),
        tujuanLat = (r['tujuan_lat'] as num?)?.toDouble(),
        tujuanLng = (r['tujuan_lng'] as num?)?.toDouble(),
        pelangganNama = r['pelanggan_nama'] as String,
        pelangganHp = r['pelanggan_hp'] as String?,
        merchantNama = r['merchant_nama'] as String?,
        merchantHp = r['merchant_hp'] as String?,
        totalMakanan = (r['total_makanan'] as num?)?.toInt(),
        statusMerchant = r['status_merchant'] as String?,
        items = [
          for (final i in (r['items'] as List? ?? []))
            (
              nama: (i as Map)['nama'] as String,
              jumlah: (i['jumlah'] as num).toInt(),
              catatan: i['catatan'] as String?,
            ),
        ];
}

/// Akun yang daftar dengan nomor HP memakai email internal ini (tidak pernah dikirimi email).
const domainAkunHp = 'hp.jasasuruhnagi.id';

/// Ubah nomor HP (08…, +62…, 62…) ke bentuk 62xxxxxxxxxx. null bila tidak sah.
String? normalNomorHp(String v) {
  var d = v.replaceAll(RegExp(r'[^0-9]'), '');
  if (d.startsWith('0')) d = '62${d.substring(1)}';
  if (d.startsWith('8')) d = '62$d';
  if (!d.startsWith('62') || d.length < 10 || d.length > 15) return null;
  return d;
}

class Api {
  /// Email akun yang login; null bila akun nomor HP.
  static String? get emailAkun {
    final e = supabase.auth.currentUser?.email;
    if (e == null || e.isEmpty || e.endsWith('@$domainAkunHp')) return null;
    return e;
  }

  /// Cara masuk akun ini, untuk ditampilkan di profil.
  static String get caraMasuk {
    final u = supabase.auth.currentUser;
    if (u == null) return '-';
    final e = u.email ?? '';
    if (e.endsWith('@$domainAkunHp')) return 'Nomor HP +${e.split('@').first}';
    final google = (u.appMetadata['providers'] as List?)?.contains('google') ?? u.appMetadata['provider'] == 'google';
    return google ? 'Google · $e' : 'Email · $e';
  }

  // ---------- Login ----------
  static bool _googleSiap = false;

  static Future<void> masukDenganGoogle() async {
    final google = GoogleSignIn.instance;
    if (!_googleSiap) {
      await google.initialize(serverClientId: AppConfig.googleWebClientId);
      _googleSiap = true;
    }
    final akun = await google.authenticate();
    final idToken = akun.authentication.idToken;
    if (idToken == null) throw const AuthException('Token Google tidak ditemukan.');
    final izin = await akun.authorizationClient.authorizationForScopes(const ['email', 'profile']);
    await supabase.auth.signInWithIdToken(
      provider: OAuthProvider.google,
      idToken: idToken,
      accessToken: izin?.accessToken,
    );
  }

  static Future<void> keluar() async {
    await Notif.berhenti();
    try {
      await setAktif(false);
    } catch (_) {}
    try {
      await GoogleSignIn.instance.signOut();
    } catch (_) {}
    await supabase.auth.signOut();
  }

  // ---------- Profil & pendaftaran ----------
  static Future<Map<String, dynamic>?> profilSaya() =>
      supabase.from('profiles').select('nama, no_hp, foto_url, dibuat_at').eq('id', uid).maybeSingle();

  /// Foto wajah (publik, dilihat pelanggan). Mengembalikan alamat publiknya dan menyimpannya di profil.
  static Future<String> unggahFotoProfil(Uint8List bytes) async {
    final path = '$uid/profil-${DateTime.now().millisecondsSinceEpoch}.jpg';
    await supabase.storage.from('foto-profil').uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(contentType: 'image/jpeg'), // nama file unik → tanpa upsert (upsert butuh izin baca)
        );
    final url = supabase.storage.from('foto-profil').getPublicUrl(path);
    await supabase.from('profiles').update({'foto_url': url}).eq('id', uid);
    return url;
  }

  static Future<DataMitra?> mitraSaya() async {
    final r = await supabase
        .from('mitra')
        .select('kendaraan, plat, status_verifikasi, aktif, alasan_tolak, '
            'merk_kendaraan, warna_kendaraan, tahun_kendaraan, kelengkapan, '
            '${jenisDokumen.map((d) => 'foto_${d.kode}').join(', ')}')
        .eq('profile_id', uid)
        .maybeSingle();
    if (r == null) return null;
    return DataMitra(
      r['kendaraan'] as String,
      r['plat'] as String?,
      r['status_verifikasi'] as String,
      r['aktif'] as bool,
      alasanTolak: r['alasan_tolak'] as String?,
      merk: r['merk_kendaraan'] as String?,
      warna: r['warna_kendaraan'] as String?,
      tahun: r['tahun_kendaraan'] as int?,
      kelengkapan: [for (final k in (r['kelengkapan'] as List?) ?? const []) k as String],
      foto: {for (final d in jenisDokumen) d.kode: r['foto_${d.kode}'] as String?},
    );
  }

  /// Unggah satu foto dokumen (JPEG) ke folder milik sendiri. Mengembalikan path-nya.
  static Future<String> unggahDokumen(String jenis, Uint8List bytes) async {
    final path = '$uid/$jenis-${DateTime.now().millisecondsSinceEpoch}.jpg';
    await supabase.storage.from('dokumen-mitra').uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(contentType: 'image/jpeg'), // tanpa upsert: nama file selalu baru
        );
    return path;
  }

  /// Link sementara (10 menit) untuk menampilkan foto dokumen sendiri.
  static Future<String> linkDokumen(String path) =>
      supabase.storage.from('dokumen-mitra').createSignedUrl(path, 600);

  static Future<void> daftar({
    required String nama,
    required String noHp,
    required String kendaraan,
    required String plat,
    required String merk,
    required String warna,
    required int tahun,
    required List<String> kelengkapan,
    required Map<String, String> foto,
    bool ajukanUlang = false,
  }) async {
    await supabase.from('profiles').update({'nama': nama, 'no_hp': noHp}).eq('id', uid);
    // upsert: aman bila tombol Daftar ditekan lebih dari sekali
    await supabase.from('mitra').upsert({
      'profile_id': uid,
      'kendaraan': kendaraan,
      'plat': plat,
      'merk_kendaraan': merk,
      'warna_kendaraan': warna,
      'tahun_kendaraan': tahun,
      'kelengkapan': kelengkapan,
      for (final e in foto.entries) 'foto_${e.key}': e.value,
    }, onConflict: 'profile_id');
    if (ajukanUlang) await supabase.rpc('ajukan_ulang_verifikasi');
  }

  static Future<void> setAktif(bool aktif) =>
      supabase.from('mitra').update({'aktif': aktif}).eq('profile_id', uid);

  static Future<void> kirimLokasi(double lat, double lng) =>
      supabase.rpc('update_lokasi', params: {'p_lat': lat, 'p_lng': lng});

  // ---------- Tawaran & order ----------
  static Future<List<Tawaran>> tawaranSaya() async {
    final rows = await supabase.rpc('tawaran_saya') as List;
    return [for (final r in rows) Tawaran.dari(r as Map<String, dynamic>)];
  }

  static Future<void> terima(int tawaranId) =>
      supabase.rpc('terima_tawaran', params: {'p_tawaran': tawaranId});

  static Future<void> tolak(int tawaranId) =>
      supabase.rpc('tolak_tawaran', params: {'p_tawaran': tawaranId});

  static Future<List<OrderAktif>> orderAktif() async {
    final rows = await supabase.rpc('order_aktif_mitra') as List;
    return [for (final r in rows) OrderAktif.dari(r as Map<String, dynamic>)];
  }

  /// Ambil makanan di toko dengan kode 4 digit dari kasir.
  static Future<void> ambilMakanan(String orderId, String kode) =>
      supabase.rpc('mitra_ambil_makanan', params: {'p_order': orderId, 'p_kode': kode});

  static Future<void> ubahStatus(String orderId, String status) =>
      supabase.rpc('ubah_status_mitra', params: {'p_order': orderId, 'p_status': status});

  static Future<List<Map<String, dynamic>>> riwayat() => supabase
      .from('orders')
      .select('id, layanan, status, tarif, alamat_jemput, alamat_tujuan, dibuat_at, selesai_at')
      .eq('mitra_id', uid)
      .inFilter('status', ['selesai', 'batal'])
      .order('dibuat_at', ascending: false)
      .limit(50);

  // ---------- Rating ----------
  /// Rata-rata bintang dari pelanggan untuk mitra ini.
  static Future<({double? rata, int jumlah})> ratingSaya() async {
    final rows = await supabase.from('ratings').select('nilai').eq('untuk', uid) as List;
    if (rows.isEmpty) return (rata: null, jumlah: 0);
    final total = rows.fold<int>(0, (s, r) => s + ((r['nilai'] as num).toInt()));
    return (rata: total / rows.length, jumlah: rows.length);
  }

  /// Mitra menilai pelanggan setelah order selesai.
  static Future<void> nilaiPelanggan(String orderId, int nilai, String komentar) async {
    final o = await supabase.from('orders').select('pelanggan_id').eq('id', orderId).single();
    await supabase.from('ratings').insert({
      'order_id': orderId,
      'dari': uid,
      'untuk': o['pelanggan_id'],
      'nilai': nilai,
      if (komentar.trim().isNotEmpty) 'komentar': komentar.trim(),
    });
  }

  /// Dengarkan perubahan tawaran & order milik mitra ini.
  static RealtimeChannel dengarkan(void Function() onUbah) {
    return supabase
        .channel('mitra-$uid')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'order_tawaran',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'mitra_id',
            value: uid,
          ),
          callback: (_) => onUbah(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'orders',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'mitra_id',
            value: uid,
          ),
          callback: (_) => onUbah(),
        )
        .subscribe();
  }
}
