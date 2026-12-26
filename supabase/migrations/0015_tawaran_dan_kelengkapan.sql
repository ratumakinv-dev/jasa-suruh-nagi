-- Jasa Suruh Nagi — 0015
--   * Tawaran order berlaku 45 detik (sebelumnya 30) supaya mitra sempat menekan TERIMA.
--   * Notifikasi tawaran membawa tawaran_id & lama tawaran → tombol TERIMA di notifikasi.
--   * Mitra: daftar kelengkapan kendaraan (helm penumpang, jas hujan, AC, terpal, ...).
--   * Pelanggan melihat identitas kendaraan lengkap: jenis, merk & tipe, warna, tahun, plat.

-- 1. Lama tawaran
create or replace function public._waktu_tawar() returns interval
language sql immutable as $$ select interval '45 seconds' $$;

-- 2. Notifikasi tawaran
create or replace function public._notif_tawaran() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  o orders;
  jarak text;
begin
  if new.status <> 'ditawarkan' then return null; end if;
  select * into o from orders where id = new.order_id;
  select case when st_distance(m.lokasi_terakhir, o.titik_jemput) < 1000
              then round(st_distance(m.lokasi_terakhir, o.titik_jemput))::text || ' m'
              else to_char(st_distance(m.lokasi_terakhir, o.titik_jemput) / 1000, 'FM990.0') || ' km' end
    into jarak
    from mitra m where m.profile_id = new.mitra_id;

  perform _kirim_notif(
    new.mitra_id, 'mitra',
    'Order baru: ' || coalesce((select nama from layanan where kode = o.layanan), o.layanan)
      || coalesce(' · Rp' || replace(to_char(o.tarif, 'FM999,999,999'), ',', '.'), ''),
    'Jemput ' || coalesce(jarak, '-') || ' dari Anda · '
      || coalesce(nullif(o.alamat_jemput, ''), 'lihat peta') || '. Tekan TERIMA dalam '
      || extract(epoch from _waktu_tawar())::int || ' detik.',
    jsonb_build_object(
      'jenis', 'tawaran',
      'order_id', o.id::text,
      'tawaran_id', new.id::text,
      'detik', extract(epoch from _waktu_tawar())::int::text,
      'layanan', o.layanan
    )
  );
  return null;
end $$;
revoke all on function public._notif_tawaran() from public, anon, authenticated;

-- 3. Kelengkapan kendaraan
alter table public.mitra add column if not exists kelengkapan text[] not null default '{}';
do $$ begin
  alter table public.mitra add constraint mitra_kelengkapan_cek
    check (cardinality(kelengkapan) <= 15);
exception when duplicate_object then null; end $$;

-- 4. Identitas kendaraan untuk pelanggan (tipe kembalian berubah → drop & buat ulang)
drop function if exists public.info_mitra_order(uuid);
create function public.info_mitra_order(p_order uuid)
returns table(nama text, no_hp text, foto_url text, kendaraan text, plat text,
              lat double precision, lng double precision, lokasi_at timestamptz,
              rating_rata numeric, jumlah_rating int,
              merk_kendaraan text, warna_kendaraan text, tahun_kendaraan int, kelengkapan text[])
language sql stable security definer set search_path = public as $$
  select p.nama, p.no_hp, p.foto_url, m.kendaraan, m.plat,
         st_y(m.lokasi_terakhir::geometry), st_x(m.lokasi_terakhir::geometry), m.updated_at,
         (select round(avg(r.nilai), 1) from ratings r where r.untuk = m.profile_id),
         (select count(*)::int from ratings r where r.untuk = m.profile_id),
         m.merk_kendaraan, m.warna_kendaraan, m.tahun_kendaraan, m.kelengkapan
    from orders o
    join mitra m    on m.profile_id = o.mitra_id
    join profiles p on p.id = m.profile_id
   where o.id = p_order and o.pelanggan_id = auth.uid()
     and o.status in ('diterima', 'dijemput', 'dalam_perjalanan', 'selesai');
$$;
revoke all on function public.info_mitra_order(uuid) from public, anon;
grant execute on function public.info_mitra_order(uuid) to authenticated;

-- 5. View dashboard
create or replace view public.mitra_admin
with (security_invoker = true) as
select
  m.profile_id, p.nama, p.no_hp, m.kendaraan, m.plat,
  m.status_verifikasi, m.aktif, m.updated_at,
  st_y(m.lokasi_terakhir::geometry) as lat,
  st_x(m.lokasi_terakhir::geometry) as lng,
  (select round(avg(r.nilai), 1) from public.ratings r where r.untuk = m.profile_id) as rating_rata,
  (select count(*)::int from public.ratings r where r.untuk = m.profile_id) as jumlah_rating,
  (select count(*)::int from public.orders o where o.mitra_id = m.profile_id and o.status = 'selesai') as order_selesai,
  m.foto_diri, m.foto_ktp, m.foto_sim, m.foto_kendaraan,
  m.alasan_tolak, m.diajukan_at, m.diverifikasi_at,
  m.foto_stnk, m.foto_pajak, m.merk_kendaraan, m.warna_kendaraan, m.tahun_kendaraan,
  m.kelengkapan
from public.mitra m
join public.profiles p on p.id = m.profile_id;
grant select on public.mitra_admin to authenticated;
