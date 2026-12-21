# Dashboard Admin — Jasa Suruh Nagi (Next.js)

## Isi (Tahap 1)

| Halaman | Fungsi |
|---|---|
| **Order** | Order masuk otomatis (realtime) + bunyi & angka di judul tab saat ada order baru. Tab Aktif / Menunggu / Selesai / Batal / Semua. Tiap order: pelanggan, titik jemput & tujuan (link Google Maps), catatan, tarif. **Tugaskan mitra**, **WA mitra** (pesan berisi detail order + link peta), **WA pelanggan**, ubah status. |
| **Mitra** | Tambah mitra (nama, HP, kendaraan, plat), atur verifikasi, Aktif/Istirahat, WA. |
| **Tarif** | Ubah tarif dasar / per km / minimum tiap layanan, dengan contoh tarif 2 km & 5 km. |

Hanya akun dengan `peran = 'admin'` yang bisa masuk.

## Persiapan

1. Jalankan `supabase/migrations/0004_view_admin.sql` di Supabase SQL Editor.
2. Salin `.env.example` menjadi `.env.local`, isi:
   - `NEXT_PUBLIC_SUPABASE_URL` dan `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY` (sama dengan aplikasi HP)
   - `SUPABASE_SECRET_KEY` — Supabase → Project Settings → API Keys → **Secret key**.
     Dipakai **hanya di server** untuk membuat akun mitra. Jangan diberi awalan `NEXT_PUBLIC_`.

## Menjalankan di laptop

```powershell
cd "D:\JASA SURUH NAGI\admin_web"
npm install
npm run dev
```
Buka http://localhost:3000 lalu masuk dengan email & password admin.

## Online gratis (Vercel)

1. https://vercel.com → login dengan GitHub → **Add New → Project** → pilih repo `jasa-suruh-nagi`.
2. **Root Directory**: `admin_web`.
3. **Environment Variables**: isi 3 variabel di atas.
4. **Deploy**. Alamatnya seperti `https://jasa-suruh-nagi.vercel.app`.

Setiap `git push` ke `main` akan memperbarui dashboard otomatis.

## Alur kerja Tahap 1

1. Order baru muncul di tab **Menunggu** (ada bunyi).
2. Pilih mitra → **Tugaskan** (status otomatis menjadi *Diterima mitra*).
3. **WA mitra** → pesan order terkirim lengkap dengan link peta & nomor pelanggan.
4. Ubah status sesuai kabar dari mitra: *Dijemput → Dalam perjalanan → Selesai*.
   Pelanggan melihat perubahan status langsung di aplikasinya.
