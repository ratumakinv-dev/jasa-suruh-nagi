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
        jumlahRating = (r['jumlah_rating'] as num?)?.toInt() ?? 0;
}

class Api {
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
  static Future<List<LatLng>> mitraSekitar(LatLng p) async {
    final rows = await supabase.rpc('mitra_sekitar', params: {
      'p_lat': p.latitude,
      'p_lng': p.longitude,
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
