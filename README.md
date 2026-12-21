# Jasa Suruh Nagi

Aplikasi jasa ojek, antar barang, titip beli, dan "suruh" serba bisa untuk Kabupaten Flores Timur.

## Struktur folder (rencana)

```
JASA SURUH NAGI/
├── docs/            PRD dan catatan desain
├── app_pelanggan/   Aplikasi Flutter untuk pelanggan
├── app_mitra/       Aplikasi Flutter untuk mitra/driver (Tahap 2)
├── admin_web/       Dashboard admin & Pemda (Next.js)
└── supabase/        Skema database, migrasi, aturan akses (RLS)
```

## Teknologi

| Bagian | Pilihan |
|---|---|
| Aplikasi HP | Flutter (Android) |
| Database, login, realtime | Supabase (PostgreSQL + PostGIS) |
| Dashboard | Next.js di Vercel/Netlify |
| Peta | Google Maps (kuota gratis) / OpenStreetMap |
| Notifikasi | Firebase Cloud Messaging + WhatsApp |
| Pembayaran | Tunai, lalu QRIS |

## Tahapan

1. **MVP gratis** ✅ – pesan, admin teruskan order manual, tunai, uji coba Larantuka kota.
2. **Otomatis** 🚧 – order ditawarkan ke mitra terdekat (30 detik/mitra), aplikasi mitra,
   motor terdekat & posisi mitra live di aplikasi pelanggan. Berikutnya: notifikasi push, rating.
3. **Siap Pemda** – dashboard statistik per kecamatan, UMKM, QRIS, paket berbayar.

## Dokumen

- PRD: `docs/PRD.md` (versi online: https://claude.ai/artifact/NnPQiv1JE23VS7KFGJMHEK)
- Whiteboard peta sistem & roadmap: https://claude.ai/artifact/WDmah4iA9gSxkMD66FBhHq

## Urutan migrasi database

Jalankan berurutan di Supabase SQL Editor: `0001` → `0002` → … → `0007`.
Notifikasi push: lihat `docs/SETUP-NOTIFIKASI.md`.

## Repo

Disarankan GitHub repo **privat** bernama `jasa-suruh-nagi`.
