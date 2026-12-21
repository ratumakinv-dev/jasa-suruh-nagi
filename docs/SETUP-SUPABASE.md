# Panduan Setup Supabase — Jasa Suruh Nagi

Waktu: sekitar 20–30 menit. Semua langkah gratis.

## 1. Buat proyek

1. Buka https://supabase.com → **Start your project** → masuk dengan akun GitHub (`ratumakinv-dev`).
2. **New project**:
   - Name: `jasa-suruh-nagi`
   - Database Password: buat password kuat, **simpan sendiri** (jangan kirim ke chat atau taruh di GitHub).
   - Region: **Southeast Asia (Singapore)** — paling dekat dengan Flores.
   - Plan: **Free**.
3. Tunggu 1–2 menit sampai proyek siap.

## 2. Jalankan skema database

1. Menu kiri → **SQL Editor** → **New query**.
2. Buka `supabase/migrations/0001_skema_awal.sql`, salin semua, tempel, klik **Run**.
   Harus muncul "Success. No rows returned".
3. New query lagi → tempel isi `0002_profil_otomatis_dan_wilayah.sql` → **Run**.
4. Cek di **Table Editor**: ada tabel `profiles`, `mitra`, `layanan` (4 baris), `orders`,
   `order_events`, `ratings`, `wilayah` (19 kecamatan).

> Daftar kecamatan di 0002 perlu dicocokkan dengan data resmi BPS/Pemda.
> Tarif di tabel `layanan` masih contoh — ubah langsung di Table Editor.

## 3. Login pengguna (gratis dulu)

Login OTP lewat SMS butuh penyedia SMS berbayar (Twilio, Vonage, MessageBird, TextLocal),
jadi untuk uji coba pakai:

- **Google** untuk pelanggan & mitra (hampir semua HP Android punya akun Google).
- **Email + password** untuk admin di dashboard (sudah aktif bawaan).

Nomor HP tetap diminta di layar profil aplikasi (untuk dihubungi mitra), hanya tidak diverifikasi dulu.
Nanti (Tahap 2/3) OTP bisa dikirim lewat WhatsApp dengan **Send SMS Hook** + gateway WhatsApp lokal.

### Aktifkan Google
1. https://console.cloud.google.com → buat project `jasa-suruh-nagi`.
2. **APIs & Services → OAuth consent screen**: tipe External, isi nama aplikasi & email.
3. **Credentials → Create credentials → OAuth client ID**:
   - Tipe **Web application**. Di *Authorized redirect URIs* isi Callback URL
     yang tertera di Supabase (Authentication → Sign In / Providers → Google).
   - Buat juga satu tipe **Android** (nanti, saat aplikasi Flutter dibuat; butuh SHA-1 keystore).
4. Salin **Client ID** dan **Client Secret** Web ke Supabase → Google → **Enable** → Save.

## 4. Ambil kunci untuk aplikasi

**Project Settings → API Keys**:
- **Project URL** dan **Publishable key** → aman dipakai di aplikasi; isi ke `.env` (contoh: `.env.example`).
- **Secret / service_role key** → JANGAN pernah taruh di aplikasi HP atau GitHub.

## 5. Jadikan akun Anda admin

1. Authentication → Users → **Add user** → isi email & password Anda (centang Auto Confirm).
2. SQL Editor, jalankan (ganti email):
   ```sql
   update profiles set peran = 'admin'
   where id = (select id from auth.users where email = 'email-anda@gmail.com');
   ```

## 6. Supaya proyek gratis tidak dijeda

Proyek Free dijeda kalau 7 hari tanpa aktivitas database. Selama pengembangan:
- buka dashboard / jalankan query minimal seminggu sekali;
- ekspor data rutin (Database → Backups tidak tersedia di Free; pakai `supabase db dump`).

Sebelum peluncuran resmi untuk Pemda → upgrade ke **Pro** (tidak dijeda, ada backup harian).

## Checklist

- [ ] Proyek dibuat (region Singapore)
- [ ] 0001 dan 0002 berhasil dijalankan
- [ ] Tarif di tabel `layanan` disesuaikan
- [ ] Google login aktif
- [ ] Project URL + publishable key dicatat di `.env`
- [ ] Akun admin dibuat
