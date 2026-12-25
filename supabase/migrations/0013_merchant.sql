-- Jasa Suruh Nagi — 0013: Merchant (warung/restoran) & pesan makanan
--
-- Alur:
--   1. Pelanggan memilih toko -> menu -> keranjang -> pesan_makanan()  (status_merchant = 'baru')
--   2. Merchant (aplikasi JSN Merchant): merchant_proses() -> pesanan mulai ditawarkan ke mitra terdekat,
--      lalu merchant_siap() saat makanan siap diambil. Atau merchant_tolak().
--   3. Mitra: diterima (menuju toko) -> dijemput (makanan diambil, mitra menalangi harga makanan)
--      -> dalam_perjalanan -> selesai (pelanggan bayar tunai: ongkir + harga makanan).

-- ===== Layanan baru =====
insert into public.layanan (kode, nama, tarif_dasar, tarif_per_km, tarif_minimum)
values ('makan', 'Makanan', 5000, 2500, 8000)
on conflict (kode) do nothing;

-- ===== Token perangkat untuk aplikasi merchant =====
alter table public.device_tokens drop constraint if exists device_tokens_app_check;
alter table public.device_tokens add constraint device_tokens_app_check
  check (app in ('pelanggan', 'mitra', 'merchant'));

create or replace function public._kirim_notif(p_user uuid, p_app text, p_judul text, p_isi text, p_data jsonb default '{}'::jsonb)
returns void
language plpgsql security definer set search_path = public as $$
declare
  v_url    text := (select nilai from app_rahasia where kunci = 'notif_url');
  v_secret text := (select nilai from app_rahasia where kunci = 'notif_secret');
  v_tokens text[];
begin
  if v_url is null or v_secret is null or p_user is null then return; end if;

  select array_agg(token) into v_tokens
    from device_tokens
   where user_id = p_user and app = p_app
     and updated_at > now() - interval '60 days';
  if v_tokens is null then return; end if;

  perform net.http_post(
    url     := v_url,
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-notif-secret', v_secret),
    body    := jsonb_build_object(
      'tokens', to_jsonb(v_tokens),
      'title',  p_judul,
      'body',   p_isi,
      'data',   p_data,
      'channel', case when p_app in ('mitra', 'merchant') then 'order' else 'status' end
    )
  );
exception when others then
  raise warning 'kirim notif gagal: %', sqlerrm;
end $$;

-- ===== Tabel =====
create table if not exists public.merchant (
  id                 uuid primary key default gen_random_uuid(),
  pemilik_id         uuid not null unique references public.profiles(id),
  nama               text not null check (char_length(nama) between 2 and 60),
  kategori           text not null default 'makanan'
                     check (kategori in ('makanan', 'minuman', 'kue', 'lainnya')),
  deskripsi          text check (char_length(deskripsi) <= 200),
  no_hp              text,
  alamat             text check (char_length(alamat) <= 200),
  lokasi             geography(point, 4326) not null,
  foto               text,                     -- URL publik (bucket "merchant")
  jam_buka           text check (char_length(jam_buka) <= 40),   -- mis. "08.00–21.00"
  buka               boolean not null default false,
  status_verifikasi  status_verif not null default 'menunggu',
  alasan_tolak       text,
  dibuat_at          timestamptz not null default now(),
  updated_at         timestamptz not null default now()
);
create index if not exists merchant_lokasi_idx on public.merchant using gist (lokasi);

create table if not exists public.menu (
  id           bigserial primary key,
  merchant_id  uuid not null references public.merchant(id) on delete cascade,
  nama         text not null check (char_length(nama) between 1 and 60),
  deskripsi    text check (char_length(deskripsi) <= 200),
  harga        int not null check (harga > 0 and harga < 10000000),
  foto         text,
  kategori     text check (char_length(kategori) <= 30),
  tersedia     boolean not null default true,
  urutan       int not null default 0,
  dibuat_at    timestamptz not null default now()
);
create index if not exists menu_merchant_idx on public.menu (merchant_id, urutan);

alter table public.orders
  add column if not exists merchant_id     uuid references public.merchant(id),
  add column if not exists total_makanan   int,
  add column if not exists status_merchant text check (status_merchant in ('baru', 'diproses', 'siap', 'ditolak')),
  add column if not exists alasan_merchant text;
create index if not exists orders_merchant_idx on public.orders (merchant_id, dibuat_at);

create table if not exists public.order_item (
  id        bigserial primary key,
  order_id  uuid not null references public.orders(id) on delete cascade,
  menu_id   bigint references public.menu(id) on delete set null,
  nama      text not null,
  harga     int not null,
  jumlah    int not null check (jumlah between 1 and 50),
  catatan   text check (char_length(catatan) <= 120)
);
create index if not exists order_item_order_idx on public.order_item (order_id);

-- ===== Penjaga =====
create or replace function public.is_pemilik_merchant(p_merchant uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from merchant where id = p_merchant and pemilik_id = auth.uid());
$$;

-- Pemilik tidak bisa menyetujui tokonya sendiri.
create or replace function public._jaga_merchant() returns trigger
language plpgsql set search_path = public as $$
begin
  if auth.uid() is not null and not public.is_admin() then
    if tg_op = 'INSERT' then
      new.pemilik_id := auth.uid();
      new.status_verifikasi := 'menunggu';
      new.alasan_tolak := null;
      new.buka := false;
    else
      new.pemilik_id := old.pemilik_id;
      if coalesce(current_setting('jsn.ajukan_ulang', true), '') <> '1' then
        new.status_verifikasi := old.status_verifikasi;
        new.alasan_tolak := old.alasan_tolak;
      end if;
      if new.status_verifikasi <> 'disetujui' then new.buka := false; end if;
    end if;
  end if;
  new.updated_at := now();
  return new;
end $$;
drop trigger if exists merchant_jaga_trg on public.merchant;
create trigger merchant_jaga_trg before insert or update on public.merchant
  for each row execute function public._jaga_merchant();

-- Order makanan hanya lewat pesan_makanan() (harga dihitung server).
create or replace function public._jaga_order_makanan() returns trigger
language plpgsql set search_path = public as $$
begin
  if (new.layanan = 'makan' or new.merchant_id is not null
      or new.total_makanan is not null or new.status_merchant is not null)
     and auth.uid() is not null and not public.is_admin()
     and coalesce(current_setting('jsn.pesan_makanan', true), '') <> '1' then
    raise exception 'Pesan makanan lewat menu Makanan di aplikasi';
  end if;
  return new;
end $$;
drop trigger if exists orders_jaga_makanan_trg on public.orders;
create trigger orders_jaga_makanan_trg before insert on public.orders
  for each row execute function public._jaga_order_makanan();

-- ===== RLS =====
alter table public.merchant enable row level security;
alter table public.menu enable row level security;
alter table public.order_item enable row level security;

drop policy if exists "merchant: lihat" on public.merchant;
drop policy if exists "merchant: daftar" on public.merchant;
drop policy if exists "merchant: ubah" on public.merchant;
drop policy if exists "merchant: hapus admin" on public.merchant;
create policy "merchant: lihat" on public.merchant for select to authenticated
  using (status_verifikasi = 'disetujui' or pemilik_id = auth.uid() or public.is_admin());
create policy "merchant: daftar" on public.merchant for insert to authenticated
  with check (pemilik_id = auth.uid() or public.is_admin());
create policy "merchant: ubah" on public.merchant for update to authenticated
  using (pemilik_id = auth.uid() or public.is_admin())
  with check (pemilik_id = auth.uid() or public.is_admin());
create policy "merchant: hapus admin" on public.merchant for delete to authenticated
  using (public.is_admin());

drop policy if exists "menu: lihat" on public.menu;
drop policy if exists "menu: kelola" on public.menu;
create policy "menu: lihat" on public.menu for select to authenticated
  using (exists (select 1 from public.merchant m where m.id = merchant_id
                  and (m.status_verifikasi = 'disetujui' or m.pemilik_id = auth.uid()))
         or public.is_admin());
create policy "menu: kelola" on public.menu for all to authenticated
  using (public.is_pemilik_merchant(merchant_id) or public.is_admin())
  with check (public.is_pemilik_merchant(merchant_id) or public.is_admin());

-- Pihak yang boleh melihat isi pesanan: pelanggan, mitra (ditugaskan / sedang ditawari), pemilik toko, admin
create or replace function public._boleh_lihat_order(p_order uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from orders o
     where o.id = p_order
       and (o.pelanggan_id = auth.uid() or o.mitra_id = auth.uid() or is_admin()
            or exists (select 1 from merchant m where m.id = o.merchant_id and m.pemilik_id = auth.uid())
            or exists (select 1 from order_tawaran t
                        where t.order_id = o.id and t.mitra_id = auth.uid() and t.status = 'ditawarkan'))
  );
$$;
revoke all on function public._boleh_lihat_order(uuid) from public, anon;
grant execute on function public._boleh_lihat_order(uuid) to authenticated;

drop policy if exists "order item: lihat" on public.order_item;
create policy "order item: lihat" on public.order_item for select to authenticated
  using (public._boleh_lihat_order(order_id));

-- Merchant boleh membaca pesanan tokonya (juga untuk realtime)
drop policy if exists "order: merchant lihat" on public.orders;
create policy "order: merchant lihat" on public.orders for select to authenticated
  using (merchant_id is not null and public.is_pemilik_merchant(merchant_id));

grant select, insert, update on public.merchant to authenticated;
grant delete on public.merchant to authenticated;
grant select, insert, update, delete on public.menu to authenticated;
grant usage, select on sequence public.menu_id_seq to authenticated;
grant select on public.order_item to authenticated;

-- ===== Penawaran ke mitra: order makanan menunggu toko memproses dulu =====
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
    return null;  -- toko belum menerima pesanan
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

-- ===== Pelanggan: pesan makanan =====
create or replace function public.pesan_makanan(
  p_merchant uuid, p_items jsonb, p_tujuan geography, p_alamat_tujuan text default null, p_catatan text default null)
returns uuid
language plpgsql security definer set search_path = public as $$
declare
  m        merchant;
  it       jsonb;
  mn       menu;
  v_total  int := 0;
  v_jumlah int := 0;
  v_id     uuid;
  v_nama   text;
begin
  if auth.uid() is null then raise exception 'Belum login'; end if;
  select * into m from merchant where id = p_merchant;
  if not found or m.status_verifikasi <> 'disetujui' then raise exception 'Toko tidak ditemukan'; end if;
  if not m.buka then raise exception 'Toko sedang tutup'; end if;
  if m.pemilik_id = auth.uid() then raise exception 'Tidak bisa memesan di toko sendiri'; end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then
    raise exception 'Keranjang kosong';
  end if;
  if jsonb_array_length(p_items) > 30 then raise exception 'Terlalu banyak jenis menu'; end if;

  -- periksa & hitung total dari harga di database
  for it in select * from jsonb_array_elements(p_items) loop
    select * into mn from menu where id = (it->>'menu_id')::bigint and merchant_id = p_merchant;
    if not found then raise exception 'Menu tidak ditemukan'; end if;
    if not mn.tersedia then raise exception 'Menu "%" sedang habis', mn.nama; end if;
    if coalesce((it->>'jumlah')::int, 0) not between 1 and 50 then raise exception 'Jumlah tidak valid'; end if;
    v_total := v_total + mn.harga * (it->>'jumlah')::int;
    v_jumlah := v_jumlah + (it->>'jumlah')::int;
  end loop;

  perform set_config('jsn.pesan_makanan', '1', true);
  insert into orders (pelanggan_id, layanan, titik_jemput, alamat_jemput, titik_tujuan, alamat_tujuan, catatan,
                      merchant_id, total_makanan, status_merchant)
  values (auth.uid(), 'makan', m.lokasi, m.nama || coalesce(' · ' || nullif(m.alamat, ''), ''),
          p_tujuan, nullif(btrim(p_alamat_tujuan), ''), nullif(btrim(p_catatan), ''),
          m.id, v_total, 'baru')
  returning id into v_id;
  perform set_config('jsn.pesan_makanan', '', true);

  insert into order_item (order_id, menu_id, nama, harga, jumlah, catatan)
  select v_id, mn2.id, mn2.nama, mn2.harga, (e->>'jumlah')::int, nullif(left(btrim(e->>'catatan'), 120), '')
    from jsonb_array_elements(p_items) e
    join menu mn2 on mn2.id = (e->>'menu_id')::bigint;

  select nama into v_nama from profiles where id = auth.uid();
  perform _kirim_notif(m.pemilik_id, 'merchant',
    'Pesanan baru · Rp' || replace(to_char(v_total, 'FM999,999,999'), ',', '.'),
    v_jumlah || ' item untuk ' || coalesce(v_nama, 'pelanggan') || '. Buka aplikasi untuk menerima.',
    jsonb_build_object('jenis', 'pesanan', 'order_id', v_id::text));
  return v_id;
end $$;

-- ===== Merchant: proses / siap / tolak =====
create or replace function public.merchant_proses(p_order uuid) returns void
language plpgsql security definer set search_path = public as $$
declare o orders;
begin
  select * into o from orders where id = p_order for update;
  if not found or not is_pemilik_merchant(o.merchant_id) then raise exception 'Pesanan bukan milik toko Anda'; end if;
  if o.status <> 'menunggu' or o.status_merchant <> 'baru' then raise exception 'Pesanan sudah diproses atau dibatalkan'; end if;
  update orders set status_merchant = 'diproses' where id = p_order;
  perform _kirim_notif(o.pelanggan_id, 'pelanggan', 'Pesanan diterima toko',
    'Makanan sedang disiapkan. Kami carikan mitra pengantar.',
    jsonb_build_object('jenis', 'status', 'order_id', o.id::text, 'status', 'menunggu'));
  perform tawarkan_berikutnya(p_order);
end $$;

create or replace function public.merchant_siap(p_order uuid) returns void
language plpgsql security definer set search_path = public as $$
declare o orders;
begin
  select * into o from orders where id = p_order for update;
  if not found or not is_pemilik_merchant(o.merchant_id) then raise exception 'Pesanan bukan milik toko Anda'; end if;
  if o.status_merchant <> 'diproses' or o.status in ('selesai', 'batal') then raise exception 'Pesanan tidak sedang diproses'; end if;
  update orders set status_merchant = 'siap' where id = p_order;
  if o.mitra_id is not null then
    perform _kirim_notif(o.mitra_id, 'mitra', 'Makanan siap diambil',
      'Silakan ambil pesanan di toko.', jsonb_build_object('jenis', 'siap', 'order_id', o.id::text));
  end if;
end $$;

create or replace function public.merchant_tolak(p_order uuid, p_alasan text) returns void
language plpgsql security definer set search_path = public as $$
declare o orders;
begin
  select * into o from orders where id = p_order for update;
  if not found or not is_pemilik_merchant(o.merchant_id) then raise exception 'Pesanan bukan milik toko Anda'; end if;
  if o.status_merchant <> 'baru' or o.status <> 'menunggu' then
    raise exception 'Pesanan yang sudah diproses tidak bisa ditolak. Hubungi admin.';
  end if;
  update orders set status_merchant = 'ditolak', alasan_merchant = nullif(btrim(p_alasan), ''), status = 'batal'
   where id = p_order;
end $$;

-- Pelanggan membatalkan: makanan yang sudah diproses toko tidak bisa dibatalkan dari aplikasi.
create or replace function public.batalkan_order(p_order uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  o orders;
begin
  select * into o from orders where id = p_order and pelanggan_id = auth.uid() for update;
  if not found or o.status not in ('menunggu', 'diterima') then
    raise exception 'Pesanan tidak bisa dibatalkan (sudah dijemput, selesai, atau bukan milik Anda)';
  end if;
  if o.layanan = 'makan' and o.status_merchant in ('diproses', 'siap') then
    raise exception 'Makanan sudah disiapkan toko. Hubungi toko atau admin untuk membatalkan.';
  end if;
  update orders set status = 'batal' where id = p_order;
end $$;

-- Notifikasi ke merchant saat mitra ditugaskan / makanan diambil / pesanan batal
create or replace function public._notif_merchant() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  v_pemilik uuid;
  v_mitra text;
begin
  if new.merchant_id is null or new.status is not distinct from old.status then return null; end if;
  select pemilik_id into v_pemilik from merchant where id = new.merchant_id;
  if v_pemilik is null or auth.uid() is not distinct from v_pemilik then return null; end if;
  select nama into v_mitra from profiles where id = new.mitra_id;
  if new.status = 'diterima' then
    perform _kirim_notif(v_pemilik, 'merchant', 'Mitra menuju toko',
      coalesce(v_mitra, 'Mitra') || ' akan mengambil pesanan.', jsonb_build_object('jenis', 'mitra', 'order_id', new.id::text));
  elsif new.status = 'dijemput' then
    perform _kirim_notif(v_pemilik, 'merchant', 'Pesanan diambil',
      'Pesanan sudah diambil ' || coalesce(v_mitra, 'mitra') || '.', jsonb_build_object('jenis', 'diambil', 'order_id', new.id::text));
  elsif new.status = 'batal' then
    perform _kirim_notif(v_pemilik, 'merchant', 'Pesanan dibatalkan',
      'Pesanan dibatalkan.', jsonb_build_object('jenis', 'batal', 'order_id', new.id::text));
  end if;
  return null;
end $$;
drop trigger if exists orders_notif_merchant_trg on public.orders;
create trigger orders_notif_merchant_trg after update on public.orders
  for each row execute function public._notif_merchant();

-- ===== Daftar untuk aplikasi =====
-- Toko di sekitar pelanggan (15 km), yang buka lebih dulu
create or replace function public.merchant_sekitar(p_lat double precision, p_lng double precision)
returns table (id uuid, nama text, kategori text, deskripsi text, foto text, alamat text, jam_buka text,
               buka boolean, jarak_m double precision, lat double precision, lng double precision,
               rating_rata numeric, jumlah_pesanan int)
language sql stable security definer set search_path = public as $$
  select m.id, m.nama, m.kategori, m.deskripsi, m.foto, m.alamat, m.jam_buka, m.buka,
         st_distance(m.lokasi, st_setsrid(st_makepoint(p_lng, p_lat), 4326)::geography),
         st_y(m.lokasi::geometry), st_x(m.lokasi::geometry),
         null::numeric,
         (select count(*)::int from orders o where o.merchant_id = m.id and o.status = 'selesai')
    from merchant m
   where m.status_verifikasi = 'disetujui'
     and st_dwithin(m.lokasi, st_setsrid(st_makepoint(p_lng, p_lat), 4326)::geography, 15000)
   order by m.buka desc, 9
   limit 50;
$$;

-- Pesanan toko saya (aktif + 2 hari terakhir)
create or replace function public.pesanan_merchant()
returns table (order_id uuid, status status_order, status_merchant text, dibuat_at timestamptz,
               total_makanan int, tarif int, catatan text, alamat_tujuan text,
               pelanggan_nama text, mitra_nama text, mitra_hp text, mitra_plat text, items jsonb)
language sql stable security definer set search_path = public as $$
  select o.id, o.status, o.status_merchant, o.dibuat_at, o.total_makanan, o.tarif, o.catatan, o.alamat_tujuan,
         pp.nama, pm.nama, pm.no_hp, mt.plat,
         coalesce((select jsonb_agg(jsonb_build_object('nama', i.nama, 'harga', i.harga, 'jumlah', i.jumlah, 'catatan', i.catatan)
                                    order by i.id)
                     from order_item i where i.order_id = o.id), '[]'::jsonb)
    from orders o
    join merchant m on m.id = o.merchant_id and m.pemilik_id = auth.uid()
    join profiles pp on pp.id = o.pelanggan_id
    left join profiles pm on pm.id = o.mitra_id
    left join mitra mt on mt.profile_id = o.mitra_id
   where o.status not in ('selesai', 'batal') or o.dibuat_at > now() - interval '2 days'
   order by o.dibuat_at desc
   limit 100;
$$;

-- Mitra: info toko & talangan pada tawaran / order aktif
drop function if exists public.tawaran_saya();
create function public.tawaran_saya()
returns table (
  tawaran_id bigint, order_id uuid, layanan text, alamat_jemput text, alamat_tujuan text,
  catatan text, tarif int, jarak_km numeric,
  jemput_lat double precision, jemput_lng double precision,
  tujuan_lat double precision, tujuan_lng double precision,
  jarak_ke_jemput_m double precision, kedaluwarsa_at timestamptz,
  merchant_nama text, total_makanan int
)
language sql stable security definer set search_path = public as $$
  select t.id, o.id, o.layanan, o.alamat_jemput, o.alamat_tujuan, o.catatan, o.tarif, o.jarak_km,
         st_y(o.titik_jemput::geometry), st_x(o.titik_jemput::geometry),
         st_y(o.titik_tujuan::geometry), st_x(o.titik_tujuan::geometry),
         st_distance(m.lokasi_terakhir, o.titik_jemput),
         t.kedaluwarsa_at, mc.nama, o.total_makanan
    from order_tawaran t
    join orders o on o.id = t.order_id
    join mitra m  on m.profile_id = t.mitra_id
    left join merchant mc on mc.id = o.merchant_id
   where t.mitra_id = auth.uid() and t.status = 'ditawarkan' and t.kedaluwarsa_at > now()
     and o.status = 'menunggu'
   order by t.dibuat_at;
$$;

drop function if exists public.order_aktif_mitra();
create function public.order_aktif_mitra()
returns table (
  order_id uuid, layanan text, status status_order, alamat_jemput text, alamat_tujuan text,
  catatan text, tarif int, jarak_km numeric,
  jemput_lat double precision, jemput_lng double precision,
  tujuan_lat double precision, tujuan_lng double precision,
  pelanggan_nama text, pelanggan_hp text, dibuat_at timestamptz,
  merchant_nama text, merchant_hp text, total_makanan int, status_merchant text, items jsonb
)
language sql stable security definer set search_path = public as $$
  select o.id, o.layanan, o.status, o.alamat_jemput, o.alamat_tujuan, o.catatan, o.tarif, o.jarak_km,
         st_y(o.titik_jemput::geometry), st_x(o.titik_jemput::geometry),
         st_y(o.titik_tujuan::geometry), st_x(o.titik_tujuan::geometry),
         p.nama, p.no_hp, o.dibuat_at,
         mc.nama, mc.no_hp, o.total_makanan, o.status_merchant,
         case when o.merchant_id is null then null else
           coalesce((select jsonb_agg(jsonb_build_object('nama', i.nama, 'jumlah', i.jumlah, 'catatan', i.catatan) order by i.id)
                       from order_item i where i.order_id = o.id), '[]'::jsonb) end
    from orders o
    join profiles p on p.id = o.pelanggan_id
    left join merchant mc on mc.id = o.merchant_id
   where o.mitra_id = auth.uid() and o.status in ('diterima', 'dijemput', 'dalam_perjalanan')
   order by o.dibuat_at;
$$;

-- ===== Admin: verifikasi toko =====
create or replace function public.verifikasi_merchant(p_merchant uuid, p_status status_verif, p_alasan text default null)
returns void
language plpgsql security definer set search_path = public as $$
declare v_pemilik uuid;
begin
  if not is_admin() then raise exception 'Hanya admin'; end if;
  if p_status = 'ditolak' and coalesce(btrim(p_alasan), '') = '' then raise exception 'Tuliskan alasan penolakan'; end if;
  update merchant
     set status_verifikasi = p_status,
         alasan_tolak = case when p_status = 'ditolak' then btrim(p_alasan) end,
         buka = case when p_status = 'disetujui' then buka else false end
   where id = p_merchant
   returning pemilik_id into v_pemilik;
  if v_pemilik is null then raise exception 'Toko tidak ditemukan'; end if;
  if p_status = 'disetujui' then
    perform _kirim_notif(v_pemilik, 'merchant', 'Toko Anda disetujui 🎉',
      'Lengkapi menu lalu tekan "Buka toko" untuk mulai menerima pesanan.', jsonb_build_object('jenis', 'verifikasi'));
  elsif p_status = 'ditolak' then
    perform _kirim_notif(v_pemilik, 'merchant', 'Pendaftaran toko perlu diperbaiki',
      'Alasan: ' || btrim(p_alasan), jsonb_build_object('jenis', 'verifikasi'));
  end if;
end $$;

-- Pemilik mengajukan ulang setelah ditolak
create or replace function public.ajukan_ulang_merchant() returns void
language plpgsql security definer set search_path = public as $$
begin
  perform set_config('jsn.ajukan_ulang', '1', true);
  update merchant set status_verifikasi = 'menunggu', alasan_tolak = null, buka = false
   where pemilik_id = auth.uid() and status_verifikasi = 'ditolak';
  perform set_config('jsn.ajukan_ulang', '', true);
end $$;

-- ===== Hak akses fungsi =====
revoke all on function public.pesan_makanan(uuid, jsonb, geography, text, text) from public, anon;
revoke all on function public.merchant_proses(uuid) from public, anon;
revoke all on function public.merchant_siap(uuid) from public, anon;
revoke all on function public.merchant_tolak(uuid, text) from public, anon;
revoke all on function public.merchant_sekitar(double precision, double precision) from public, anon;
revoke all on function public.pesanan_merchant() from public, anon;
revoke all on function public.tawaran_saya() from public, anon;
revoke all on function public.order_aktif_mitra() from public, anon;
revoke all on function public.verifikasi_merchant(uuid, status_verif, text) from public, anon;
revoke all on function public.ajukan_ulang_merchant() from public, anon;
revoke all on function public.is_pemilik_merchant(uuid) from public, anon;
grant execute on function public.pesan_makanan(uuid, jsonb, geography, text, text) to authenticated;
grant execute on function public.merchant_proses(uuid) to authenticated;
grant execute on function public.merchant_siap(uuid) to authenticated;
grant execute on function public.merchant_tolak(uuid, text) to authenticated;
grant execute on function public.merchant_sekitar(double precision, double precision) to authenticated;
grant execute on function public.pesanan_merchant() to authenticated;
grant execute on function public.tawaran_saya() to authenticated;
grant execute on function public.order_aktif_mitra() to authenticated;
grant execute on function public.verifikasi_merchant(uuid, status_verif, text) to authenticated;
grant execute on function public.ajukan_ulang_merchant() to authenticated;
grant execute on function public.is_pemilik_merchant(uuid) to authenticated;

-- Realtime: aplikasi merchant mendengarkan perubahan pesanan & item
do $$ begin
  alter publication supabase_realtime add table public.merchant;
exception when others then null; end $$;

-- ===== Penyimpanan foto toko & menu (publik, folder milik pengguna) =====
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('merchant', 'merchant', true, 2097152, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update
  set public = true, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "merchant foto: unggah" on storage.objects;
drop policy if exists "merchant foto: ganti" on storage.objects;
drop policy if exists "merchant foto: hapus" on storage.objects;
create policy "merchant foto: unggah" on storage.objects for insert to authenticated
  with check (bucket_id = 'merchant' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "merchant foto: ganti" on storage.objects for update to authenticated
  using (bucket_id = 'merchant' and (storage.foldername(name))[1] = auth.uid()::text)
  with check (bucket_id = 'merchant' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "merchant foto: hapus" on storage.objects for delete to authenticated
  using (bucket_id = 'merchant' and ((storage.foldername(name))[1] = auth.uid()::text or public.is_admin()));

-- ===== Hapus akun: tutup toko milik pengguna =====
create or replace function public._siapkan_hapus_akun(p_user uuid) returns void
language plpgsql security definer set search_path = public as $$
declare v_peran peran_pengguna;
begin
  select peran into v_peran from profiles where id = p_user;
  if not found then raise exception 'Akun tidak ditemukan'; end if;
  if v_peran = 'admin' then
    raise exception 'Akun admin tidak bisa dihapus dari aplikasi. Ubah perannya dulu di Supabase.';
  end if;

  if exists (
    select 1 from orders o
     where (o.pelanggan_id = p_user or o.mitra_id = p_user
            or o.merchant_id in (select id from merchant where pemilik_id = p_user))
       and o.status in ('menunggu', 'diterima', 'dijemput', 'dalam_perjalanan')
  ) then
    raise exception 'Masih ada order yang berjalan. Selesaikan atau batalkan dulu, lalu coba lagi.';
  end if;

  delete from device_tokens where user_id = p_user;
  update order_tawaran set kedaluwarsa_at = now()
   where mitra_id = p_user and status = 'ditawarkan';

  perform set_config('jsn.ajukan_ulang', '1', true);
  update mitra
     set aktif = false, plat = null, lokasi_terakhir = null,
         foto_diri = null, foto_ktp = null, foto_sim = null, foto_kendaraan = null,
         status_verifikasi = 'ditolak', alasan_tolak = 'Akun dihapus oleh pengguna',
         updated_at = now()
   where profile_id = p_user;
  update merchant
     set buka = false, status_verifikasi = 'ditolak', alasan_tolak = 'Akun dihapus oleh pengguna', no_hp = null
   where pemilik_id = p_user;
  perform set_config('jsn.ajukan_ulang', '', true);

  update menu set tersedia = false where merchant_id in (select id from merchant where pemilik_id = p_user);
  update ratings set komentar = null where dari = p_user;
  update profiles set nama = 'Pengguna dihapus', no_hp = null, foto_url = null where id = p_user;
end $$;
revoke all on function public._siapkan_hapus_akun(uuid) from public, anon, authenticated;
grant execute on function public._siapkan_hapus_akun(uuid) to service_role;

-- Fungsi trigger tidak perlu bisa dipanggil langsung lewat API
revoke all on function public._notif_merchant() from public, anon, authenticated;
revoke all on function public._jaga_merchant() from public, anon, authenticated;
revoke all on function public._jaga_order_makanan() from public, anon, authenticated;
