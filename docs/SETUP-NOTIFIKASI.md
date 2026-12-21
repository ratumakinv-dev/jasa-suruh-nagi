# Panduan Notifikasi Push — Jasa Suruh Nagi

Hasil akhirnya:
- **Mitra**: HP berbunyi "Order baru: Ojek · Rp11.000 — Jemput 280 m dari Anda" walaupun aplikasi tertutup.
- **Pelanggan**: "Mitra menuju lokasi Anda", "Mitra sudah sampai", "Pesanan selesai". Notifikasi bisa diketuk untuk langsung membuka status pesanan.
- **Mitra** juga diberi tahu kalau order ditugaskan admin atau dibatalkan pelanggan.

Alurnya: trigger database → `pg_net` → Edge Function `kirim-notif` → Firebase Cloud Messaging → HP. Semuanya gratis.

Waktu: sekitar 30 menit.

---

## 1. Buat proyek Firebase

1. Buka https://console.firebase.google.com → **Create a project**.
2. Nama proyek: `jasa-suruh-nagi`. Google Analytics boleh **dimatikan**.
3. Catat **Project ID**, ada di bawah nama proyek (misalnya `jasa-suruh-nagi-ab12c`).

## 2. Hubungkan kedua aplikasi (FlutterFire CLI)

Sekali saja di laptop:
```powershell
npm install -g firebase-tools
firebase login
dart pub global activate flutterfire_cli
```
Kalau perintah `flutterfire` tidak dikenali, tambahkan `%LOCALAPPDATA%\Pub\Cache\bin` ke PATH, lalu tutup dan buka lagi terminal.

Jalankan untuk **tiap aplikasi** (ganti `<project-id>`):
```powershell
cd "D:\JASA SURUH NAGI\app_pelanggan"
flutter pub add firebase_core firebase_messaging
flutterfire configure --project=<project-id> --platforms=android --yes

cd "D:\JASA SURUH NAGI\app_mitra"
flutter pub add firebase_core firebase_messaging
flutterfire configure --project=<project-id> --platforms=android --yes
```
Perintah ini membuat `lib/firebase_options.dart` dan `android/app/google-services.json`, lalu mengatur Gradle. Kedua file itu **tidak** ikut ke GitHub.

## 3. Kunci service account → Supabase

1. Di Firebase, buka ⚙️ **Project settings → Service accounts → Generate new private key**. File JSON akan terunduh.
   **File ini rahasia**: jangan kirim lewat chat dan jangan taruh di folder proyek.
2. Buat teks rahasia acak untuk `NOTIF_SECRET`:
   ```powershell
   -join ((48..57)+(65..90)+(97..122) | Get-Random -Count 40 | ForEach-Object {[char]$_})
   ```
3. Di Supabase, buka **Edge Functions → Secrets → Add new secret**:
   - `FCM_SERVICE_ACCOUNT` → tempel **seluruh isi** file JSON tadi
   - `NOTIF_SECRET` → teks acak dari langkah 2

## 4. Pasang Edge Function

1. Di Supabase, buka **Edge Functions → Deploy a new function → Via Editor**.
2. Nama: `kirim-notif`.
3. Hapus contoh kodenya, tempel isi `supabase/functions/kirim-notif/index.ts`, lalu **Deploy**.
4. Buka **Details / Settings** fungsi itu dan **matikan "Verify JWT"** (Enforce JWT verification). Keamanannya sudah memakai `NOTIF_SECRET`.
5. Catat URL fungsinya: `https://<project-ref>.supabase.co/functions/v1/kirim-notif`

## 5. Database

1. Di **SQL Editor**, jalankan isi `supabase/migrations/0007_notifikasi_push.sql`.
2. Lalu jalankan ini, setelah mengganti URL dan teks rahasianya:
   ```sql
   insert into app_rahasia values ('notif_url', 'https://<project-ref>.supabase.co/functions/v1/kirim-notif')
     on conflict (kunci) do update set nilai = excluded.nilai;
   insert into app_rahasia values ('notif_secret', '<teks-acak-yang-sama-dengan-NOTIF_SECRET>')
     on conflict (kunci) do update set nilai = excluded.nilai;
   ```

## 6. Jalankan ulang aplikasi

```powershell
flutter run -d <id-hp> --dart-define-from-file=config.json
```
Saat muncul pertanyaan **"Izinkan notifikasi?"**, pilih **Izinkan**. Setelah login, token HP otomatis tersimpan di tabel `device_tokens`.

## 7. Uji

1. HP mitra: geser **Aktif**, lalu **tutup aplikasinya** (tekan tombol Home).
2. HP pelanggan: pesan order di dekat mitra.
3. HP mitra harus berbunyi. Ketuk notifikasinya, lalu tekan **Terima**.
4. HP pelanggan menerima "Mitra menuju lokasi Anda".

Kalau tidak ada notifikasi, cek di SQL Editor:
```sql
-- token tersimpan?
select app, left(token, 15) as token, updated_at from device_tokens;
-- jawaban Edge Function (200 = berhasil)
select status_code, content, created from net._http_response order by created desc limit 5;
```
- `401 Tidak diizinkan`: `notif_secret` di database berbeda dengan `NOTIF_SECRET` di Edge Function.
- `500 ... Token Google gagal`: isi `FCM_SERVICE_ACCOUNT` belum lengkap atau salah.
- Kolom `hasil` berisi `UNREGISTERED`: aplikasi perlu dibuka lagi supaya tokennya diperbarui.

**HP Xiaomi/Redmi/Oppo/Vivo**: buka Setelan → Aplikasi → JSN Mitra → **Notifikasi: izinkan semua**, **Mulai otomatis: aktif**, **Penghemat baterai: Tanpa batasan**.
