-- Jasa Suruh Nagi — 0016: layanan Motor / Mobil / Pick-up
--   * "Ojek" tampil sebagai "Motor" (kode tetap 'ojek' agar riwayat & aplikasi lama aman).
--   * Layanan baru: 'mobil' (penumpang) dan 'pickup' (angkut barang).
--     Tarif awal bisa diubah admin di tabel layanan.
--   * Tawaran hanya ke mitra dengan kendaraan yang cocok:
--       ojek                         → motor, motor_matic
--       makan, antar, beli, suruh    → motor, motor_matic, bentor
--       mobil                        → mobil, minibus
--       pickup                       → pickup, truk
--   * mitra_sekitar bisa disaring per layanan dan mengembalikan jenis kendaraan.

update public.layanan set nama = 'Motor' where kode = 'ojek';

insert into public.layanan (kode, nama, tarif_dasar, tarif_per_km, tarif_minimum, aktif) values
  ('mobil',  'Mobil',   10000, 5000, 20000, true),
  ('pickup', 'Pick-up', 20000, 6000, 35000, true)
on conflict (kode) do nothing;

create or replace function public._kendaraan_cocok(p_layanan text, p_kendaraan text) returns boolean
language sql immutable as $$
  select case p_layanan
    when 'ojek'   then p_kendaraan in ('motor', 'motor_matic')
    when 'mobil'  then p_kendaraan in ('mobil', 'minibus')
    when 'pickup' then p_kendaraan in ('pickup', 'truk')
    else p_kendaraan in ('motor', 'motor_matic', 'bentor')
  end
$$;

create or replace function public.tawarkan_berikutnya(p_order uuid) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  o     orders;
  pilih uuid;
begin
  select * into o from orders where id = p_order for update;
  if not found or o.status <> 'menunggu' or o.mitra_id is not null then
    return null;
  end if;
  if o.layanan = 'makan' and coalesce(o.status_merchant, '') not in ('diproses', 'siap') then
    return null;
  end if;
  update order_tawaran set status = 'kedaluwarsa'
   where order_id = p_order and status = 'ditawarkan' and kedaluwarsa_at <= now();
  if exists (select 1 from order_tawaran where order_id = p_order and status = 'ditawarkan') then
    return null;
  end if;
  select m.profile_id into pilih
    from mitra m
   where m.aktif
     and m.status_verifikasi = 'disetujui'
     and _kendaraan_cocok(o.layanan, m.kendaraan)
     and m.lokasi_terakhir is not null
     and m.updated_at > now() - _lokasi_segar()
     and m.profile_id <> o.pelanggan_id
     and st_dwithin(m.lokasi_terakhir, o.titik_jemput, _radius_m())
     and not exists (select 1 from order_tawaran t where t.order_id = p_order and t.mitra_id = m.profile_id)
     and not exists (select 1 from order_tawaran t
                      where t.mitra_id = m.profile_id and t.status = 'ditawarkan' and t.kedaluwarsa_at > now())
     and not exists (select 1 from orders x
                      where x.mitra_id = m.profile_id and x.status in ('diterima', 'dijemput', 'dalam_perjalanan'))
   order by st_distance(m.lokasi_terakhir, o.titik_jemput)
   limit 1
   for update of m skip locked;
  if pilih is null then
    return null;
  end if;
  insert into order_tawaran (order_id, mitra_id, kedaluwarsa_at)
  values (p_order, pilih, now() + _waktu_tawar());
  return pilih;
end $$;
revoke all on function public.tawarkan_berikutnya(uuid) from public, anon, authenticated;

drop function if exists public.mitra_sekitar(double precision, double precision);
create function public.mitra_sekitar(p_lat double precision, p_lng double precision, p_layanan text default null)
returns table(lat double precision, lng double precision, kendaraan text)
language sql stable security definer set search_path = public as $$
  select round(st_y(m.lokasi_terakhir::geometry)::numeric, 3)::double precision,
         round(st_x(m.lokasi_terakhir::geometry)::numeric, 3)::double precision,
         m.kendaraan
    from mitra m
   where m.aktif and m.status_verifikasi = 'disetujui'
     and (p_layanan is null or _kendaraan_cocok(p_layanan, m.kendaraan))
     and m.lokasi_terakhir is not null
     and m.updated_at > now() - _lokasi_segar()
     and st_dwithin(m.lokasi_terakhir, st_setsrid(st_makepoint(p_lng, p_lat), 4326)::geography, _radius_m())
     and not exists (select 1 from orders x where x.mitra_id = m.profile_id
                      and x.status in ('diterima', 'dijemput', 'dalam_perjalanan'))
   limit 30;
$$;
revoke all on function public.mitra_sekitar(double precision, double precision, text) from public, anon;
grant execute on function public.mitra_sekitar(double precision, double precision, text) to authenticated;
