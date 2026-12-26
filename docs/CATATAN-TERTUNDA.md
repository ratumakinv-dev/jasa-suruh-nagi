# Catatan: pekerjaan yang belum dilengkapi

Daftar hal yang sengaja ditunda. Centang jika sudah selesai.

## Email (SMTP) — BELUM
- [ ] Pasang SMTP sendiri di Supabase (Authentication → Emails → SMTP Settings).
  - Sementara (belum punya domain): Gmail khusus aplikasi + Sandi Aplikasi
    (host `smtp.gmail.com`, port `587`, username = alamat Gmail, password = Sandi Aplikasi 16 huruf).
  - Nanti (setelah punya domain, mis. `jasasuruhnagi.my.id`): Brevo atau layanan lain dengan email `noreply@domain`.
- [ ] Template **Reset Password** memakai `{{ .Token }}` (aplikasi meminta kode, bukan link).
- [ ] Naikkan Rate Limits email.
- [ ] Uji menu **Lupa password** di aplikasi.

Akibat selama belum dipasang: menu **Lupa password** tidak mengirim email ke pengguna umum
(SMTP bawaan Supabase hanya mengirim ke anggota tim, maks. 2 email/jam).

## Sewa Motor & Sewa Mobil — RENCANA (belum dikerjakan)

Menu "Sewa Kendaraan" sudah tampil di beranda Pelanggan sebagai **Segera hadir** (belum memanggil server).
Rencana pengembangan:
- Mitra bisa mendaftar sebagai penyedia **sewa motor** / **sewa mobil** (terpisah dari antar-jemput):
  data unit, foto, STNK, harga harian/mingguan, lepas kunci / dengan sopir, jaminan.
- Pelanggan memilih unit, tanggal mulai–selesai, lalu mengajukan sewa; mitra menyetujui.
- Verifikasi admin untuk unit sewa, riwayat & rating sewa.
- Perlu tabel baru (mis. `unit_sewa`, `pesanan_sewa`) — dibuat saat fitur ini mulai dikerjakan.

## Lainnya
- [ ] Lengkapi kolom [..] di dokumen Syarat & Ketentuan dan Kebijakan Privasi, minta ahli hukum meninjau, lalu terbitkan di halaman web publik.
- [x] Fitur hapus akun dari aplikasi + halaman web https://jasa-suruh-nagi.vercel.app/hapus-akun (wajib Google Play).
- [ ] Matikan **Confirm email** (Authentication → Sign In / Providers → Email) agar akun baru langsung bisa login.
- [ ] Beli domain (.my.id / .id) sebelum ditawarkan ke Pemda.
- [ ] Tetapkan tarif final, rekrut mitra awal, siapkan Syarat & Ketentuan dan Kebijakan Privasi.

## Google Maps — ditunda (billing belum aktif)
- Proyek Google Cloud `jasa-suruh-nagi` butuh deposit sekali Rp500.000 sebelum billing aktif. Ditunda dulu.
- Selama ditunda: kosongkan `GOOGLE_MAPS_KEY` di `app_pelanggan/config.json`. Aplikasi otomatis memakai peta gratis:
  OpenStreetMap (peta), OSRM (rute & tarif), Nominatim (cari lokasi). Tidak ada biaya.
- Kunci API & kuota harian (Geocoding 300, Routes 100, Places 100) sudah disiapkan dan tetap aman walau tidak dipakai.
- Untuk mengaktifkan nanti: bayar deposit di Billing → isi `GOOGLE_MAPS_KEY` + `MAPS_API_KEY` → `flutter run` ulang.
