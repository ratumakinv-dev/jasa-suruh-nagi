# Aplikasi Pelanggan — Jasa Suruh Nagi (Flutter, Android)

## Isi (Tahap 1)

| Layar | Fungsi |
|---|---|
| Login | Masuk dengan Google |
| Profil | Wajib isi nomor HP/WhatsApp saat pertama masuk |
| Beranda | 4 layanan: Ojek, Antar Barang, Titip Beli, Suruh Bebas |
| Pesan | 1) geser peta ke titik jemput → 2) ke tujuan → 3) catatan + perkiraan tarif → Pesan |
| Status | Status pesanan langsung (realtime), batal, WhatsApp admin |
| Riwayat | 30 pesanan terakhir |

Peta memakai OpenStreetMap (gratis, tanpa API key). Tarif dihitung oleh fungsi
`hitung_tarif` di Supabase.

## Cara menjalankan pertama kali

```powershell
cd "D:\JASA SURUH NAGI\app_pelanggan"
powershell -ExecutionPolicy Bypass -File .\setup.ps1
```

Lalu isi `config.json` (TIDAK ikut ke GitHub):

| Kunci | Diambil dari |
|---|---|
| `SUPABASE_URL` | Supabase → Project Settings → API Keys → Project URL |
| `SUPABASE_PUBLISHABLE_KEY` | Supabase → Project Settings → API Keys → Publishable key |
| `GOOGLE_WEB_CLIENT_ID` | Google Cloud → Credentials → OAuth client **Web application** → Client ID |
| `WA_ADMIN` | Nomor WhatsApp admin, format `62812...` (boleh dikosongkan) |

Sambungkan HP Android (USB debugging aktif) atau buka emulator, lalu:

```powershell
flutter run --dart-define-from-file=config.json
```

## Agar login Google jalan di Android

1. Ambil SHA-1 kunci debug:
   ```powershell
   cd android
   .\gradlew signingReport
   ```
   Salin baris `SHA1` pada varian `debug`.
2. Google Cloud → Credentials → **Create OAuth client ID** → tipe **Android**:
   - Package name: `id.jasasuruhnagi.app_pelanggan`
   - SHA-1: hasil langkah 1
3. Di Supabase → Authentication → Sign In / Providers → Google, isi **Client IDs**
   dengan Web client ID (boleh ditambah Android client ID, dipisah koma, Web di depan).

Saat rilis ke Play Store, tambahkan juga SHA-1 kunci rilis.

## Catatan

- Server peta `tile.openstreetmap.org` cocok untuk uji coba. Kalau pengguna sudah banyak,
  pindah ke penyedia tile lain atau Google Maps.
- Bila ada error saat build karena perubahan API paket terbaru, kirim pesan error-nya
  untuk diperbaiki.
