-- Jasa Suruh Nagi — skema awal (Tahap 1–2)
-- Jalankan di Supabase: SQL Editor → paste → Run
-- atau via CLI: supabase db push

create extension if not exists postgis;

-- ===== Enum =====
create type peran_pengguna as enum ('pelanggan', 'mitra', 'admin');
create type status_order   as enum ('menunggu', 'diterima', 'dijemput', 'dalam_perjalanan', 'selesai', 'batal');
create type status_verif   as enum ('menunggu', 'disetujui', 'ditolak');

-- ===== Wilayah (untuk laporan Pemda) =====
create table wilayah (
  id         serial primary key,
  kecamatan  text not null,
  desa       text,
  unique (kecamatan, desa)
);

-- ===== Profil (terhubung ke auth.users, login OTP no HP) =====
create table profiles (
  id          uuid primary key references auth.users(id) on delete cascade,
  nama        text not null,
  no_hp       text unique,
  peran       peran_pengguna not null default 'pelanggan',
  foto_url    text,
  wilayah_id  int references wilayah(id),
  dibuat_at   timestamptz not null default now()
);

-- ===== Mitra / driver =====
create table mitra (
  profile_id         uuid primary key references profiles(id) on delete cascade,
  kendaraan          text not null default 'motor',
  plat               text,
  status_verifikasi  status_verif not null default 'menunggu',
  aktif              boolean not null default false,
  lokasi_terakhir    geography(point, 4326),
  updated_at         timestamptz not null default now()
);
create index mitra_lokasi_idx on mitra using gist (lokasi_terakhir);

-- ===== Layanan & tarif =====
create table layanan (
  kode           text primary key,            -- ojek, antar, beli, suruh
  nama           text not null,
  tarif_dasar    int  not null,               -- rupiah
  tarif_per_km   int  not null,
  tarif_minimum  int  not null,
  aktif          boolean not null default true
);

insert into layanan (kode, nama, tarif_dasar, tarif_per_km, tarif_minimum) values
  ('ojek',  'Ojek',         5000, 3000, 10000),
  ('antar', 'Antar Barang', 5000, 3000, 10000),
  ('beli',  'Titip Beli',   7000, 3000, 12000),
  ('suruh', 'Suruh Bebas',  7000, 3000, 12000);
-- Angka di atas hanya contoh: sesuaikan dengan tarif lokal.

-- ===== Order =====
create table orders (
  id              uuid primary key default gen_random_uuid(),
  pelanggan_id    uuid not null references profiles(id),
  mitra_id        uuid references mitra(profile_id),
  layanan         text not null references layanan(kode),
  titik_jemput    geography(point, 4326) not null,
  alamat_jemput   text,                       -- patokan: "depan gereja ..."
  titik_tujuan    geography(point, 4326),
  alamat_tujuan   text,
  catatan         text,                       -- isi untuk titip beli / suruh bebas
  jarak_km        numeric(6,2),
  tarif           int,
  status          status_order not null default 'menunggu',
  wilayah_id      int references wilayah(id),
  dibuat_at       timestamptz not null default now(),
  selesai_at      timestamptz
);
create index orders_status_idx on orders (status);
create index orders_dibuat_idx on orders (dibuat_at);

create table order_events (
  id        bigserial primary key,
  order_id  uuid not null references orders(id) on delete cascade,
  status    status_order not null,
  oleh      uuid references profiles(id),
  waktu     timestamptz not null default now()
);

create table ratings (
  order_id  uuid not null references orders(id) on delete cascade,
  dari      uuid not null references profiles(id),
  untuk     uuid not null references profiles(id),
  nilai     smallint not null check (nilai between 1 and 5),
  komentar  text,
  primary key (order_id, dari)
);

-- ===== Fungsi: hitung tarif (tanpa API peta berbayar) =====
create or replace function hitung_tarif(p_layanan text, p_jemput geography, p_tujuan geography)
returns table (jarak_km numeric, tarif int)
language sql stable as $$
  select
    round((st_distance(p_jemput, p_tujuan) / 1000.0 * 1.3)::numeric, 2) as jarak_km,  -- x1.3: perkiraan jalan berliku
    greatest(l.tarif_minimum,
             l.tarif_dasar + ceil(st_distance(p_jemput, p_tujuan) / 1000.0 * 1.3 * l.tarif_per_km)::int) as tarif
  from layanan l where l.kode = p_layanan;
$$;

-- ===== Fungsi: cari mitra terdekat yang aktif (Tahap 2) =====
create or replace function mitra_terdekat(p_titik geography, p_radius_m int default 5000, p_batas int default 5)
returns table (profile_id uuid, nama text, jarak_m double precision)
language sql stable as $$
  select m.profile_id, p.nama, st_distance(m.lokasi_terakhir, p_titik) as jarak_m
  from mitra m join profiles p on p.id = m.profile_id
  where m.aktif and m.status_verifikasi = 'disetujui'
    and m.lokasi_terakhir is not null
    and st_dwithin(m.lokasi_terakhir, p_titik, p_radius_m)
    and m.updated_at > now() - interval '10 minutes'
  order by jarak_m
  limit p_batas;
$$;

-- ===== Catat setiap perubahan status order =====
create or replace function set_selesai_at() returns trigger
language plpgsql as $$
begin
  if new.status = 'selesai' and new.selesai_at is null then
    new.selesai_at := now();
  end if;
  return new;
end $$;

create trigger orders_selesai_trg
  before insert or update on orders
  for each row execute function set_selesai_at();

create or replace function catat_status_order() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' or new.status is distinct from old.status then
    insert into order_events (order_id, status, oleh) values (new.id, new.status, auth.uid());
  end if;
  return null;
end $$;

create trigger orders_status_trg
  after insert or update on orders
  for each row execute function catat_status_order();

-- ===== Row Level Security =====
create or replace function is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from profiles where id = auth.uid() and peran = 'admin');
$$;

alter table profiles     enable row level security;
alter table mitra        enable row level security;
alter table layanan      enable row level security;
alter table orders       enable row level security;
alter table order_events enable row level security;
alter table ratings      enable row level security;
alter table wilayah      enable row level security;

-- profiles
create policy "lihat profil sendiri / admin" on profiles for select using (id = auth.uid() or is_admin());
create policy "buat profil sendiri"          on profiles for insert with check (id = auth.uid() and peran <> 'admin');
create policy "ubah profil sendiri"          on profiles for update using (id = auth.uid() or is_admin());

-- mitra
create policy "mitra lihat diri / admin"   on mitra for select using (profile_id = auth.uid() or is_admin());
create policy "mitra daftar"               on mitra for insert with check (profile_id = auth.uid());
create policy "mitra ubah lokasi & aktif"  on mitra for update using (profile_id = auth.uid() or is_admin());

-- layanan & wilayah: semua boleh baca, hanya admin ubah
create policy "baca layanan" on layanan for select using (true);
create policy "admin layanan" on layanan for all using (is_admin()) with check (is_admin());
create policy "baca wilayah" on wilayah for select using (true);
create policy "admin wilayah" on wilayah for all using (is_admin()) with check (is_admin());

-- orders
create policy "lihat order terkait" on orders for select
  using (pelanggan_id = auth.uid() or mitra_id = auth.uid() or is_admin());
create policy "pelanggan buat order" on orders for insert
  with check (pelanggan_id = auth.uid());
create policy "pihak terkait ubah order" on orders for update
  using (pelanggan_id = auth.uid() or mitra_id = auth.uid() or is_admin());

-- order_events
create policy "lihat jejak order" on order_events for select using (
  is_admin() or exists (select 1 from orders o where o.id = order_id
                        and (o.pelanggan_id = auth.uid() or o.mitra_id = auth.uid())));

-- ratings
create policy "lihat rating"  on ratings for select using (dari = auth.uid() or untuk = auth.uid() or is_admin());
create policy "beri rating"   on ratings for insert with check (dari = auth.uid());

-- ===== Realtime: posisi mitra & status order =====
alter publication supabase_realtime add table orders, mitra;
