# PRD — Jasa Suruh Nagi

21 Desember 2026 · Status: Draf v0.1
Versi online (bisa diedit & dikomentari): https://claude.ai/artifact/NnPQiv1JE23VS7KFGJMHEK

## 1. Ringkasan

Jasa Suruh Nagi adalah aplikasi jasa ojek, antar barang, titip beli, dan "suruh" serba bisa untuk Kabupaten Flores Timur, yang sampai sekarang belum dilayani Grab atau Gojek. Aplikasi dibangun dengan layanan gratis lebih dulu, diuji coba di Larantuka kota, lalu ditawarkan ke Pemerintah Daerah sebagai layanan langganan berbayar (database, hosting, peta, dukungan).

## 2. Latar belakang dan masalah

- Warga Flores Timur belum punya aplikasi untuk memesan ojek atau jasa antar; pesanan masih lewat telepon atau WhatsApp ke tukang ojek kenalan.
- Tukang ojek dan pemuda setempat tidak punya saluran tetap untuk mendapat order.
- UMKM (warung, toko, rumah makan) belum punya layanan antar.
- Wilayahnya kepulauan (Flores daratan, Adonara, Solor), sinyal tidak merata, dan banyak alamat desa belum terdaftar di peta.

## 3. Tujuan dan indikator keberhasilan

| Tujuan | Indikator (diisi setelah uji coba) |
|---|---|
| Warga bisa memesan jasa dalam kurang dari 1 menit | Waktu rata-rata dari buka aplikasi sampai pesanan terkirim |
| Mitra mendapat penghasilan tambahan | Jumlah mitra aktif per minggu, order per mitra |
| Pesanan cepat dilayani | Waktu sampai pesanan diterima mitra |
| Siap ditawarkan ke Pemda | Laporan order per kecamatan selama masa uji coba |

Target angka ditentukan bersama setelah 1 bulan pertama uji coba.

## 4. Pengguna

- **Pelanggan**: warga umum, termasuk orang tua dan pengguna HP Android murah. Butuh tombol besar dan langkah sedikit.
- **Mitra / driver**: tukang ojek, pemuda, kurir. Butuh order masuk dengan jelas dan riwayat pendapatan.
- **Admin operasional**: mengelola mitra, tarif, order, dan keluhan.
- **Pemda (OPD terkait)**: melihat statistik, data UMKM mitra, dan sebaran layanan per kecamatan.

## 5. Ruang lingkup per tahap

**Tahap 1 — MVP gratis (uji coba Larantuka kota)**
- Pelanggan memesan: Ojek, Antar Barang, Titip Beli, Suruh Bebas (teks bebas).
- Lokasi ditandai dengan menggeser pin di peta; perkiraan tarif tampil sebelum konfirmasi.
- Admin meneruskan order ke mitra secara manual dari dashboard.
- Pembayaran tunai.
- Tombol "Pesan lewat WhatsApp" sebagai cadangan.

**Tahap 2 — Otomatis**
- Order otomatis ditawarkan ke mitra terdekat yang sedang aktif.
- Posisi mitra tampil langsung di peta pelanggan.
- Rating dua arah dan riwayat order.
- Notifikasi push untuk mitra dan pelanggan.

**Tahap 3 — Siap Pemda**
- Dashboard statistik: order per kecamatan, mitra aktif, UMKM terlayani.
- Daftar UMKM mitra (toko/rumah makan) di dalam aplikasi.
- Pembayaran QRIS.
- Pindah ke paket berbayar (Supabase Pro, backup harian) atau server Pemda.
- Layanan antar pulau / titip barang lewat penyeberangan (Larantuka–Adonara–Solor).

## 6. Kebutuhan fungsional

### 6.1 Aplikasi Pelanggan
- Daftar dan masuk dengan nomor HP (kode OTP).
- Pilih layanan, tandai lokasi jemput dan tujuan, isi catatan.
- Lihat perkiraan tarif sebelum memesan.
- Lacak status pesanan: menunggu, diterima, dalam perjalanan, selesai, batal.
- Hubungi mitra (telepon/WhatsApp) dari layar pesanan.
- Riwayat pesanan dan rating.

### 6.2 Aplikasi Mitra
- Daftar dengan data diri, foto, dan kendaraan; diverifikasi admin.
- Tombol Aktif / Istirahat.
- Terima atau tolak order yang masuk, dengan batas waktu.
- Kirim lokasi GPS berkala selama aktif, juga saat aplikasi di latar belakang.
- Navigasi ke titik jemput dan tujuan (membuka Google Maps).
- Riwayat order dan pendapatan harian/mingguan.

### 6.3 Dashboard Admin dan Pemda
- Verifikasi dan kelola mitra.
- Atur tarif: tarif dasar, per km, minimum, per jenis layanan.
- Pantau dan teruskan order (Tahap 1), lihat peta mitra aktif.
- Tangani keluhan dan pembatalan.
- Laporan: order per hari, per kecamatan, per layanan; ekspor ke Excel.

## 7. Kebutuhan non-fungsional

- Ringan: ukuran aplikasi kecil, sedikit gambar, jalan di Android lama.
- Tahan sinyal lemah: pesanan tersimpan sementara dan dikirim ulang saat sinyal kembali.
- Bahasa Indonesia dengan sentuhan bahasa lokal; tombol besar; maksimal 3 langkah untuk memesan.
- Keamanan: aturan akses per peran (Row Level Security di Supabase); nomor HP tidak tampil ke pihak yang tidak berkepentingan.
- Data bisa dipindah ke server Pemda bila diminta.

## 8. Arsitektur dan teknologi

| Bagian | Pilihan | Alternatif |
|---|---|---|
| Aplikasi pelanggan dan mitra | Flutter (Android) | PWA, React Native |
| Database, login, realtime, file | Supabase (PostgreSQL + PostGIS) | Firebase, MySQL sendiri |
| Dashboard admin | Next.js di Vercel/Netlify | Google Apps Script |
| Peta | Google Maps (kuota gratis) | OpenStreetMap + MapLibre |
| Notifikasi | Firebase Cloud Messaging + WhatsApp | WhatsApp saja |
| Pembayaran | Tunai, lalu QRIS | — |
| Kode sumber | GitHub (repo privat) | — |

Alasan utama: Flutter memberi GPS latar belakang yang andal untuk mitra; Supabase memberi PostGIS untuk mencari mitra terdekat, realtime untuk posisi bergerak, dan bersifat open source sehingga bisa dipasang di server Pemda.

## 9. Model data awal

- `profiles` — id, nama, no_hp, peran (pelanggan / mitra / admin), foto.
- `mitra` — profile_id, kendaraan, plat, status_verifikasi, aktif, lokasi_terakhir (geography), updated_at.
- `layanan` — kode (ojek, antar, beli, suruh), nama, tarif_dasar, tarif_per_km, tarif_minimum.
- `orders` — id, pelanggan_id, mitra_id, layanan, titik_jemput, titik_tujuan, catatan, jarak_km, tarif, status, dibuat_at, selesai_at.
- `order_events` — order_id, status, waktu (jejak perubahan status).
- `ratings` — order_id, dari, untuk, nilai, komentar.
- `wilayah` — kecamatan dan desa, untuk laporan Pemda.
- `umkm` (Tahap 3) — nama, kategori, lokasi, kontak.

## 10. Tarif dan model bisnis

- Tarif = tarif dasar + (jarak × tarif per km), tidak kurang dari tarif minimum; dihitung di database, bukan lewat API peta berbayar.
- Pendapatan aplikasi: komisi per order dari mitra (besaran belum ditentukan).
- Biaya Pemda: langganan bulanan yang menutup database, hosting, peta, dan dukungan teknis.

## 11. Rencana penawaran ke Pemda

1. Jalankan uji coba Tahap 1–2 dengan layanan gratis.
2. Kumpulkan data nyata: jumlah order, mitra aktif, UMKM terbantu, sebaran per kecamatan.
3. Siapkan proposal: manfaat ekonomi lokal, dashboard untuk Pemda, rincian biaya langganan per bulan (Supabase Pro sekitar $25/bulan per proyek, kuota peta, hosting, dukungan).
4. Tawarkan opsi data disimpan di server Pemda.

## 12. Risiko

| Risiko | Penanganan |
|---|---|
| Proyek Supabase gratis dijeda jika 7 hari sepi | Jaga aktivitas uji coba; pindah ke Pro sebelum peluncuran resmi |
| Paket gratis tanpa backup | Ekspor data rutin dengan Supabase CLI |
| Biaya Google Maps naik | Pasang batas kuota; siapkan OpenStreetMap sebagai cadangan |
| Mitra sedikit di awal | Rekrut dari pangkalan ojek; Tahap 1 dengan penerusan manual |
| Alamat desa tidak dikenal peta | Pin manual + kolom patokan ("depan gereja…") |
| Sinyal lemah | Antrean kirim ulang + cadangan WhatsApp |

## 13. Di luar cakupan (versi awal)

- Aplikasi iPhone.
- Dompet digital internal.
- Pengantaran makanan dengan menu lengkap per restoran.

## 14. Pertanyaan terbuka

- Layanan apa yang diluncurkan pertama kali?
- Berapa persen komisi per order?
- Berapa mitra yang ikut uji coba awal, dan dari mana?
- OPD mana yang menjadi mitra di Pemda (Diskominfo, Dishub, Dinas Koperasi & UMKM)?
