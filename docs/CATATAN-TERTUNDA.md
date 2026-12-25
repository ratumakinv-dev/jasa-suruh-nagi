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

## Lainnya
- [ ] Lengkapi kolom [..] di dokumen Syarat & Ketentuan dan Kebijakan Privasi, minta ahli hukum meninjau, lalu terbitkan di halaman web publik.
- [x] Fitur hapus akun dari aplikasi + halaman web https://jasa-suruh-nagi.vercel.app/hapus-akun (wajib Google Play).
- [ ] Matikan **Confirm email** (Authentication → Sign In / Providers → Email) agar akun baru langsung bisa login.
- [ ] Beli domain (.my.id / .id) sebelum ditawarkan ke Pemda.
- [ ] Tetapkan tarif final, rekrut mitra awal, siapkan Syarat & Ketentuan dan Kebijakan Privasi.
