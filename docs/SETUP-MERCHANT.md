# Setup aplikasi JSN Merchant

Aplikasi ketiga untuk toko / warung / restoran. Folder: `app_merchant`
Package Android: `id.jasasuruhnagi.app_merchant`

## 1. Ambil kode & config
```powershell
cd "D:\JASA SURUH NAGI"
git pull
cd app_merchant
copy ..\app_mitra\config.json config.json
```
`config.json` sama dengan aplikasi mitra (Supabase URL, publishable key, Google web client ID, WA admin).

## 2. Daftarkan aplikasi di Firebase (untuk notifikasi pesanan)
```powershell
flutterfire configure --project=jasa-suruh-nagi-e1d9a --platforms=android --android-package-name=id.jasasuruhnagi.app_merchant
```
- Jawab **yes** bila ditanya membuat aplikasi Android baru.
- Perintah ini membuat `lib/firebase_options.dart` dan `android/app/google-services.json`
  (keduanya **tidak** di-commit ke GitHub).

## 3. Login Google untuk aplikasi baru (opsional)
Login email & password langsung bisa dipakai. Untuk **Masuk dengan Google**:
1. Ambil SHA-1 laptop: `cd android` lalu `.\gradlew signingReport` → salin baris `SHA1` (variant `debug`).
2. Buka **Google Cloud Console → APIs & Services → Credentials → Create credentials → OAuth client ID**.
3. Tipe **Android**, package `id.jasasuruhnagi.app_merchant`, tempel SHA-1, simpan.
   (Web client ID di `config.json` tetap sama.)

## 4. Jalankan
```powershell
flutter pub get
flutter run --dart-define-from-file=config.json
```
Atau buka folder `app_merchant` di VS Code lalu tekan F5 (pakai `launch.json` yang sama seperti aplikasi lain).

## 5. Alur uji coba
1. **JSN Merchant**: daftar akun → isi data toko (foto, nama, jenis, jam buka) → lokasi di peta → kirim.
2. **Dashboard** → menu **Merchant** → **Periksa** → **Setujui**.
3. **JSN Merchant**: tab **Menu** → tambah menu (foto, nama, harga) → tab **Pesanan** → nyalakan **Toko buka**.
4. **Aplikasi pelanggan** (akun lain): **Makanan** → pilih toko → tambah menu → **Lanjut** → pilih titik antar → **Pesan sekarang**.
5. **JSN Merchant**: pesanan baru berbunyi → **Terima & siapkan** → (mitra terdekat mendapat tawaran) → **Makanan siap diambil**.
6. **JSN Mitra**: terima tawaran → ke toko → bayar makanan ke toko → **Makanan sudah diambil** → antar → **Selesai** (terima tunai ongkir + makanan).

## Catatan
- Ikon aplikasi sementara sama dengan JSN Mitra. Ganti nanti dengan ikon toko.
- Pembayaran makanan saat ini **ditalangi mitra** (mitra bayar ke toko, pelanggan bayar ke mitra).
  Bisa diganti QRIS di tahap berikutnya.
