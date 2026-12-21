# Aplikasi Mitra — Jasa Suruh Nagi (Flutter, Android)

## Isi (Tahap 2)

| Layar | Fungsi |
|---|---|
| Login | Masuk dengan Google |
| Daftar | Nama, HP/WA, kendaraan, plat → status *Menunggu verifikasi* sampai disetujui admin |
| Beranda | Tombol **Aktif / Istirahat**. Saat Aktif, lokasi dikirim tiap ±10 detik (tetap jalan di latar belakang, ada notifikasi tetap) |
| Tawaran order | Muncul otomatis + bunyi. Tarif, jarak ke titik jemput, patokan, catatan, hitung mundur 30 detik. **Terima / Tolak** |
| Order berjalan | Navigasi Google Maps ke jemput/tujuan, telepon/WA pelanggan, tombol status: *Jemput → Antar → Selesai*, **Lepas order** |
| Riwayat | 50 order terakhir + total, pendapatan hari ini di beranda |

## Cara menjalankan pertama kali

1. Jalankan `supabase/migrations/0005_tawaran_otomatis.sql` di Supabase SQL Editor (sekali).
2. Siapkan aplikasi:
   ```powershell
   cd "D:\JASA SURUH NAGI\app_mitra"
   powershell -ExecutionPolicy Bypass -File .\setup.ps1
   ```
   `config.json` otomatis disalin dari `app_pelanggan` (isinya sama).
3. **Google Cloud → Credentials → Create OAuth client ID → Android**:
   - Package name: `id.jasasuruhnagi.app_mitra`
   - SHA-1: sama dengan yang dipakai untuk aplikasi pelanggan (kunci debug laptop ini)
4. Jalankan:
   ```powershell
   flutter run -d <id-hp> --dart-define-from-file=config.json
   ```

## Uji coba alur lengkap (butuh 2 HP, atau 1 HP + emulator)

1. HP A: aplikasi **Mitra** → login dengan Gmail X → Daftar.
2. Dashboard admin → **Mitra** → ubah verifikasi menjadi **Disetujui**.
3. HP A: **Periksa lagi** → geser **Aktif** → izinkan lokasi (pilih "Saat aplikasi digunakan").
4. HP B: aplikasi **Pelanggan** → login dengan Gmail Y (berbeda) → pesan Ojek di dekat HP A.
5. HP A berbunyi → **Terima** → pelanggan di HP B melihat nama, plat & posisi mitra.
6. HP A: *Sudah sampai / Jemput* → *Mulai antar* → *Selesai*.

Satu akun Google tidak bisa menjadi pelanggan sekaligus mitra untuk order yang sama.

## Catatan

- HP Xiaomi/Redmi/Oppo/Vivo sering mematikan aplikasi di latar belakang. Untuk mitra:
  Setelan → Aplikasi → JSN Mitra → **Penghemat baterai: Tanpa batasan**, dan izinkan **Mulai otomatis**.
- Order masuk saat aplikasi **tertutup penuh** belum berbunyi. Itu bagian berikutnya
  (notifikasi push Firebase Cloud Messaging).
