-- Jasa Suruh Nagi — 0004: view untuk Dashboard Admin
-- Koordinat dikeluarkan sebagai angka (lat/lng) + nama & HP pelanggan/mitra.
-- security_invoker: RLS tabel asal tetap berlaku (admin lihat semua, lainnya hanya miliknya).

create or replace view public.orders_admin
with (security_invoker = true) as
select
  o.id, o.layanan, o.status, o.tarif, o.jarak_km,
  o.alamat_jemput, o.alamat_tujuan, o.catatan,
  o.dibuat_at, o.selesai_at, o.wilayah_id,
  o.pelanggan_id, o.mitra_id,
  st_y(o.titik_jemput::geometry) as jemput_lat,
  st_x(o.titik_jemput::geometry) as jemput_lng,
  st_y(o.titik_tujuan::geometry) as tujuan_lat,
  st_x(o.titik_tujuan::geometry) as tujuan_lng,
  p.nama  as pelanggan_nama,
  p.no_hp as pelanggan_hp,
  mp.nama  as mitra_nama,
  mp.no_hp as mitra_hp
from public.orders o
join public.profiles p       on p.id = o.pelanggan_id
left join public.profiles mp on mp.id = o.mitra_id;

grant select on public.orders_admin to authenticated;

-- Daftar mitra + profil, tanpa kolom geografi mentah
create or replace view public.mitra_admin
with (security_invoker = true) as
select
  m.profile_id, p.nama, p.no_hp, m.kendaraan, m.plat,
  m.status_verifikasi, m.aktif, m.updated_at,
  st_y(m.lokasi_terakhir::geometry) as lat,
  st_x(m.lokasi_terakhir::geometry) as lng
from public.mitra m
join public.profiles p on p.id = m.profile_id;

grant select on public.mitra_admin to authenticated;
