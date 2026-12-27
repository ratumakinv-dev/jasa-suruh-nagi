import 'dart:typed_data';

import 'package:google_sign_in/google_sign_in.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';
import 'notif.dart';

SupabaseClient get supabase => Supabase.instance.client;
String get uid => supabase.auth.currentUser!.id;

String keGeo(LatLng p) => 'SRID=4326;POINT(${p.longitude} ${p.latitude})';

const kategoriToko = {
  'makanan': 'Makanan',
  'minuman': 'Minuman',
  'kue': 'Kue & jajanan',
  'lainnya': 'Lainnya',
};

/// Toko milik pengguna yang login.
/// Dokumen usaha (bucket privat "dokumen-usaha"; hanya pemilik & admin).
const jenisDokumenUsaha = <({String kode, String label, String petunjuk})>[
  (kode: 'izin', label: 'Izin / identitas usaha', petunjuk: 'NIB, SKU dari desa/kelurahan, atau surat izin usaha'),
  (kode: 'pemilik', label: 'Foto diri pemilik', petunjuk: 'Foto wajah Anda sambil memegang KTP'),
  (kode: 'ktp', label: 'KTP pemilik', petunjuk: 'Seluruh KTP terlihat jelas, tidak buram'),
  (kode: 'tempat', label: 'Lokasi usaha', petunjuk: 'Tampak depan tempat usaha, papan nama terlihat'),
];

class Toko {
  final String id;
  final String nama;
  final String kategori;
  final String? deskripsi;
  final String? noHp;
  final String? alamat;
  final LatLng? lokasi;
  final String? foto;
  final String? jamBuka;
  final bool buka;
  final String statusVerifikasi; // menunggu | disetujui | ditolak
  final String? alasanTolak;
  /// Path dokumen usaha, kunci: lihat [jenisDokumenUsaha]
  final Map<String, String?> dokumen;
  final List<String> jenisMasakan;
  final int diskonPersen;
  final String? promoTeks;
  final bool bisaAmbil;

  bool get dokumenLengkap => jenisDokumenUsaha.every((d) => dokumen[d.kode] != null);

  Toko.dari(Map<String, dynamic> r)
      : id = r['id'] as String,
        nama = r['nama'] as String,
        kategori = (r['kategori'] as String?) ?? 'makanan',
        deskripsi = r['deskripsi'] as String?,
        noHp = r['no_hp'] as String?,
        alamat = r['alamat'] as String?,
        lokasi = r['lat'] == null ? null : LatLng((r['lat'] as num).toDouble(), (r['lng'] as num).toDouble()),
        foto = r['foto'] as String?,
        jamBuka = r['jam_buka'] as String?,
        buka = (r['buka'] as bool?) ?? false,
        statusVerifikasi = r['status_verifikasi'] as String,
        alasanTolak = r['alasan_tolak'] as String?,
        dokumen = {for (final d in jenisDokumenUsaha) d.kode: r['foto_${d.kode}'] as String?},
        jenisMasakan = [for (final j in (r['jenis_masakan'] as List? ?? [])) '$j'],
        diskonPersen = (r['diskon_persen'] as num?)?.toInt() ?? 0,
        promoTeks = r['promo_teks'] as String?,
        bisaAmbil = (r['bisa_ambil'] as bool?) ?? true;
}

/// Jenis masakan toko (sama dengan aplikasi pelanggan). Maks. 5 per toko.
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

/// Satu kelompok varian menu, mis. "Level pedas" (wajib, pilih 1) berisi beberapa pilihan.
class GrupOpsi {
  String nama;
  bool wajib;
  int maks;
  List<({String nama, int harga})> pilihan;
  GrupOpsi({required this.nama, this.wajib = false, this.maks = 1, List<({String nama, int harga})>? pilihan})
      : pilihan = pilihan ?? [];

  GrupOpsi.dari(Map<String, dynamic> r)
      : nama = '${r['nama']}',
        wajib = (r['wajib'] as bool?) ?? false,
        maks = (r['maks'] as num?)?.toInt() ?? 1,
        pilihan = [
          for (final p in (r['pilihan'] as List? ?? []))
            (nama: '${(p as Map)['nama']}', harga: (p['harga'] as num?)?.toInt() ?? 0),
        ];

  Map<String, dynamic> keJson() => {
        'nama': nama.trim(),
        'wajib': wajib,
        'maks': maks,
        'pilihan': [for (final p in pilihan) {'nama': p.nama.trim(), 'harga': p.harga}],
      };
}

class Menu {
  final int id;
  final String nama;
  final String? deskripsi;
  final int harga;
  final String? foto;
  final String? kategori;
  final bool tersedia;
  final int urutan;
  /// null = stok tidak dihitung.
  final int? stok;
  final int? hargaCoret;
  final bool rekomendasi;
  final List<GrupOpsi> opsi;

  Menu.dari(Map<String, dynamic> r)
      : id = (r['id'] as num).toInt(),
        nama = r['nama'] as String,
        deskripsi = r['deskripsi'] as String?,
        harga = (r['harga'] as num).toInt(),
        foto = r['foto'] as String?,
        kategori = r['kategori'] as String?,
        tersedia = (r['tersedia'] as bool?) ?? true,
        urutan = (r['urutan'] as num?)?.toInt() ?? 0,
        stok = (r['stok'] as num?)?.toInt(),
        hargaCoret = (r['harga_coret'] as num?)?.toInt(),
        rekomendasi = (r['rekomendasi'] as bool?) ?? false,
        opsi = [for (final g in (r['opsi'] as List? ?? [])) GrupOpsi.dari(Map<String, dynamic>.from(g as Map))];
}

class ItemPesanan {
  final String nama;
  final int harga;
  final int jumlah;
  final String? catatan;
  /// Varian terpilih, mis. "Pedas, Telur".
  final String? opsi;
  ItemPesanan.dari(Map<String, dynamic> r)
      : nama = r['nama'] as String,
        harga = (r['harga'] as num?)?.toInt() ?? 0,
        jumlah = (r['jumlah'] as num).toInt(),
        catatan = r['catatan'] as String?,
        opsi = r['opsi'] as String?;
}

class Pesanan {
  final String id;
  final String status; // status order
  final String? statusMerchant; // baru | diproses | siap | ditolak
  final DateTime dibuat;
  final DateTime? selesai;
  final int totalMakanan;
  final String? catatan;
  final String? alamatTujuan;
  final String? alasanMerchant;
  final String? kodeAmbil;
  final int? estimasiMenit;
  final DateTime? diprosesAt, siapAt, diambilAt;
  final DateTime? batasJawab;
  /// antar | ambil (pelanggan ambil sendiri di toko)
  final String metode;
  final bool alatMakan;
  final String? jikaHabis;
  final String? pelangganHp;
  final String pelangganNama;
  final String? pelangganFoto;
  final String? mitraNama;
  final String? mitraHp;
  final String? mitraPlat;
  final String? mitraMerk, mitraWarna, mitraFoto;
  final double? mitraRating;
  final int? mitraJumlahOrder;
  final LatLng? mitraLokasi;
  final List<ItemPesanan> items;

  static DateTime? _tgl(dynamic v) => v == null ? null : DateTime.parse(v as String).toLocal();

  Pesanan.dari(Map<String, dynamic> r)
      : id = r['order_id'] as String,
        status = r['status'] as String,
        statusMerchant = r['status_merchant'] as String?,
        dibuat = DateTime.parse(r['dibuat_at'] as String).toLocal(),
        selesai = _tgl(r['selesai_at']),
        totalMakanan = (r['total_makanan'] as num?)?.toInt() ?? 0,
        catatan = r['catatan'] as String?,
        alamatTujuan = r['alamat_tujuan'] as String?,
        alasanMerchant = r['alasan_merchant'] as String?,
        kodeAmbil = r['kode_ambil'] as String?,
        estimasiMenit = (r['estimasi_menit'] as num?)?.toInt(),
        diprosesAt = _tgl(r['diproses_at']),
        siapAt = _tgl(r['siap_at']),
        diambilAt = _tgl(r['diambil_at']),
        batasJawab = _tgl(r['batas_jawab']),
        metode = (r['metode'] as String?) ?? 'antar',
        alatMakan = (r['alat_makan'] as bool?) ?? false,
        jikaHabis = r['jika_habis'] as String?,
        pelangganHp = r['pelanggan_hp'] as String?,
        pelangganNama = (r['pelanggan_nama'] as String?) ?? 'Pelanggan',
        pelangganFoto = r['pelanggan_foto'] as String?,
        mitraNama = r['mitra_nama'] as String?,
        mitraHp = r['mitra_hp'] as String?,
        mitraPlat = r['mitra_plat'] as String?,
        mitraMerk = r['mitra_merk'] as String?,
        mitraWarna = r['mitra_warna'] as String?,
        mitraFoto = r['mitra_foto'] as String?,
        mitraRating = (r['mitra_rating'] as num?)?.toDouble(),
        mitraJumlahOrder = (r['mitra_jumlah_order'] as num?)?.toInt(),
        mitraLokasi = r['mitra_lat'] == null
            ? null
            : LatLng((r['mitra_lat'] as num).toDouble(), (r['mitra_lng'] as num).toDouble()),
        items = [for (final i in (r['items'] as List? ?? [])) ItemPesanan.dari(i as Map<String, dynamic>)];

  bool get aktif => status != 'selesai' && status != 'batal';
  bool get ambilSendiri => metode == 'ambil';
  bool get baru => aktif && statusMerchant == 'baru';
  /// Makanan sudah berpindah ke kurir.
  bool get diambil => status == 'dijemput' || status == 'dalam_perjalanan' || status == 'selesai';
  /// Pesanan yang benar-benar terjual (ambil sendiri: selesai saat diambil).
  bool get terjual => diambil;
  int get jumlahItem => items.fold(0, (s, i) => s + i.jumlah);
  String get kode => kodePesanan(id);
}

class Ulasan {
  final String orderId;
  final String nama;
  final int nilai;
  final String? komentar;
  final String? balasan;
  final String? item;
  final DateTime dibuat;
  Ulasan.dari(Map<String, dynamic> r)
      : orderId = r['order_id'] as String,
        nama = (r['nama'] as String?) ?? 'Pelanggan',
        nilai = (r['nilai'] as num).toInt(),
        komentar = r['komentar'] as String?,
        balasan = r['balasan'] as String?,
        item = r['item'] as String?,
        dibuat = DateTime.parse(r['dibuat_at'] as String).toLocal();
}

/// Nomor pesanan pendek untuk tampilan, mis. "JSN-F9210".
String kodePesanan(String id) => 'JSN-${id.replaceAll('-', '').substring(0, 5).toUpperCase()}';

/// Komisi aplikasi per pesanan makanan. Saat ini Rp0 (gratis selama masa uji coba).
int komisiAplikasi(int totalMakanan) => 0;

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
      await GoogleSignIn.instance.signOut();
    } catch (_) {}
    await supabase.auth.signOut();
  }

  /// Foto profil pemilik ke bucket publik "foto-profil/<uid>/".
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

  static Future<Map<String, dynamic>?> profilSaya() =>
      supabase.from('profiles').select('nama, no_hp, foto_url').eq('id', uid).maybeSingle();

  // ---------- Toko ----------
  static const _kolomToko =
      'id, nama, kategori, deskripsi, no_hp, alamat, foto, jam_buka, buka, status_verifikasi, alasan_tolak, lokasi, '
      'foto_izin, foto_pemilik, foto_ktp, foto_tempat, jenis_masakan, diskon_persen, promo_teks, bisa_ambil';

  static Future<Toko?> tokoSaya() async {
    final r = await supabase.from('merchant').select(_kolomToko).eq('pemilik_id', uid).maybeSingle();
    if (r == null) return null;
    final m = Map<String, dynamic>.from(r);
    final p = _bacaTitik(m['lokasi']);
    m['lat'] = p?.latitude;
    m['lng'] = p?.longitude;
    return Toko.dari(m);
  }

  static Future<void> simpanToko({
    String? id,
    required String nama,
    required String kategori,
    String? deskripsi,
    required String noHp,
    required String alamat,
    required LatLng lokasi,
    String? foto,
    String? jamBuka,
    required Map<String, String> dokumen,
    bool ajukanUlang = false,
  }) async {
    final data = {
      'nama': nama,
      'kategori': kategori,
      'deskripsi': deskripsi,
      'no_hp': noHp,
      'alamat': alamat,
      'lokasi': keGeo(lokasi),
      'foto': foto,
      'jam_buka': jamBuka,
      for (final e in dokumen.entries) 'foto_${e.key}': e.value,
    };
    // Bila toko ternyata sudah tersimpan (mis. tombol Kirim ditekan lagi setelah sinyal putus),
    // perbarui saja — jangan membuat toko kedua (akan ditolak database: satu pemilik satu toko).
    id ??= (await supabase.from('merchant').select('id').eq('pemilik_id', uid).maybeSingle())?['id'] as String?;
    if (id == null) {
      await supabase.from('merchant').insert({...data, 'pemilik_id': uid});
    } else {
      await supabase.from('merchant').update(data).eq('id', id);
    }
    if (ajukanUlang) await supabase.rpc('ajukan_ulang_merchant');
  }

  static Future<void> setBuka(String tokoId, bool buka) =>
      supabase.from('merchant').update({'buka': buka}).eq('id', tokoId);

  /// Foto toko / menu ke bucket publik "merchant" di folder milik sendiri. Mengembalikan URL publik.
  static Future<String> unggahFoto(String jenis, Uint8List bytes) async {
    final path = '$uid/$jenis-${DateTime.now().millisecondsSinceEpoch}.jpg';
    await supabase.storage.from('merchant').uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(contentType: 'image/jpeg'), // tanpa upsert: nama file selalu baru
        );
    return supabase.storage.from('merchant').getPublicUrl(path);
  }

  /// Dokumen usaha ke bucket privat. Mengembalikan path-nya.
  static Future<String> unggahDokumen(String jenis, Uint8List bytes) async {
    final path = '$uid/$jenis-${DateTime.now().millisecondsSinceEpoch}.jpg';
    await supabase.storage.from('dokumen-usaha').uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(contentType: 'image/jpeg'), // tanpa upsert: nama file selalu baru
        );
    return path;
  }

  /// Link sementara (10 menit) untuk melihat dokumen sendiri.
  static Future<String> linkDokumen(String path) =>
      supabase.storage.from('dokumen-usaha').createSignedUrl(path, 600);

  // ---------- Menu ----------
  static Future<List<Menu>> daftarMenu(String tokoId) async {
    final rows = await supabase
        .from('menu')
        .select()
        .eq('merchant_id', tokoId)
        .order('kategori', nullsFirst: true)
        .order('urutan')
        .order('id');
    return [for (final r in rows) Menu.dari(r)];
  }

  static Future<void> simpanMenu({
    int? id,
    required String tokoId,
    required String nama,
    String? deskripsi,
    required int harga,
    String? kategori,
    String? foto,
    bool tersedia = true,
    int? stok,
    int? hargaCoret,
    bool rekomendasi = false,
    List<GrupOpsi> opsi = const [],
  }) async {
    final data = {
      'harga_coret': hargaCoret,
      'rekomendasi': rekomendasi,
      'opsi': [for (final g in opsi) g.keJson()],
      'nama': nama,
      'deskripsi': deskripsi,
      'harga': harga,
      'kategori': kategori,
      'foto': foto,
      'tersedia': tersedia,
      'stok': stok,
    };
    if (id == null) {
      await supabase.from('menu').insert({...data, 'merchant_id': tokoId});
    } else {
      await supabase.from('menu').update(data).eq('id', id);
    }
  }

  static Future<void> simpanPromo(
    String tokoId, {
    required int diskonPersen,
    String? promoTeks,
    required List<String> jenis,
    required bool bisaAmbil,
  }) =>
      supabase.from('merchant').update({
        'diskon_persen': diskonPersen,
        'promo_teks': (promoTeks ?? '').trim().isEmpty ? null : promoTeks!.trim(),
        'jenis_masakan': jenis,
        'bisa_ambil': bisaAmbil,
      }).eq('id', tokoId);

  /// Pelanggan ambil sendiri: serahkan pesanan (kode dari pelanggan, boleh kosong).
  static Future<void> serahkanPelanggan(String orderId, String? kode) =>
      supabase.rpc('merchant_serahkan_pelanggan', params: {'p_order': orderId, 'p_kode': kode});

  static Future<List<Ulasan>> ulasan(String tokoId) async {
    final rows = await supabase.rpc('ulasan_toko_list', params: {'p_merchant': tokoId, 'p_batas': 100}) as List;
    return [for (final r in rows) Ulasan.dari(Map<String, dynamic>.from(r as Map))];
  }

  static Future<({double? rata, int jumlah, List<int> per})> ratingToko(String tokoId) async {
    final rows = await supabase.rpc('rating_toko', params: {'p_merchant': tokoId}) as List;
    final r = rows.isEmpty ? <String, dynamic>{} : Map<String, dynamic>.from(rows.first as Map);
    int n(String k) => (r[k] as num?)?.toInt() ?? 0;
    return (
      rata: (r['rata'] as num?)?.toDouble(),
      jumlah: n('jumlah'),
      per: [n('bintang1'), n('bintang2'), n('bintang3'), n('bintang4'), n('bintang5')],
    );
  }

  static Future<void> balasUlasan(String orderId, String balasan) =>
      supabase.rpc('balas_ulasan', params: {'p_order': orderId, 'p_balasan': balasan});

  static Future<void> setTersedia(int menuId, bool v) =>
      supabase.from('menu').update({'tersedia': v}).eq('id', menuId);

  static Future<void> hapusMenu(int menuId) => supabase.from('menu').delete().eq('id', menuId);

  // ---------- Pesanan ----------
  static Future<List<Pesanan>> pesanan() async {
    final rows = await supabase.rpc('pesanan_merchant') as List;
    return [for (final r in rows) Pesanan.dari(r as Map<String, dynamic>)];
  }

  static Future<void> proses(String orderId, {int menit = 15}) =>
      supabase.rpc('merchant_proses', params: {'p_order': orderId, 'p_menit': menit});
  static Future<void> serahkan(String orderId) => supabase.rpc('merchant_serahkan', params: {'p_order': orderId});

  /// Pesanan toko pada periode [dari, sampai).
  static Future<List<Pesanan>> riwayat(DateTime dari, DateTime sampai) async {
    final rows = await supabase.rpc('riwayat_merchant', params: {
      'p_dari': dari.toUtc().toIso8601String(),
      'p_sampai': sampai.toUtc().toIso8601String(),
    }) as List;
    return [for (final r in rows) Pesanan.dari(r as Map<String, dynamic>)];
  }

  static Future<void> ubahJamBuka(String tokoId, String jam) =>
      supabase.from('merchant').update({'jam_buka': jam.trim().isEmpty ? null : jam.trim()}).eq('id', tokoId);
  static Future<void> siap(String orderId) => supabase.rpc('merchant_siap', params: {'p_order': orderId});
  static Future<void> tolak(String orderId, String alasan) =>
      supabase.rpc('merchant_tolak', params: {'p_order': orderId, 'p_alasan': alasan});

  /// Dengarkan perubahan pesanan toko (realtime).
  static RealtimeChannel dengarkan(String tokoId, void Function() onUbah) {
    return supabase
        .channel('pesanan-$tokoId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'orders',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'merchant_id', value: tokoId),
          callback: (_) => onUbah(),
        )
        .subscribe();
  }
}

/// Membaca kolom geography(point): hex EWKB, teks "POINT(x y)", atau GeoJSON.
LatLng? _bacaTitik(dynamic v) {
  if (v == null) return null;
  if (v is Map && v['coordinates'] is List) {
    final c = v['coordinates'] as List;
    return LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble());
  }
  if (v is! String || v.isEmpty) return null;
  final teks = RegExp(r'POINT\s*\(\s*([-\d.eE]+)\s+([-\d.eE]+)\s*\)').firstMatch(v);
  if (teks != null) return LatLng(double.parse(teks.group(2)!), double.parse(teks.group(1)!));
  try {
    final bytes = Uint8List(v.length ~/ 2);
    for (var i = 0; i < bytes.length; i++) {
      bytes[i] = int.parse(v.substring(i * 2, i * 2 + 2), radix: 16);
    }
    final bd = ByteData.sublistView(bytes);
    final urutan = bytes[0] == 1 ? Endian.little : Endian.big;
    final jenis = bd.getUint32(1, urutan);
    var o = 5;
    if (jenis & 0x20000000 != 0) o += 4;
    return LatLng(bd.getFloat64(o + 8, urutan), bd.getFloat64(o, urutan));
  } catch (_) {
    return null;
  }
}
