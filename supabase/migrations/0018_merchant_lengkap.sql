-- Jasa Suruh Nagi — 0018: Aplikasi merchant lengkap
--   * Stok menu (opsional). Stok berkurang saat dipesan; habis → menu otomatis "Habis".
--   * Estimasi waktu siap, kode pengambilan 4 digit untuk serah terima ke kurir.
--   * Kurir memasukkan kode di aplikasi mitra (atau toko menekan "Konfirmasi diambil kurir").
--   * Pesanan baru yang tidak dijawab toko dalam 5 menit dibatalkan otomatis.
--   * Data kurir lengkap untuk toko (foto, motor, rating, posisi) + riwayat & laporan per periode.

-- ===== Kolom baru =====
alter table public.menu
  add column if not exists stok int check (stok is null or stok between 0 and 99999);

alter table public.orders
  add column if not exists kode_ambil     text check (kode_ambil ~ '^[0-9]{4}$'),
  add column if not exists estimasi_menit int  check (estimasi_menit between 1 and 240),
  add column if not exists diproses_at    timestamptz,
  add column if not exists siap_at        timestamptz,
  add column if not exists diambil_at     timestamptz;

-- Batas waktu toko menjawab pesanan baru
create or replace function public._batas_jawab_toko() returns interval
language sql immutable as $$ select interval '5 minutes' $$;

-- Kembalikan stok menu dari sebuah pesanan (dipakai saat ditolak / dibatalkan sebelum diproses).
create or replace function public._kembalikan_stok(p_order uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  update menu mn
     set stok = mn.stok + i.jumlah,
         tersedia = true
    from (select menu_id, sum(jumlah)::int jumlah from order_item where order_id = p_order group by menu_id) i
   where mn.id = i.menu_id and mn.stok is not null;
end $$;
revoke all on function public._kembalikan_stok(uuid) from public, anon, authenticated;

-- ===== Pelanggan: pesan makanan (sekarang memeriksa & mengurangi stok) =====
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

  for it in select * from jsonb_array_elements(p_items) loop
    select * into mn from menu where id = (it->>'menu_id')::bigint and merchant_id = p_merchant for update;
    if not found then raise exception 'Menu tidak ditemukan'; end if;
    if not mn.tersedia then raise exception 'Menu "%" sedang habis', mn.nama; end if;
    if coalesce((it->>'jumlah')::int, 0) not between 1 and 50 then raise exception 'Jumlah tidak valid'; end if;
    if mn.stok is not null and mn.stok < (it->>'jumlah')::int then
      raise exception 'Stok "%" tinggal %', mn.nama, mn.stok;
    end if;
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

  -- kurangi stok
  update menu mu
     set stok = mu.stok - i.jumlah,
         tersedia = (mu.stok - i.jumlah) > 0
    from (select menu_id, sum(jumlah)::int jumlah from order_item where order_id = v_id group by menu_id) i
   where mu.id = i.menu_id and mu.stok is not null;

  select nama into v_nama from profiles where id = auth.uid();
  perform _kirim_notif(m.pemilik_id, 'merchant',
    'Pesanan baru · Rp' || replace(to_char(v_total, 'FM999,999,999'), ',', '.'),
    v_jumlah || ' item untuk ' || coalesce(v_nama, 'pelanggan') || '. Terima dalam 5 menit.',
    jsonb_build_object('jenis', 'pesanan', 'order_id', v_id::text));
  return v_id;
end $$;

-- ===== Merchant: terima (dengan estimasi) / siap / tolak / serahkan =====
drop function if exists public.merchant_proses(uuid);
drop function if exists public.merchant_proses(uuid, int);
create function public.merchant_proses(p_order uuid, p_menit int default 15) returns void
language plpgsql security definer set search_path = public as $$
declare o orders;
begin
  select * into o from orders where id = p_order for update;
  if not found or not is_pemilik_merchant(o.merchant_id) then raise exception 'Pesanan bukan milik toko Anda'; end if;
  if o.status <> 'menunggu' or o.status_merchant <> 'baru' then raise exception 'Pesanan sudah diproses atau dibatalkan'; end if;
  update orders
     set status_merchant = 'diproses',
         estimasi_menit = least(greatest(coalesce(p_menit, 15), 1), 240),
         diproses_at = now(),
         kode_ambil = lpad((floor(random() * 10000))::int::text, 4, '0')
   where id = p_order;
  perform _kirim_notif(o.pelanggan_id, 'pelanggan', 'Pesanan diterima toko',
    'Makanan sedang disiapkan (± ' || least(greatest(coalesce(p_menit, 15), 1), 240) || ' menit). Kami carikan mitra pengantar.',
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
  update orders set status_merchant = 'siap', siap_at = now() where id = p_order;
  if o.mitra_id is not null then
    perform _kirim_notif(o.mitra_id, 'mitra', 'Makanan siap diambil',
      'Silakan ambil pesanan di toko. Minta kode pengambilan ke kasir.',
      jsonb_build_object('jenis', 'siap', 'order_id', o.id::text));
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
  perform _kembalikan_stok(p_order);
  perform _kirim_notif(o.pelanggan_id, 'pelanggan', 'Pesanan ditolak toko',
    coalesce('Alasan: ' || nullif(btrim(p_alasan), ''), 'Toko tidak bisa memproses pesanan Anda.'),
    jsonb_build_object('jenis', 'status', 'order_id', o.id::text, 'status', 'batal'));
end $$;

-- Toko menyerahkan makanan ke kurir (tanpa kode, bila kurir tidak bisa memasukkan kode).
create or replace function public.merchant_serahkan(p_order uuid) returns void
language plpgsql security definer set search_path = public as $$
declare o orders;
begin
  select * into o from orders where id = p_order for update;
  if not found or not is_pemilik_merchant(o.merchant_id) then raise exception 'Pesanan bukan milik toko Anda'; end if;
  if o.status <> 'diterima' or o.mitra_id is null then raise exception 'Belum ada kurir yang menjemput pesanan ini'; end if;
  if o.status_merchant not in ('diproses', 'siap') then raise exception 'Pesanan belum diproses'; end if;
  perform set_config('jsn.serah_terima', '1', true);
  update orders set status = 'dijemput', status_merchant = 'siap', siap_at = coalesce(siap_at, now()), diambil_at = now()
   where id = p_order;
  perform set_config('jsn.serah_terima', '', true);
  perform _kirim_notif(o.mitra_id, 'mitra', 'Makanan diserahkan',
    'Toko menandai makanan sudah Anda ambil. Silakan antar ke pelanggan.',
    jsonb_build_object('jenis', 'diambil', 'order_id', o.id::text));
end $$;

-- Kurir mengambil makanan dengan kode 4 digit dari toko.
create or replace function public.mitra_ambil_makanan(p_order uuid, p_kode text) returns void
language plpgsql security definer set search_path = public as $$
declare o orders;
begin
  select * into o from orders where id = p_order and mitra_id = auth.uid() for update;
  if not found then raise exception 'Order bukan milik Anda'; end if;
  if o.layanan <> 'makan' or o.status <> 'diterima' then raise exception 'Order tidak sedang menunggu diambil'; end if;
  if o.kode_ambil is null or btrim(coalesce(p_kode, '')) <> o.kode_ambil then
    raise exception 'Kode pengambilan salah. Minta kode 4 digit ke toko.';
  end if;
  perform set_config('jsn.serah_terima', '1', true);
  update orders set status = 'dijemput', status_merchant = 'siap', siap_at = coalesce(siap_at, now()), diambil_at = now()
   where id = p_order;
  perform set_config('jsn.serah_terima', '', true);
end $$;

-- Mitra: order makanan tidak bisa ditandai "dijemput" tanpa kode / konfirmasi toko.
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
  if o.layanan = 'makan' and p_status = 'dijemput' and o.kode_ambil is not null then
    raise exception 'Masukkan kode pengambilan 4 digit dari toko';
  end if;

  if p_status = 'menunggu' then
    update orders set status = 'menunggu', mitra_id = null where id = p_order;
    perform tawarkan_berikutnya(p_order);
  else
    update orders set status = p_status where id = p_order;
  end if;
end $$;

-- ===== Batal otomatis bila toko tidak menjawab =====
create or replace function public._batal_pesanan_diabaikan() returns int
language plpgsql security definer set search_path = public as $$
declare
  r record;
  n int := 0;
begin
  for r in
    select id, pelanggan_id from orders
     where layanan = 'makan' and status = 'menunggu' and status_merchant = 'baru'
       and dibuat_at < now() - _batas_jawab_toko()
     for update skip locked
  loop
    update orders set status = 'batal', status_merchant = 'ditolak',
                      alasan_merchant = 'Toko tidak merespons dalam 5 menit'
     where id = r.id;
    perform _kembalikan_stok(r.id);
    perform _kirim_notif(r.pelanggan_id, 'pelanggan', 'Pesanan dibatalkan',
      'Toko belum merespons dalam 5 menit. Silakan pesan di toko lain.',
      jsonb_build_object('jenis', 'status', 'order_id', r.id::text, 'status', 'batal'));
    n := n + 1;
  end loop;
  return n;
end $$;
revoke all on function public._batal_pesanan_diabaikan() from public, anon, authenticated;

create or replace function public.proses_tawaran() returns integer
language plpgsql security definer set search_path = public as $$
declare
  r record;
  n int := 0;
begin
  perform _batal_pesanan_diabaikan();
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

-- ===== Daftar pesanan untuk toko =====
drop function if exists public.pesanan_merchant();
create function public.pesanan_merchant()
returns table (
  order_id uuid, status status_order, status_merchant text, dibuat_at timestamptz, selesai_at timestamptz,
  total_makanan int, tarif int, catatan text, alamat_tujuan text, alasan_merchant text,
  kode_ambil text, estimasi_menit int, diproses_at timestamptz, siap_at timestamptz, diambil_at timestamptz,
  batas_jawab timestamptz,
  pelanggan_nama text, pelanggan_foto text,
  mitra_nama text, mitra_hp text, mitra_plat text, mitra_merk text, mitra_warna text, mitra_foto text,
  mitra_rating numeric, mitra_jumlah_order int,
  mitra_lat double precision, mitra_lng double precision, mitra_lokasi_at timestamptz,
  items jsonb
)
language sql stable security definer set search_path = public as $$
  select o.id, o.status, o.status_merchant, o.dibuat_at, o.selesai_at,
         o.total_makanan, o.tarif, o.catatan, o.alamat_tujuan, o.alasan_merchant,
         -- kode hanya untuk pesanan yang masih menunggu diambil
         case when o.status in ('menunggu', 'diterima') then o.kode_ambil end,
         o.estimasi_menit, o.diproses_at, o.siap_at, o.diambil_at,
         o.dibuat_at + _batas_jawab_toko(),
         pp.nama, pp.foto_url,
         pm.nama, pm.no_hp, mt.plat, mt.merk_kendaraan, mt.warna_kendaraan, pm.foto_url,
         (select round(avg(r.nilai), 1) from ratings r where r.untuk = o.mitra_id),
         (select count(*)::int from orders x where x.mitra_id = o.mitra_id and x.status = 'selesai'),
         case when o.status = 'diterima' then st_y(mt.lokasi_terakhir::geometry) end,
         case when o.status = 'diterima' then st_x(mt.lokasi_terakhir::geometry) end,
         case when o.status = 'diterima' then mt.updated_at end,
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

-- Riwayat & laporan toko untuk periode tertentu (maks. 1000 pesanan)
create or replace function public.riwayat_merchant(p_dari timestamptz, p_sampai timestamptz)
returns table (
  order_id uuid, status status_order, status_merchant text, dibuat_at timestamptz, selesai_at timestamptz,
  total_makanan int, catatan text, alasan_merchant text, pelanggan_nama text, mitra_nama text, items jsonb
)
language sql stable security definer set search_path = public as $$
  select o.id, o.status, o.status_merchant, o.dibuat_at, o.selesai_at, o.total_makanan, o.catatan, o.alasan_merchant,
         pp.nama, pm.nama,
         coalesce((select jsonb_agg(jsonb_build_object('nama', i.nama, 'harga', i.harga, 'jumlah', i.jumlah, 'catatan', i.catatan)
                                    order by i.id)
                     from order_item i where i.order_id = o.id), '[]'::jsonb)
    from orders o
    join merchant m on m.id = o.merchant_id and m.pemilik_id = auth.uid()
    join profiles pp on pp.id = o.pelanggan_id
    left join profiles pm on pm.id = o.mitra_id
   where o.dibuat_at >= p_dari and o.dibuat_at < p_sampai
   order by o.dibuat_at desc
   limit 1000;
$$;

-- ===== Hak akses =====
revoke all on function public.merchant_proses(uuid, int) from public, anon;
revoke all on function public.merchant_serahkan(uuid) from public, anon;
revoke all on function public.mitra_ambil_makanan(uuid, text) from public, anon;
revoke all on function public.pesanan_merchant() from public, anon;
revoke all on function public.riwayat_merchant(timestamptz, timestamptz) from public, anon;
grant execute on function public.merchant_proses(uuid, int) to authenticated;
grant execute on function public.merchant_serahkan(uuid) to authenticated;
grant execute on function public.mitra_ambil_makanan(uuid, text) to authenticated;
grant execute on function public.pesanan_merchant() to authenticated;
grant execute on function public.riwayat_merchant(timestamptz, timestamptz) to authenticated;
grant execute on function public.pesan_makanan(uuid, jsonb, geography, text, text) to authenticated;
grant execute on function public.merchant_siap(uuid) to authenticated;
grant execute on function public.merchant_tolak(uuid, text) to authenticated;
grant execute on function public.ubah_status_mitra(uuid, status_order) to authenticated;
