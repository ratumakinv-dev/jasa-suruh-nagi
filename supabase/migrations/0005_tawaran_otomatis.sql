-- Jasa Suruh Nagi — 0005: Tahap 2, penawaran order otomatis ke mitra terdekat
-- Alur: order baru -> ditawarkan ke 1 mitra terdekat (30 detik) -> Terima = order miliknya,
-- Tolak / waktu habis -> mitra berikutnya. Tidak ada mitra -> tetap 'menunggu' (admin bisa tugaskan manual).

-- ===== Tabel tawaran =====
create type status_tawaran as enum ('ditawarkan', 'diterima', 'ditolak', 'kedaluwarsa', 'dibatalkan');

create table public.order_tawaran (
  id              bigserial primary key,
  order_id        uuid not null references public.orders(id) on delete cascade,
  mitra_id        uuid not null references public.mitra(profile_id) on delete cascade,
  status          status_tawaran not null default 'ditawarkan',
  dibuat_at       timestamptz not null default now(),
  kedaluwarsa_at  timestamptz not null,
  unique (order_id, mitra_id)
);
create index order_tawaran_mitra_idx on public.order_tawaran (mitra_id, status);
create index order_tawaran_order_idx on public.order_tawaran (order_id, status);

alter table public.order_tawaran enable row level security;
create policy "mitra lihat tawarannya / admin" on public.order_tawaran
  for select using (mitra_id = auth.uid() or public.is_admin());
grant select on public.order_tawaran to authenticated;
grant all on public.order_tawaran to service_role;
grant all on sequence public.order_tawaran_id_seq to service_role;

-- Pengaturan (ubah di sini bila perlu)
create or replace function public._radius_m()     returns int      language sql immutable as $$ select 5000 $$;
create or replace function public._waktu_tawar()  returns interval language sql immutable as $$ select interval '30 seconds' $$;
create or replace function public._lokasi_segar() returns interval language sql immutable as $$ select interval '10 minutes' $$;

-- ===== Inti: tawarkan order ke mitra berikutnya =====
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

  update order_tawaran set status = 'kedaluwarsa'
   where order_id = p_order and status = 'ditawarkan' and kedaluwarsa_at <= now();

  -- masih ada tawaran yang berjalan -> tunggu
  if exists (select 1 from order_tawaran where order_id = p_order and status = 'ditawarkan') then
    return null;
  end if;

  select m.profile_id into pilih
    from mitra m
   where m.aktif
     and m.status_verifikasi = 'disetujui'
     and m.lokasi_terakhir is not null
     and m.updated_at > now() - _lokasi_segar()
     and m.profile_id <> o.pelanggan_id
     and st_dwithin(m.lokasi_terakhir, o.titik_jemput, _radius_m())
     -- belum pernah ditawari order ini
     and not exists (select 1 from order_tawaran t where t.order_id = p_order and t.mitra_id = m.profile_id)
     -- tidak sedang memegang tawaran lain
     and not exists (select 1 from order_tawaran t
                      where t.mitra_id = m.profile_id and t.status = 'ditawarkan' and t.kedaluwarsa_at > now())
     -- tidak sedang mengerjakan order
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

-- Order baru langsung ditawarkan
create or replace function public._tawarkan_saat_order_baru() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  perform tawarkan_berikutnya(new.id);
  return null;
end $$;

create trigger orders_tawarkan_trg
  after insert on public.orders
  for each row execute function public._tawarkan_saat_order_baru();

-- Order diambil / dibatalkan / ditugaskan admin -> tutup tawaran yang masih berjalan
create or replace function public._tutup_tawaran() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.status <> 'menunggu' or new.mitra_id is not null then
    update order_tawaran set status = 'dibatalkan'
     where order_id = new.id and status = 'ditawarkan'
       and (new.mitra_id is null or mitra_id <> new.mitra_id);
  end if;
  return null;
end $$;

create trigger orders_tutup_tawaran_trg
  after update of status, mitra_id on public.orders
  for each row execute function public._tutup_tawaran();

-- Jalankan berkala (pg_cron) + dipanggil aplikasi: lanjutkan semua order yang menunggu
create or replace function public.proses_tawaran() returns int
language plpgsql security definer set search_path = public as $$
declare
  r record;
  n int := 0;
begin
  for r in
    select id from orders
     where status = 'menunggu' and mitra_id is null
       and dibuat_at > now() - interval '3 hours'
     order by dibuat_at
  loop
    if tawarkan_berikutnya(r.id) is not null then n := n + 1; end if;
  end loop;
  return n;
end $$;

-- Pelanggan pemilik order boleh "mendorong" proses untuk ordernya sendiri
create or replace function public.cek_tawaran(p_order uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if exists (select 1 from orders where id = p_order and pelanggan_id = auth.uid()) then
    perform tawarkan_berikutnya(p_order);
  end if;
end $$;

-- ===== Aksi mitra =====
create or replace function public.terima_tawaran(p_tawaran bigint) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  t order_tawaran;
  n int;
begin
  select * into t from order_tawaran where id = p_tawaran and mitra_id = auth.uid() for update;
  if not found then
    raise exception 'Tawaran tidak ditemukan';
  end if;
  if t.status <> 'ditawarkan' or t.kedaluwarsa_at < now() - interval '3 seconds' then
    raise exception 'Tawaran sudah tidak berlaku';
  end if;

  update orders set mitra_id = t.mitra_id, status = 'diterima'
   where id = t.order_id and status = 'menunggu' and mitra_id is null;
  get diagnostics n = row_count;
  if n = 0 then
    raise exception 'Order sudah diambil atau dibatalkan';
  end if;

  update order_tawaran set status = 'diterima' where id = p_tawaran;
  return t.order_id;
end $$;

create or replace function public.tolak_tawaran(p_tawaran bigint) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_order uuid;
begin
  update order_tawaran set status = 'ditolak'
   where id = p_tawaran and mitra_id = auth.uid() and status = 'ditawarkan'
  returning order_id into v_order;
  if v_order is not null then
    perform tawarkan_berikutnya(v_order);
  end if;
end $$;

-- Mitra mengubah status ordernya: diterima -> dijemput -> dalam_perjalanan -> selesai.
-- 'menunggu' = mitra melepas order (hanya dari 'diterima'); order ditawarkan ulang.
create or replace function public.ubah_status_mitra(p_order uuid, p_status status_order) returns void
language plpgsql security definer set search_path = public as $$
declare
  o orders;
  boleh boolean;
begin
  select * into o from orders where id = p_order and mitra_id = auth.uid() for update;
  if not found then
    raise exception 'Order bukan milik Anda';
  end if;

  boleh := (o.status = 'diterima'         and p_status in ('dijemput', 'menunggu'))
        or (o.status = 'dijemput'         and p_status = 'dalam_perjalanan')
        or (o.status = 'dalam_perjalanan' and p_status = 'selesai');
  if not boleh then
    raise exception 'Perubahan status % -> % tidak diizinkan', o.status, p_status;
  end if;

  if p_status = 'menunggu' then
    update orders set status = 'menunggu', mitra_id = null where id = p_order;
    perform tawarkan_berikutnya(p_order);
  else
    update orders set status = p_status where id = p_order;
  end if;
end $$;

-- Mitra mengirim lokasi. Sekaligus menawarkan order yang menunggu di sekitarnya.
create or replace function public.update_lokasi(p_lat double precision, p_lng double precision) returns void
language plpgsql security definer set search_path = public as $$
declare
  titik geography := st_setsrid(st_makepoint(p_lng, p_lat), 4326)::geography;
  r record;
begin
  update mitra set lokasi_terakhir = titik, updated_at = now() where profile_id = auth.uid();
  if not found then return; end if;

  for r in
    select o.id from orders o
     where o.status = 'menunggu' and o.mitra_id is null
       and o.dibuat_at > now() - interval '3 hours'
       and st_dwithin(o.titik_jemput, titik, _radius_m())
       and not exists (select 1 from order_tawaran t where t.order_id = o.id and t.status = 'ditawarkan'
                         and t.kedaluwarsa_at > now())
     order by o.dibuat_at
     limit 5
  loop
    perform tawarkan_berikutnya(r.id);
  end loop;
end $$;

-- ===== Data untuk aplikasi mitra =====
create or replace function public.tawaran_saya()
returns table (
  tawaran_id bigint, order_id uuid, layanan text, alamat_jemput text, alamat_tujuan text,
  catatan text, tarif int, jarak_km numeric,
  jemput_lat double precision, jemput_lng double precision,
  tujuan_lat double precision, tujuan_lng double precision,
  jarak_ke_jemput_m double precision, kedaluwarsa_at timestamptz
)
language sql stable security definer set search_path = public as $$
  select t.id, o.id, o.layanan, o.alamat_jemput, o.alamat_tujuan, o.catatan, o.tarif, o.jarak_km,
         st_y(o.titik_jemput::geometry), st_x(o.titik_jemput::geometry),
         st_y(o.titik_tujuan::geometry), st_x(o.titik_tujuan::geometry),
         st_distance(m.lokasi_terakhir, o.titik_jemput),
         t.kedaluwarsa_at
    from order_tawaran t
    join orders o on o.id = t.order_id
    join mitra m  on m.profile_id = t.mitra_id
   where t.mitra_id = auth.uid() and t.status = 'ditawarkan' and t.kedaluwarsa_at > now()
     and o.status = 'menunggu'
   order by t.dibuat_at;
$$;

create or replace function public.order_aktif_mitra()
returns table (
  order_id uuid, layanan text, status status_order, alamat_jemput text, alamat_tujuan text,
  catatan text, tarif int, jarak_km numeric,
  jemput_lat double precision, jemput_lng double precision,
  tujuan_lat double precision, tujuan_lng double precision,
  pelanggan_nama text, pelanggan_hp text, dibuat_at timestamptz
)
language sql stable security definer set search_path = public as $$
  select o.id, o.layanan, o.status, o.alamat_jemput, o.alamat_tujuan, o.catatan, o.tarif, o.jarak_km,
         st_y(o.titik_jemput::geometry), st_x(o.titik_jemput::geometry),
         st_y(o.titik_tujuan::geometry), st_x(o.titik_tujuan::geometry),
         p.nama, p.no_hp, o.dibuat_at
    from orders o
    join profiles p on p.id = o.pelanggan_id
   where o.mitra_id = auth.uid() and o.status in ('diterima', 'dijemput', 'dalam_perjalanan')
   order by o.dibuat_at;
$$;

-- ===== Data untuk aplikasi pelanggan =====
-- Posisi mitra di sekitar (dibulatkan ~100 m, tanpa identitas)
create or replace function public.mitra_sekitar(p_lat double precision, p_lng double precision)
returns table (lat double precision, lng double precision)
language sql stable security definer set search_path = public as $$
  select round(st_y(m.lokasi_terakhir::geometry)::numeric, 3)::double precision,
         round(st_x(m.lokasi_terakhir::geometry)::numeric, 3)::double precision
    from mitra m
   where m.aktif and m.status_verifikasi = 'disetujui'
     and m.lokasi_terakhir is not null
     and m.updated_at > now() - _lokasi_segar()
     and st_dwithin(m.lokasi_terakhir, st_setsrid(st_makepoint(p_lng, p_lat), 4326)::geography, _radius_m())
     and not exists (select 1 from orders x where x.mitra_id = m.profile_id
                      and x.status in ('diterima', 'dijemput', 'dalam_perjalanan'))
   limit 30;
$$;

-- Info & posisi mitra untuk pelanggan pemilik order yang sedang berjalan
create or replace function public.info_mitra_order(p_order uuid)
returns table (nama text, no_hp text, foto_url text, kendaraan text, plat text,
               lat double precision, lng double precision, lokasi_at timestamptz)
language sql stable security definer set search_path = public as $$
  select p.nama, p.no_hp, p.foto_url, m.kendaraan, m.plat,
         st_y(m.lokasi_terakhir::geometry), st_x(m.lokasi_terakhir::geometry), m.updated_at
    from orders o
    join mitra m    on m.profile_id = o.mitra_id
    join profiles p on p.id = m.profile_id
   where o.id = p_order and o.pelanggan_id = auth.uid()
     and o.status in ('diterima', 'dijemput', 'dalam_perjalanan', 'selesai');
$$;

-- ===== Pendaftaran mitra dari aplikasi =====
-- Non-admin hanya boleh mendaftar sebagai 'menunggu' dan tidak bisa mengubah status verifikasi.
create or replace function public._jaga_verifikasi_mitra() returns trigger
language plpgsql as $$
begin
  if auth.uid() is not null and not public.is_admin() then
    if tg_op = 'INSERT' then
      new.status_verifikasi := 'menunggu';
      new.aktif := false;
    else
      new.status_verifikasi := old.status_verifikasi;
      if old.status_verifikasi <> 'disetujui' then new.aktif := false; end if;
    end if;
  end if;
  return new;
end $$;

create trigger mitra_jaga_verifikasi
  before insert or update on public.mitra
  for each row execute function public._jaga_verifikasi_mitra();

-- Disetujui admin -> peran profil menjadi 'mitra'
create or replace function public._mitra_disetujui() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.status_verifikasi = 'disetujui' then
    update profiles set peran = 'mitra' where id = new.profile_id and peran = 'pelanggan';
  end if;
  return null;
end $$;

create trigger mitra_disetujui_trg
  after insert or update of status_verifikasi on public.mitra
  for each row execute function public._mitra_disetujui();


-- ===== Dashboard: tampilkan ke siapa order sedang ditawarkan =====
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
  mp.no_hp as mitra_hp,
  (select tp.nama from public.order_tawaran t join public.profiles tp on tp.id = t.mitra_id
    where t.order_id = o.id and t.status = 'ditawarkan' and t.kedaluwarsa_at > now()
    limit 1) as ditawarkan_ke,
  (select count(*) from public.order_tawaran t where t.order_id = o.id)::int as jumlah_tawaran
from public.orders o
join public.profiles p       on p.id = o.pelanggan_id
left join public.profiles mp on mp.id = o.mitra_id;

grant select on public.orders_admin to authenticated;

-- ===== Izin =====
revoke all on function public.tawarkan_berikutnya(uuid) from public;
revoke all on function public.proses_tawaran()          from public;
grant execute on function public.proses_tawaran()        to service_role;
grant execute on function public.tawarkan_berikutnya(uuid) to service_role;

grant execute on function public.cek_tawaran(uuid)                           to authenticated;
grant execute on function public.terima_tawaran(bigint)                      to authenticated;
grant execute on function public.tolak_tawaran(bigint)                       to authenticated;
grant execute on function public.ubah_status_mitra(uuid, status_order)       to authenticated;
grant execute on function public.update_lokasi(double precision, double precision) to authenticated;
grant execute on function public.tawaran_saya()                              to authenticated;
grant execute on function public.order_aktif_mitra()                         to authenticated;
grant execute on function public.mitra_sekitar(double precision, double precision) to authenticated;
grant execute on function public.info_mitra_order(uuid)                      to authenticated;

-- Realtime: aplikasi mitra mendengarkan tawaran baru
alter publication supabase_realtime add table public.order_tawaran;

-- ===== Jadwal tiap 10 detik (pg_cron) =====
-- Bila gagal, aktifkan dulu: Dashboard -> Database -> Extensions -> pg_cron, lalu jalankan 2 baris ini lagi.
do $$
begin
  create extension if not exists pg_cron;
  perform cron.schedule('proses-tawaran', '10 seconds', 'select public.proses_tawaran()');
exception when others then
  raise notice 'pg_cron belum aktif: %', sqlerrm;
end $$;
