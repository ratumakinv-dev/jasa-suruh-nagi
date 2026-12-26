# Google Maps di alur pemesanan (hemat kuota)

Berlaku untuk **app_pelanggan → PesanPage** (1. Jemput, 2. Tujuan, 3. Konfirmasi) dan halaman **Cari lokasi**.
Halaman lacak pesanan, Makanan, Mitra & Merchant tetap memakai peta OpenStreetMap (gratis).

## Apa yang dipanggil, kapan

| API | SKU | Kapan dipanggil | Penghemat |
|---|---|---|---|
| Maps SDK for Android (`google_maps_flutter`) | gratis | selalu (peta interaktif) | tanpa lalu lintas / gaya berat; konfirmasi memakai *lite mode* |
| Geocoding (koordinat → alamat) | berbayar | peta **diam ≥ 1 detik** di langkah 1–2, atau saat tombol "Pakai titik…" bila belum ada | cache memori, koordinat dibulatkan 4 desimal (±11 m); permintaan ganda yang sedang berjalan digabung; **tidak** di `onCameraMove` |
| Routes API `computeRoutes` | Essentials (`TRAFFIC_UNAWARE`, field mask jarak/durasi/polyline) | **sekali** saat masuk langkah 3 | disimpan per pasangan titik; kembali ke langkah 2 lalu maju lagi tanpa mengubah titik → tanpa request |
| Places Autocomplete (New) + Place Details (`id,location`) | berbayar per sesi | ketik ≥ 3 huruf, debounce 700 ms | `sessionToken` UUID v4 sama sampai tempat dipilih, lalu direset; hasil per kata dicache |
| Mitra terdekat | — (Supabase/PostGIS) | peta diam, hanya bila pindah > 300 m (`Geolocator.distanceBetween`) | tanpa API Google |

Proteksi galat (`lib/services/google_peta.dart`):
- coba ulang **maksimal 1x**, hanya untuk galat jaringan / HTTP 5xx;
- HTTP 429, `OVER_QUERY_LIMIT`, `RESOURCE_EXHAUSTED`, `REQUEST_DENIED` → **jeda 10 menit** (tidak ada request ke Google),
  pengguna melihat satu pesan ramah, aplikasi memakai cadangan gratis (OSRM untuk rute, OpenStreetMap untuk pencarian);
- tidak ada pemanggilan API di dalam `build()` — `build()` hanya membaca cache (`GooglePeta.alamatTersimpan`) dan state.

## Pengaturan (sekali)

1. **Google Cloud Console** → proyek Firebase yang sama (`jasa-suruh-nagi-e1d9a`) atau proyek baru → aktifkan
   *Maps SDK for Android*, *Geocoding API*, *Routes API*, *Places API (New)*. Hubungkan akun penagihan.
2. Buat **dua kunci API** (jangan satu kunci untuk semua):
   - **Kunci peta** → Application restriction: *Android apps* (paket `id.jasasuruhnagi.app_pelanggan` + SHA-1),
     API restriction: hanya *Maps SDK for Android*.
   - **Kunci layanan** → API restriction: hanya *Geocoding API, Routes API, Places API (New)*.
     Aplikasi mengirim header `X-Android-Package` / `X-Android-Cert`.
3. Isi kunci (JANGAN commit, JANGAN kirim di chat):
   - `app_pelanggan/android/local.properties` → `MAPS_API_KEY=<kunci peta>`
   - `app_pelanggan/config.json` → `"GOOGLE_MAPS_KEY": "<kunci layanan>"`, `"ANDROID_CERT_SHA1": "<SHA-1>"`
     (SHA-1 debug: `cd android && ./gradlew signingReport`)
4. **Pasang batas harian** (inilah rem utama agar tidak ada lonjakan tagihan):
   Console → *APIs & Services* → pilih API → *Quotas & System Limits* → ubah "requests per day", contoh:
   Geocoding 300/hari, Routes (Compute Routes) 300/hari, Places Autocomplete 300/hari, Place Details 300/hari
   (≈ 9.000/bulan per SKU). Tambahkan juga *Budget alert* — catatan: budget alert hanya memberi tahu, tidak menghentikan.

Tanpa `GOOGLE_MAPS_KEY` aplikasi tetap jalan: rute OSRM, pencarian OpenStreetMap, tanpa alamat otomatis.
Tanpa `MAPS_API_KEY` peta Google tampil abu-abu.

## Catatan keamanan

Google menganjurkan panggilan Geocoding / Routes / Places dari HP **lewat server perantara (proxy)**, karena kunci
di dalam APK bisa diambil orang. Kode ini memakai cara cadangan (kunci terpisah + header identitas Android + batas
harian). Langkah berikutnya yang disarankan: Edge Function Supabase `peta-google` yang menyimpan kunci di server,
mewajibkan login, memberi cache bersama untuk semua pengguna, dan membatasi permintaan per pengguna.
