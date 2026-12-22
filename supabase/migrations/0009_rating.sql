-- Jasa Suruh Nagi — 0009: rating (A3)
-- Pelanggan memberi bintang 1–5 + komentar untuk mitra setelah order selesai,
-- mitra juga bisa menilai pelanggan. Aturan insert sudah diperketat di 0008.

alter table public.ratings add column if not exists dibuat_at timestamptz not null default now();
create index if not exists ratings_untuk_idx on public.ratings (untuk);

-- Info mitra untuk pelanggan: ditambah rata-rata & jumlah rating
drop function if exists public.info_mitra_order(uuid);
create function public.info_mitra_order(p_order uuid)
returns table (nama text, no_hp text, foto_url text, kendaraan text, plat text,
               lat double precision, lng double precision, lokasi_at timestamptz,
               rating_rata numeric, jumlah_rating int)
language sql stable security definer set search_path = public as $$
  select p.nama, p.no_hp, p.foto_url, m.kendaraan, m.plat,
         st_y(m.lokasi_terakhir::geometry), st_x(m.lokasi_terakhir::geometry), m.updated_at,
         (select round(avg(r.nilai), 1) from ratings r where r.untuk = m.profile_id),
         (select count(*)::int from ratings r where r.untuk = m.profile_id)
    from orders o
    join mitra m    on m.profile_id = o.mitra_id
    join profiles p on p.id = m.profile_id
   where o.id = p_order and o.pelanggan_id = auth.uid()
     and o.status in ('diterima', 'dijemput', 'dalam_perjalanan', 'selesai');
$$;
revoke all on function public.info_mitra_order(uuid) from public, anon;
grant execute on function public.info_mitra_order(uuid) to authenticated, service_role;

-- Dashboard: rating di daftar mitra (kolom baru di akhir view)
create or replace view public.mitra_admin
with (security_invoker = true) as
select
  m.profile_id, p.nama, p.no_hp, m.kendaraan, m.plat,
  m.status_verifikasi, m.aktif, m.updated_at,
  st_y(m.lokasi_terakhir::geometry) as lat,
  st_x(m.lokasi_terakhir::geometry) as lng,
  (select round(avg(r.nilai), 1) from public.ratings r where r.untuk = m.profile_id) as rating_rata,
  (select count(*)::int from public.ratings r where r.untuk = m.profile_id) as jumlah_rating,
  (select count(*)::int from public.orders o where o.mitra_id = m.profile_id and o.status = 'selesai') as order_selesai
from public.mitra m
join public.profiles p on p.id = m.profile_id;

grant select on public.mitra_admin to authenticated;
