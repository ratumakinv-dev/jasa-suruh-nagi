import 'dart:typed_data';

import 'package:google_sign_in/google_sign_in.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';
import 'notif.dart';

SupabaseClient get supabase => Supabase.instance.client;

/// Titik peta -> format PostGIS yang diterima Supabase.
String keGeo(LatLng p) => 'SRID=4326;POINT(${p.longitude} ${p.latitude})';

class Layanan {
  final String kode;
  final String nama;
  Layanan(this.kode, this.nama);
}

class PerkiraanTarif {
  final double jarakKm;
  final int tarif;
  PerkiraanTarif(this.jarakKm, this.tarif);
}

class InfoMitra {
  final String nama;
  final String? noHp;
  final String? fotoUrl;
  final String kendaraan;
  final String? plat;
  final LatLng? posisi;
  final double? ratingRata;
  final int jumlahRating;
  final String? merk, warna;
  final int? tahun;
  final List<String> kelengkapan;
  final DateTime? lokasiAt;

  static const _namaJenis = {
    'motor': 'Motor',
    'motor_matic': 'Motor matic',
    'bentor': 'Bentor',
    'mobil': 'Mobil',
    'minibus': 'Minibus',
    'pickup': 'Pick-up',
    'truk': 'Truk',
  };
  String get jenis => _namaJenis[kendaraan] ?? kendaraan;

  /// Contoh: "Honda Vario 125 · Hitam" (atau jenis kendaraan bila merk belum diisi).
  String get ringkasKendaraan =>
      [merk ?? jenis, if (warna != null) warna!].join(' · ');

  InfoMitra.dari(Map<String, dynamic> r)
      : nama = r['nama'] as String,
        noHp = r['no_hp'] as String?,
        fotoUrl = r['foto_url'] as String?,
        kendaraan = (r['kendaraan'] as String?) ?? 'motor',
        plat = r['plat'] as String?,
        posisi = r['lat'] == null
            ? null
            : LatLng((r['lat'] as num).toDouble(), (r['lng'] as num).toDouble()),
        ratingRata = (r['rating_rata'] as num?)?.toDouble(),
        jumlahRating = (r['jumlah_rating'] as num?)?.toInt() ?? 0,
        merk = r['merk_kendaraan'] as String?,
        warna = r['warna_kendaraan'] as String?,
        tahun = (r['tahun_kendaraan'] as num?)?.toInt(),
        kelengkapan = [for (final k in (r['kelengkapan'] as List?) ?? const []) k as String],
        lokasiAt = r['lokasi_at'] == null ? null : DateTime.tryParse(r['lokasi_at'] as String);
}

/// Toko / warung untuk layanan Makanan.
class Toko {
  final String id;
  final String nama;
  final String kategori;
  final String? deskripsi;
  final String? foto;
  final String? alamat;
  final String? jamBuka;
  final bool buka;
  final double jarakM;
  final LatLng lokasi;
  final int jumlahPesanan;
  final double? ratingRata;
  final int jumlahUlasan;
  final List<String> jenisMasakan;
  final int diskonPersen;
  final String? promoTeks;
  final bool bisaAmbil;
  final int? hargaMin;
  final List<({int id, String nama, String? foto, int harga})> menuUnggulan;

  Toko.dari(Map<String, dynamic> r)
      : id = r['id'] as String,
        nama = r['nama'] as String,
        kategori = (r['kategori'] as String?) ?? 'makanan',
        deskripsi = r['deskripsi'] as String?,
        foto = r['foto'] as String?,
        alamat = r['alamat'] as String?,
        jamBuka = r['jam_buka'] as String?,
        buka = (r['buka'] as bool?) ?? false,
        jarakM = (r['jarak_m'] as num?)?.toDouble() ?? 0,
        lokasi = LatLng((r['lat'] as num).toDouble(), (r['lng'] as num).toDouble()),
        jumlahPesanan = (r['jumlah_pesanan'] as num?)?.toInt() ?? 0,
        ratingRata = (r['rating_rata'] as num?)?.toDouble(),
        jumlahUlasan = (r['jumlah_ulasan'] as num?)?.toInt() ?? 0,
        jenisMasakan = [for (final j in (r['jenis_masakan'] as List? ?? [])) '$j'],
        diskonPersen = (r['diskon_persen'] as num?)?.toInt() ?? 0,
        promoTeks = r['promo_teks'] as String?,
        bisaAmbil = (r['bisa_ambil'] as bool?) ?? false,
        hargaMin = (r['harga_min'] as num?)?.toInt(),
        menuUnggulan = [
          for (final m in (r['menu_unggulan'] as List? ?? []))
            (
              id: ((m as Map)['id'] as num).toInt(),
              nama: '${m['nama']}',
              foto: m['foto'] as String?,
              harga: (m['harga'] as num).toInt(),
            ),
        ];

  bool get adaPromo => diskonPersen > 0 || (promoTeks ?? '').trim().isNotEmpty;

  /// Perkiraan waktu antar (menit): siapkan ±15 mnt + perjalanan ±25 km/jam.
  int get menitAntar => 15 + (jarakM / 1000 / 25 * 60).round();
}

/// Jenis masakan toko (sama dengan aplikasi merchant).
const jenisMasakan = <String, String>{
  'ayam': 'Ayam & Bebek',
  'ikan': 'Ikan & Seafood',
  'nusantara': 'Nusantara',
  'bakso': 'Bakso & Soto',
  'mie': 'Mie & Nasi Goreng',
  'sate': "Sate & Se'i",
  'cepat_saji': 'Cepat Saji',
  'jajanan': 'Kue & Jajanan',
  'kopi': 'Kopi & Minuman',
  'sayur': 'Sayur & Sehat',
};

/// Satu pilihan varian, mis. "Pedas" (+Rp0) atau "Telur" (+Rp4.000).
class PilihanOpsi {
  final String nama;
  final int harga;
  const PilihanOpsi(this.nama, this.harga);
}

/// Kelompok varian pada menu, mis. "Level pedas" (wajib, pilih 1).
class GrupOpsi {
  final String nama;
  final bool wajib;
  final int maks;
  final List<PilihanOpsi> pilihan;
  GrupOpsi.dari(Map<String, dynamic> r)
      : nama = '${r['nama']}',
        wajib = (r['wajib'] as bool?) ?? false,
        maks = (r['maks'] as num?)?.toInt() ?? 1,
        pilihan = [
          for (final p in (r['pilihan'] as List? ?? []))
            PilihanOpsi('${(p as Map)['nama']}', (p['harga'] as num?)?.toInt() ?? 0),
        ];
}

class MenuToko {
  final int id;
  final String nama;
  final String? deskripsi;
  /// Harga jual (sudah termasuk promo toko).
  final int harga;
  /// Harga sebelum diskon (dicoret), bila ada.
  final int? hargaCoret;
  final String? foto;
  final String? kategori;
  final bool tersedia;
  final bool rekomendasi;
  final List<GrupOpsi> opsi;
  final int? stok;
  final int terjual;

  MenuToko.dari(Map<String, dynamic> r)
      : id = (r['id'] as num).toInt(),
        nama = r['nama'] as String,
        deskripsi = r['deskripsi'] as String?,
        harga = (r['harga'] as num).toInt(),
        hargaCoret = (r['harga_coret'] as num?)?.toInt(),
        foto = r['foto'] as String?,
        kategori = r['kategori'] as String?,
        tersedia = (r['tersedia'] as bool?) ?? true,
        rekomendasi = (r['rekomendasi'] as bool?) ?? false,
        opsi = [for (final g in (r['opsi'] as List? ?? [])) GrupOpsi.dari(Map<String, dynamic>.from(g as Map))],
        stok = (r['stok'] as num?)?.toInt(),
        terjual = (r['terjual'] as num?)?.toInt() ?? 0;

  bool get adaCoret => hargaCoret != null && hargaCoret! > harga;
}

/// Ulasan toko dari pelanggan.
class UlasanToko {
  final String nama;
  final int nilai;
  final String? komentar;
  final String? balasan;
  final String? item;
  final DateTime dibuat;
  UlasanToko.dari(Map<String, dynamic> r)
      : nama = (r['nama'] as String?) ?? 'Pelanggan',
        nilai = (r['nilai'] as num).toInt(),
        komentar = r['komentar'] as String?,
        balasan = r['balasan'] as String?,
        item = r['item'] as String?,
        dibuat = DateTime.parse(r['dibuat_at'] as String).toLocal();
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
    final akun = await google.authenticate(); // melempar error bila dibatalkan
    final idToken = akun.authentication.idToken;
    if (idToken == null) {
      throw const AuthException('Token Google tidak ditemukan.');
    }
    final izin = await akun.authorizationClient
        .authorizationForScopes(const ['email', 'profile']);
    await supabase.auth.signInWithIdToken(
      provider: OAuthProvider.google,
      idToken: idToken,
      accessToken: izin?.accessToken,
    );
  }

  /// true bila akun yang login juga terdaftar sebagai mitra (pesanan tidak ditawarkan ke diri sendiri).
  static Future<bool> akunJugaMitra() async {
    final r = await supabase.from('mitra').select('profile_id').eq('profile_id', supabase.auth.currentUser!.id).maybeSingle();
    return r != null;
  }

  static Future<void> keluar() async {
    await Notif.berhenti();
    try {
      await GoogleSignIn.instance.signOut();
    } catch (_) {}
    await supabase.auth.signOut();
  }

  // ---------- Profil ----------
  static Future<Map<String, dynamic>?> profilSaya() async {
    final uid = supabase.auth.currentUser?.id;
    if (uid == null) return null;
    return await supabase.from('profiles').select().eq('id', uid).maybeSingle();
  }

  static Future<void> simpanProfil({required String nama, required String noHp}) async {
    final uid = supabase.auth.currentUser!.id;
    await supabase.from('profiles').update({'nama': nama, 'no_hp': noHp}).eq('id', uid);
  }

  /// Foto profil ke bucket publik "foto-profil/<uid>/", lalu simpan URL-nya.
  static Future<String> unggahFotoProfil(Uint8List bytes) async {
    final uid = supabase.auth.currentUser!.id;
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

  // ---------- Layanan & tarif ----------
  static Future<List<Layanan>> daftarLayanan() async {
    final rows = await supabase.from('layanan').select('kode, nama').eq('aktif', true);
    return [for (final r in rows) Layanan(r['kode'] as String, r['nama'] as String)];
  }

  static Future<PerkiraanTarif?> hitungTarif(String layanan, LatLng jemput, LatLng tujuan) async {
    final res = await supabase.rpc('hitung_tarif', params: {
      'p_layanan': layanan,
      'p_jemput': keGeo(jemput),
      'p_tujuan': keGeo(tujuan),
    });
    if (res is List && res.isNotEmpty) {
      final r = res.first as Map<String, dynamic>;
      return PerkiraanTarif((r['jarak_km'] as num).toDouble(), (r['tarif'] as num).toInt());
    }
    return null;
  }

  // ---------- Order ----------
  static Future<String> buatOrder({
    required String layanan,
    required LatLng jemput,
    required String alamatJemput,
    LatLng? tujuan,
    String? alamatTujuan,
    String? catatan,
    PerkiraanTarif? perkiraan,
  }) async {
    final row = await supabase
        .from('orders')
        .insert({
          'pelanggan_id': supabase.auth.currentUser!.id,
          'layanan': layanan,
          'titik_jemput': keGeo(jemput),
          'alamat_jemput': alamatJemput,
          if (tujuan != null) 'titik_tujuan': keGeo(tujuan),
          'alamat_tujuan': alamatTujuan,
          'catatan': catatan,
          'jarak_km': perkiraan?.jarakKm,
          'tarif': perkiraan?.tarif,
        })
        .select('id')
        .single();
    return row['id'] as String;
  }

  /// Status order secara langsung (realtime).
  static Stream<Map<String, dynamic>?> pantauOrder(String id) {
    return supabase
        .from('orders')
        .stream(primaryKey: ['id'])
        .eq('id', id)
        .map((rows) => rows.isEmpty ? null : rows.first);
  }

  // ---------- Tahap 2: mitra ----------
  /// Posisi perkiraan mitra aktif di sekitar titik (tanpa identitas).
  /// Mitra aktif di sekitar titik; [layanan] menyaring jenis kendaraan yang cocok.
  static Future<List<LatLng>> mitraSekitar(LatLng p, {String? layanan}) async {
    final rows = await supabase.rpc('mitra_sekitar', params: {
      'p_lat': p.latitude,
      'p_lng': p.longitude,
      if (layanan != null) 'p_layanan': layanan,
    }) as List;
    return [
      for (final r in rows)
        LatLng((r['lat'] as num).toDouble(), (r['lng'] as num).toDouble()),
    ];
  }

  /// Dorong pencarian mitra berikutnya bila tawaran sebelumnya habis waktu.
  static Future<void> cekTawaran(String orderId) =>
      supabase.rpc('cek_tawaran', params: {'p_order': orderId});

  static Future<InfoMitra?> infoMitra(String orderId) async {
    final rows = await supabase.rpc('info_mitra_order', params: {'p_order': orderId}) as List;
    if (rows.isEmpty) return null;
    return InfoMitra.dari(rows.first as Map<String, dynamic>);
  }

  // ---------- Makanan ----------
  static Future<List<Toko>> tokoSekitar(LatLng p) async {
    final rows = await supabase.rpc('merchant_sekitar', params: {'p_lat': p.latitude, 'p_lng': p.longitude}) as List;
    return [for (final r in rows) Toko.dari(r as Map<String, dynamic>)];
  }

  static Future<List<MenuToko>> menuToko(String tokoId) async {
    final rows = await supabase.rpc('menu_toko', params: {'p_merchant': tokoId}) as List;
    return [for (final r in rows) MenuToko.dari(Map<String, dynamic>.from(r as Map))];
  }

  static Future<List<UlasanToko>> ulasanToko(String tokoId, {int batas = 30}) async {
    final rows = await supabase.rpc('ulasan_toko_list', params: {'p_merchant': tokoId, 'p_batas': batas}) as List;
    return [for (final r in rows) UlasanToko.dari(Map<String, dynamic>.from(r as Map))];
  }

  static Future<void> ulasToko(String orderId, int nilai, String? komentar) =>
      supabase.rpc('ulas_toko', params: {'p_order': orderId, 'p_nilai': nilai, 'p_komentar': komentar});

  static Future<bool> sudahUlasToko(String orderId) async {
    final r = await supabase.from('ulasan_toko').select('nilai').eq('order_id', orderId).maybeSingle();
    return r != null;
  }

  static Future<Set<String>> tokoFavorit() async {
    final rows = await supabase.from('favorit_toko').select('merchant_id');
    return {for (final r in rows) r['merchant_id'] as String};
  }

  static Future<void> setFavorit(String tokoId, bool favorit) async {
    final uid = supabase.auth.currentUser!.id;
    if (favorit) {
      await supabase.from('favorit_toko').upsert({'pelanggan_id': uid, 'merchant_id': tokoId});
    } else {
      await supabase.from('favorit_toko').delete().eq('pelanggan_id', uid).eq('merchant_id', tokoId);
    }
  }

  /// Toko yang pernah dipesan (terbaru dulu) — untuk "Pesan Ulang".
  static Future<List<String>> tokoPernahDipesan() async {
    final rows = await supabase
        .from('orders')
        .select('merchant_id, dibuat_at')
        .eq('pelanggan_id', supabase.auth.currentUser!.id)
        .eq('layanan', 'makan')
        .eq('status', 'selesai')
        .order('dibuat_at', ascending: false)
        .limit(30);
    final hasil = <String>[];
    for (final r in rows) {
      final id = r['merchant_id'] as String?;
      if (id != null && !hasil.contains(id)) hasil.add(id);
    }
    return hasil;
  }

  /// Kirim pesanan makanan. Harga, promo & varian dihitung ulang di server.
  static Future<String> pesanMakanan({
    required String tokoId,
    required List<({int menuId, int jumlah, String? catatan, List<({String grup, String nama})> opsi})> items,
    LatLng? tujuan,
    String? alamatTujuan,
    String? catatan,
    String metode = 'antar',
    bool alatMakan = false,
    String jikaHabis = 'hubungi',
    String? catatanAlamat,
  }) async {
    final id = await supabase.rpc('pesan_makanan', params: {
      'p_merchant': tokoId,
      'p_items': [
        for (final e in items)
          {
            'menu_id': e.menuId,
            'jumlah': e.jumlah,
            'catatan': e.catatan,
            'opsi': [for (final o in e.opsi) {'grup': o.grup, 'nama': o.nama}],
          },
      ],
      'p_tujuan': tujuan == null ? null : keGeo(tujuan),
      'p_alamat_tujuan': alamatTujuan,
      'p_catatan': catatan,
      'p_metode': metode,
      'p_alat_makan': alatMakan,
      'p_jika_habis': jikaHabis,
      'p_catatan_alamat': catatanAlamat,
    });
    return id as String;
  }

  static Future<List<Map<String, dynamic>>> itemPesanan(String orderId) async {
    final rows = await supabase.from('order_item').select('nama, harga, jumlah, catatan, opsi').eq('order_id', orderId).order('id');
    return [for (final r in rows) Map<String, dynamic>.from(r)];
  }

  // ---------- Rating ----------
  static Future<bool> sudahRating(String orderId) async {
    final r = await supabase
        .from('ratings')
        .select('nilai')
        .eq('order_id', orderId)
        .eq('dari', supabase.auth.currentUser!.id)
        .maybeSingle();
    return r != null;
  }

  static Future<void> kirimRating({
    required String orderId,
    required String mitraId,
    required int nilai,
    String? komentar,
  }) async {
    await supabase.from('ratings').insert({
      'order_id': orderId,
      'dari': supabase.auth.currentUser!.id,
      'untuk': mitraId,
      'nilai': nilai,
      if (komentar != null && komentar.trim().isNotEmpty) 'komentar': komentar.trim(),
    });
  }

  static Future<void> batalkanOrder(String id) async {
    // Lewat fungsi server (0008): pelanggan tidak boleh mengubah order secara langsung.
    await supabase.rpc('batalkan_order', params: {'p_order': id});
  }

  static Future<List<Map<String, dynamic>>> riwayatOrder() async {
    final uid = supabase.auth.currentUser!.id;
    return await supabase
        .from('orders')
        .select('id, layanan, status, tarif, alamat_jemput, alamat_tujuan, dibuat_at')
        .eq('pelanggan_id', uid)
        .order('dibuat_at', ascending: false)
        .limit(30);
  }
}
