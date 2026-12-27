-- Jasa Suruh Nagi — 0019: Makanan lengkap (gaya aplikasi pesan-antar besar)
--   * Ulasan & rating toko dari pelanggan (+ balasan toko)
--   * Ambil sendiri (pickup): tanpa kurir & ongkir, serah terima dengan kode 4 digit
--   * Promo toko (diskon %), harga coret per menu, menu rekomendasi
--   * Varian / tambahan menu (mis. level pedas, ekstra telur) dengan harga tambahan
--   * Jenis masakan toko, toko favorit, alat makan, catatan alamat, "jika menu habis"

-- ===================== Kolom baru =====================
create or replace function public._opsi_menu_valid(j jsonb) returns boolean
language plpgsql immutable as $$
declare g jsonb; p jsonb;
begin
  if j is null then return true; end if;
  if jsonb_typeof(j) <> 'array' or jsonb_array_length(j) > 5 then return false; end if;
  for g in select * from jsonb_array_elements(j) loop
    if jsonb_typeof(g) <> 'object'
       or char_length(coalesce(g->>'nama', '')) not between 1 and 40
       or jsonb_typeof(g->'pilihan') is distinct from 'array'
       or jsonb_array_length(g->'pilihan') not between 1 and 15
       or coalesce((g->>'maks')::int, 1) not between 1 and 15
       or jsonb_typeof(coalesce(g->'wajib', 'false'::jsonb)) <> 'boolean' then
      return false;
    end if;
    for p in select * from jsonb_array_elements(g->'pilihan') loop
      if jsonb_typeof(p) <> 'object'
         or char_length(coalesce(p->>'nama', '')) not between 1 and 40
         or coalesce((p->>'harga')::int, 0) not between 0 and 1000000 then
        return false;
      end if;
    end loop;
  end loop;
  return true;
exception when others then
  return false;
end $$;

alter table public.merchant
  add column if not exists jenis_masakan text[] not null default '{}'
    check (cardinality(jenis_masakan) <= 5),
  add column if not exists diskon_persen int not null default 0 check (diskon_persen between 0 and 90),
  add column if not exists promo_teks text check (char_length(promo_teks) <= 60),
  add column if not exists bisa_ambil boolean not null default true;

alter table public.menu
  add column if not exists harga_coret int check (harga_coret is null or harga_coret between 1 and 10000000),
  add column if not exists rekomendasi boolean not null default false,
  add column if not exists opsi jsonb not null default '[]'::jsonb check (public._opsi_menu_valid(opsi));

alter table public.order_item
  add column if not exists opsi jsonb not null default '[]'::jsonb;

alter table public.orders
  add column if not exists metode text not null default 'antar' check (metode in ('antar', 'ambil')),
  add column if not exists alat_makan boolean not null default false,
  add column if not exists jika_habis text check (jika_habis in ('hubungi', 'batalkan')),
  add column if not exists catatan_alamat text check (char_length(catatan_alamat) <= 120);

-- ===================== Ulasan toko =====================
create table if not exists public.ulasan_toko (
  order_id     uuid primary key references public.orders(id) on delete cascade,
  merchant_id  uuid not null references public.merchant(id) on delete cascade,
  pelanggan_id uuid not null references public.profiles(id) on delete cascade,
  nilai        smallint not null check (nilai between 1 and 5),
  komentar     text check (char_length(komentar) <= 300),
  balasan      text check (char_length(balasan) <= 300),
  dibuat_at    timestamptz not null default now(),
  dibalas_at   timestamptz
);
create index if not exists ulasan_toko_merchant_idx on public.ulasan_toko (merchant_id, dibuat_at desc);
alter table public.ulasan_toko enable row level security;
drop policy if exists "ulasan toko: lihat sendiri" on public.ulasan_toko;
create policy "ulasan toko: lihat sendiri" on public.ulasan_toko for select to authenticated
  using (pelanggan_id = auth.uid() or public.is_pemilik_merchant(merchant_id) or public.is_admin());
-- tulis & balas hanya lewat fungsi (ulas_toko, balas_ulasan)

-- ===================== Toko favorit =====================
create table if not exists public.favorit_toko (
  pelanggan_id uuid not null references public.profiles(id) on delete cascade,
  merchant_id  uuid not null references public.merchant(id) on delete cascade,
  dibuat_at    timestamptz not null default now(),
  primary key (pelanggan_id, merchant_id)
);
alter table public.favorit_toko enable row level security;
drop policy if exists "favorit: milik sendiri" on public.favorit_toko;
create policy "favorit: milik sendiri" on public.favorit_toko for all to authenticated
  using (pelanggan_id = auth.uid()) with check (pelanggan_id = auth.uid());
grant select, insert, delete on public.favorit_toko to authenticated;
grant select on public.ulasan_toko to authenticated;

-- ===================== Harga jual menu =====================
create or replace function public._harga_jual(p_harga int, p_diskon int) returns int
language sql immutable as $$
  select greatest(0, round(p_harga * (100 - least(greatest(coalesce(p_diskon, 0), 0), 90)) / 100.0))::int
$$;

-- ===================== Daftar toko sekitar =====================
drop function if exists public.merchant_sekitar(double precision, double precision);
create function public.merchant_sekitar(p_lat double precision, p_lng double precision)
returns table (
  id uuid, nama text, kategori text, deskripsi text, foto text, alamat text, jam_buka text, buka boolean,
  jarak_m double precision, lat double precision, lng double precision,
  rating_rata numeric, jumlah_ulasan int, jumlah_pesanan int,
  jenis_masakan text[], diskon_persen int, promo_teks text, bisa_ambil boolean,
  harga_min int, menu_unggulan jsonb
)
language sql stable security definer set search_path = public as $$
  select m.id, m.nama, m.kategori, m.deskripsi, m.foto, m.alamat, m.jam_buka, m.buka,
         st_distance(m.lokasi, st_setsrid(st_makepoint(p_lng, p_lat), 4326)::geography),
         st_y(m.lokasi::geometry), st_x(m.lokasi::geometry),
         (select round(avg(u.nilai), 1) from ulasan_toko u where u.merchant_id = m.id),
         (select count(*)::int from ulasan_toko u where u.merchant_id = m.id),
         (select count(*)::int from orders o where o.merchant_id = m.id and o.status = 'selesai'),
         m.jenis_masakan, m.diskon_persen, m.promo_teks, m.bisa_ambil,
         (select min(_harga_jual(mn.harga, m.diskon_persen)) from menu mn where mn.merchant_id = m.id and mn.tersedia),
         coalesce((
           select jsonb_agg(jsonb_build_object('id', x.id, 'nama', x.nama, 'foto', x.foto,
                                               'harga', _harga_jual(x.harga, m.diskon_persen)) order by x.urut)
             from (select mn.id, mn.nama, mn.foto, mn.harga,
                          row_number() over (order by mn.rekomendasi desc,
                            (select coalesce(sum(i.jumlah), 0) from order_item i where i.menu_id = mn.id) desc,
                            mn.urutan, mn.id) urut
                     from menu mn
                    where mn.merchant_id = m.id and mn.tersedia and mn.foto is not null) x
            where x.urut <= 4), '[]'::jsonb)
    from merchant m
   where m.status_verifikasi = 'disetujui'
     and st_dwithin(m.lokasi, st_setsrid(st_makepoint(p_lng, p_lat), 4326)::geography, 15000)
   order by m.buka desc, 9
   limit 50;
$$;

-- Menu satu toko + harga jual (setelah promo) + jumlah terjual 30 hari terakhir
create or replace function public.menu_toko(p_merchant uuid)
returns table (
  id bigint, nama text, deskripsi text, harga int, harga_coret int, foto text, kategori text,
  tersedia boolean, rekomendasi boolean, opsi jsonb, stok int, terjual int, urutan int
)
language sql stable security definer set search_path = public as $$
  select mn.id, mn.nama, mn.deskripsi,
         _harga_jual(mn.harga, m.diskon_persen),
         nullif(greatest(coalesce(mn.harga_coret, 0), case when m.diskon_persen > 0 then mn.harga else 0 end), 0),
         mn.foto, mn.kategori, mn.tersedia, mn.rekomendasi, mn.opsi, mn.stok,
         (select coalesce(sum(i.jumlah), 0)::int from order_item i join orders o on o.id = i.order_id
           where i.menu_id = mn.id and o.status <> 'batal' and o.dibuat_at > now() - interval '30 days'),
         mn.urutan
    from menu mn
    join merchant m on m.id = mn.merchant_id
   where mn.merchant_id = p_merchant
     and (m.status_verifikasi = 'disetujui' or m.pemilik_id = auth.uid() or is_admin())
   order by mn.kategori nulls first, mn.urutan, mn.id;
$$;

-- ===================== Pesan makanan (varian, promo, ambil sendiri) =====================
drop function if exists public.pesan_makanan(uuid, jsonb, geography, text, text);
drop function if exists public.pesan_makanan(uuid, jsonb, geography, text, text, text, boolean, text, text);
create function public.pesan_makanan(
  p_merchant uuid, p_items jsonb, p_tujuan geography default null,
  p_alamat_tujuan text default null, p_catatan text default null,
  p_metode text default 'antar', p_alat_makan boolean default false,
  p_jika_habis text default 'hubungi', p_catatan_alamat text default null)
returns uuid
language plpgsql security definer set search_path = public as $$
declare
  m        merchant;
  it       jsonb;
  mn       menu;
  g        jsonb;
  pil      jsonb;
  dipilih  jsonb;
  v_opsi   jsonb;
  v_tambah int;
  v_jml_g  int;
  v_rows   jsonb := '[]'::jsonb;
  v_unit   int;
  v_total  int := 0;
  v_jumlah int := 0;
  v_id     uuid;
  v_nama   text;
  v_metode text := coalesce(nullif(btrim(p_metode), ''), 'antar');
  r        record;
begin
  if auth.uid() is null then raise exception 'Belum login'; end if;
  if v_metode not in ('antar', 'ambil') then raise exception 'Metode tidak valid'; end if;
  select * into m from merchant where id = p_merchant;
  if not found or m.status_verifikasi <> 'disetujui' then raise exception 'Toko tidak ditemukan'; end if;
  if not m.buka then raise exception 'Toko sedang tutup'; end if;
  if m.pemilik_id = auth.uid() then raise exception 'Tidak bisa memesan di toko sendiri'; end if;
  if v_metode = 'ambil' and not m.bisa_ambil then raise exception 'Toko ini tidak melayani ambil sendiri'; end if;
  if v_metode = 'antar' and p_tujuan is null then raise exception 'Alamat antar belum dipilih'; end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then
    raise exception 'Keranjang kosong';
  end if;
  if jsonb_array_length(p_items) > 30 then raise exception 'Terlalu banyak jenis menu'; end if;

  for it in select * from jsonb_array_elements(p_items) loop
    select * into mn from menu where id = (it->>'menu_id')::bigint and merchant_id = p_merchant for update;
    if not found then raise exception 'Menu tidak ditemukan'; end if;
    if not mn.tersedia then raise exception 'Menu "%" sedang habis', mn.nama; end if;
    if coalesce((it->>'jumlah')::int, 0) not between 1 and 50 then raise exception 'Jumlah tidak valid'; end if;

    -- varian / tambahan: harga diambil dari data menu, bukan dari aplikasi
    dipilih := coalesce(it->'opsi', '[]'::jsonb);
    if jsonb_typeof(dipilih) <> 'array' then raise exception 'Pilihan menu tidak valid'; end if;
    v_opsi := '[]'::jsonb;
    v_tambah := 0;
    for g in select * from jsonb_array_elements(mn.opsi) loop
      v_jml_g := 0;
      for pil in select * from jsonb_array_elements(g->'pilihan') loop
        if exists (select 1 from jsonb_array_elements(dipilih) d
                    where d->>'grup' = g->>'nama' and d->>'nama' = pil->>'nama') then
          v_jml_g := v_jml_g + 1;
          v_tambah := v_tambah + coalesce((pil->>'harga')::int, 0);
          v_opsi := v_opsi || jsonb_build_object('grup', g->>'nama', 'nama', pil->>'nama',
                                                 'harga', coalesce((pil->>'harga')::int, 0));
        end if;
      end loop;
      if coalesce((g->>'wajib')::boolean, false) and v_jml_g = 0 then
        raise exception 'Pilih "%" untuk %', g->>'nama', mn.nama;
      end if;
      if v_jml_g > coalesce((g->>'maks')::int, 1) then
        raise exception 'Maksimal % pilihan "%" untuk %', coalesce((g->>'maks')::int, 1), g->>'nama', mn.nama;
      end if;
    end loop;
    if jsonb_array_length(v_opsi) <> jsonb_array_length(dipilih) then
      raise exception 'Pilihan untuk % sudah berubah. Muat ulang menu.', mn.nama;
    end if;

    v_unit := _harga_jual(mn.harga, m.diskon_persen) + v_tambah;
    v_total := v_total + v_unit * (it->>'jumlah')::int;
    v_jumlah := v_jumlah + (it->>'jumlah')::int;
    v_rows := v_rows || jsonb_build_object(
      'menu_id', mn.id, 'nama', mn.nama, 'harga', v_unit, 'jumlah', (it->>'jumlah')::int,
      'catatan', nullif(left(btrim(coalesce(it->>'catatan', '')), 120), ''), 'opsi', v_opsi);
  end loop;

  -- stok (jumlahkan bila satu menu dipesan dengan varian berbeda)
  for r in
    select (e->>'menu_id')::bigint mid, sum((e->>'jumlah')::int)::int jml
      from jsonb_array_elements(v_rows) e group by 1
  loop
    select * into mn from menu where id = r.mid;
    if mn.stok is not null and mn.stok < r.jml then
      raise exception 'Stok "%" tinggal %', mn.nama, mn.stok;
    end if;
  end loop;

  perform set_config('jsn.pesan_makanan', '1', true);
  insert into orders (pelanggan_id, layanan, titik_jemput, alamat_jemput, titik_tujuan, alamat_tujuan, catatan,
                      merchant_id, total_makanan, status_merchant,
                      metode, alat_makan, jika_habis, catatan_alamat)
  values (auth.uid(), 'makan', m.lokasi, m.nama || coalesce(' · ' || nullif(m.alamat, ''), ''),
          case when v_metode = 'antar' then p_tujuan end,
          case when v_metode = 'antar' then nullif(btrim(p_alamat_tujuan), '') end,
          nullif(btrim(p_catatan), ''),
          m.id, v_total, 'baru',
          v_metode, coalesce(p_alat_makan, false),
          case when p_jika_habis in ('hubungi', 'batalkan') then p_jika_habis else 'hubungi' end,
          case when v_metode = 'antar' then nullif(left(btrim(coalesce(p_catatan_alamat, '')), 120), '') end)
  returning id into v_id;
  if v_metode = 'ambil' then
    update orders set tarif = 0, jarak_km = null where id = v_id;   -- tanpa ongkir
  end if;
  perform set_config('jsn.pesan_makanan', '', true);

  insert into order_item (order_id, menu_id, nama, harga, jumlah, catatan, opsi)
  select v_id, (e->>'menu_id')::bigint, e->>'nama', (e->>'harga')::int, (e->>'jumlah')::int, e->>'catatan', e->'opsi'
    from jsonb_array_elements(v_rows) e;

  update menu mu
     set stok = mu.stok - i.jumlah,
         tersedia = (mu.stok - i.jumlah) > 0
    from (select menu_id, sum(jumlah)::int jumlah from order_item where order_id = v_id group by menu_id) i
   where mu.id = i.menu_id and mu.stok is not null;

  select nama into v_nama from profiles where id = auth.uid();
  perform _kirim_notif(m.pemilik_id, 'merchant',
    (case when v_metode = 'ambil' then 'Pesanan AMBIL SENDIRI · Rp' else 'Pesanan baru · Rp' end)
      || replace(to_char(v_total, 'FM999,999,999'), ',', '.'),
    v_jumlah || ' item untuk ' || coalesce(v_nama, 'pelanggan') || '. Terima dalam 5 menit.',
    jsonb_build_object('jenis', 'pesanan', 'order_id', v_id::text));
  return v_id;
end $$;

-- Pesanan ambil sendiri tidak ditawarkan ke mitra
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
  if o.metode = 'ambil' then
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

-- ===================== Toko: terima / siap / serahkan ke pelanggan =====================
create or replace function public.merchant_proses(p_order uuid, p_menit int default 15) returns void
language plpgsql security definer set search_path = public as $$
declare
  o orders;
  v_menit int := least(greatest(coalesce(p_menit, 15), 1), 240);
begin
  select * into o from orders where id = p_order for update;
  if not found or not is_pemilik_merchant(o.merchant_id) then raise exception 'Pesanan bukan milik toko Anda'; end if;
  if o.status <> 'menunggu' or o.status_merchant <> 'baru' then raise exception 'Pesanan sudah diproses atau dibatalkan'; end if;
  update orders
     set status_merchant = 'diproses',
         estimasi_menit = v_menit,
         diproses_at = now(),
         kode_ambil = lpad((floor(random() * 10000))::int::text, 4, '0')
   where id = p_order;
  if o.metode = 'ambil' then
    perform _kirim_notif(o.pelanggan_id, 'pelanggan', 'Pesanan diterima toko',
      'Makanan siap ± ' || v_menit || ' menit lagi. Datang ke toko dan tunjukkan kode pengambilan.',
      jsonb_build_object('jenis', 'status', 'order_id', o.id::text, 'status', 'menunggu'));
  else
    perform _kirim_notif(o.pelanggan_id, 'pelanggan', 'Pesanan diterima toko',
      'Makanan sedang disiapkan (± ' || v_menit || ' menit). Kami carikan mitra pengantar.',
      jsonb_build_object('jenis', 'status', 'order_id', o.id::text, 'status', 'menunggu'));
    perform tawarkan_berikutnya(p_order);
  end if;
end $$;

create or replace function public.merchant_siap(p_order uuid) returns void
language plpgsql security definer set search_path = public as $$
declare o orders;
begin
  select * into o from orders where id = p_order for update;
  if not found or not is_pemilik_merchant(o.merchant_id) then raise exception 'Pesanan bukan milik toko Anda'; end if;
  if o.status_merchant <> 'diproses' or o.status in ('selesai', 'batal') then raise exception 'Pesanan tidak sedang diproses'; end if;
  update orders set status_merchant = 'siap', siap_at = now() where id = p_order;
  if o.metode = 'ambil' then
    perform _kirim_notif(o.pelanggan_id, 'pelanggan', 'Pesanan siap diambil',
      'Silakan ke toko dan tunjukkan kode ' || coalesce(o.kode_ambil, '') || ' ke kasir.',
      jsonb_build_object('jenis', 'status', 'order_id', o.id::text, 'status', 'menunggu'));
  elsif o.mitra_id is not null then
    perform _kirim_notif(o.mitra_id, 'mitra', 'Makanan siap diambil',
      'Silakan ambil pesanan di toko. Minta kode pengambilan ke kasir.',
      jsonb_build_object('jenis', 'siap', 'order_id', o.id::text));
  end if;
end $$;

-- Pelanggan mengambil sendiri di toko: toko memasukkan kode dari pelanggan (atau konfirmasi tanpa kode).
create or replace function public.merchant_serahkan_pelanggan(p_order uuid, p_kode text default null) returns void
language plpgsql security definer set search_path = public as $$
declare o orders;
begin
  select * into o from orders where id = p_order for update;
  if not found or not is_pemilik_merchant(o.merchant_id) then raise exception 'Pesanan bukan milik toko Anda'; end if;
  if o.metode <> 'ambil' then raise exception 'Pesanan ini diantar kurir, bukan diambil sendiri'; end if;
  if o.status <> 'menunggu' or o.status_merchant not in ('diproses', 'siap') then
    raise exception 'Pesanan belum diterima atau sudah selesai';
  end if;
  if nullif(btrim(coalesce(p_kode, '')), '') is not null and btrim(p_kode) <> o.kode_ambil then
    raise exception 'Kode salah. Minta pelanggan menunjukkan kode 4 digit di aplikasinya.';
  end if;
  update orders set status = 'selesai', status_merchant = 'siap',
                    siap_at = coalesce(siap_at, now()), diambil_at = now()
   where id = p_order;
end $$;

-- ===================== Ulasan toko =====================
create or replace function public.ulas_toko(p_order uuid, p_nilai int, p_komentar text default null) returns void
language plpgsql security definer set search_path = public as $$
declare o orders;
begin
  select * into o from orders where id = p_order and pelanggan_id = auth.uid();
  if not found or o.merchant_id is null then raise exception 'Pesanan tidak ditemukan'; end if;
  if o.status <> 'selesai' then raise exception 'Ulasan bisa diberikan setelah pesanan selesai'; end if;
  if p_nilai not between 1 and 5 then raise exception 'Nilai 1 sampai 5'; end if;
  insert into ulasan_toko (order_id, merchant_id, pelanggan_id, nilai, komentar)
  values (p_order, o.merchant_id, auth.uid(), p_nilai, nullif(left(btrim(coalesce(p_komentar, '')), 300), ''))
  on conflict (order_id) do update set nilai = excluded.nilai, komentar = excluded.komentar;
  perform _kirim_notif((select pemilik_id from merchant where id = o.merchant_id), 'merchant',
    'Ulasan baru ' || repeat('★', p_nilai),
    coalesce(left(nullif(btrim(coalesce(p_komentar, '')), ''), 80), 'Pelanggan memberi nilai ' || p_nilai || ' bintang.'),
    jsonb_build_object('jenis', 'ulasan', 'order_id', o.id::text));
end $$;

create or replace function public.balas_ulasan(p_order uuid, p_balasan text) returns void
language plpgsql security definer set search_path = public as $$
declare u ulasan_toko;
begin
  select * into u from ulasan_toko where order_id = p_order;
  if not found or not is_pemilik_merchant(u.merchant_id) then raise exception 'Ulasan tidak ditemukan'; end if;
  update ulasan_toko
     set balasan = nullif(left(btrim(coalesce(p_balasan, '')), 300), ''),
         dibalas_at = case when nullif(btrim(coalesce(p_balasan, '')), '') is null then null else now() end
   where order_id = p_order;
end $$;

-- Ulasan publik sebuah toko (nama pelanggan disingkat)
create or replace function public.ulasan_toko_list(p_merchant uuid, p_batas int default 30)
returns table (order_id uuid, nama text, nilai smallint, komentar text, balasan text,
               dibuat_at timestamptz, dibalas_at timestamptz, item text)
language sql stable security definer set search_path = public as $$
  select u.order_id,
         coalesce(split_part(btrim(p.nama), ' ', 1), 'Pelanggan'),
         u.nilai, u.komentar, u.balasan, u.dibuat_at, u.dibalas_at,
         (select string_agg(i.jumlah || 'x ' || i.nama, ', ' order by i.id) from order_item i where i.order_id = u.order_id)
    from ulasan_toko u
    join merchant m on m.id = u.merchant_id
    join profiles p on p.id = u.pelanggan_id
   where u.merchant_id = p_merchant
     and (m.status_verifikasi = 'disetujui' or m.pemilik_id = auth.uid() or is_admin())
   order by (u.komentar is not null) desc, u.dibuat_at desc
   limit least(greatest(coalesce(p_batas, 30), 1), 100);
$$;

create or replace function public.rating_toko(p_merchant uuid)
returns table (rata numeric, jumlah int, bintang5 int, bintang4 int, bintang3 int, bintang2 int, bintang1 int)
language sql stable security definer set search_path = public as $$
  select round(avg(nilai), 1), count(*)::int,
         count(*) filter (where nilai = 5)::int, count(*) filter (where nilai = 4)::int,
         count(*) filter (where nilai = 3)::int, count(*) filter (where nilai = 2)::int,
         count(*) filter (where nilai = 1)::int
    from ulasan_toko where merchant_id = p_merchant;
$$;

-- ===================== Daftar pesanan toko (tambah metode, alat makan, varian) =====================
create or replace function public._teks_opsi(j jsonb) returns text
language sql immutable as $$
  select nullif(string_agg(e->>'nama', ', '), '') from jsonb_array_elements(coalesce(j, '[]'::jsonb)) e
$$;

drop function if exists public.pesanan_merchant();
create function public.pesanan_merchant()
returns table (
  order_id uuid, status status_order, status_merchant text, dibuat_at timestamptz, selesai_at timestamptz,
  total_makanan int, tarif int, catatan text, alamat_tujuan text, alasan_merchant text,
  kode_ambil text, estimasi_menit int, diproses_at timestamptz, siap_at timestamptz, diambil_at timestamptz,
  batas_jawab timestamptz,
  metode text, alat_makan boolean, jika_habis text,
  pelanggan_nama text, pelanggan_foto text, pelanggan_hp text,
  mitra_nama text, mitra_hp text, mitra_plat text, mitra_merk text, mitra_warna text, mitra_foto text,
  mitra_rating numeric, mitra_jumlah_order int,
  mitra_lat double precision, mitra_lng double precision, mitra_lokasi_at timestamptz,
  items jsonb
)
language sql stable security definer set search_path = public as $$
  select o.id, o.status, o.status_merchant, o.dibuat_at, o.selesai_at,
         o.total_makanan, o.tarif, o.catatan, o.alamat_tujuan, o.alasan_merchant,
         case when o.status in ('menunggu', 'diterima') then o.kode_ambil end,
         o.estimasi_menit, o.diproses_at, o.siap_at, o.diambil_at,
         o.dibuat_at + _batas_jawab_toko(),
         o.metode, o.alat_makan, o.jika_habis,
         pp.nama, pp.foto_url,
         case when o.metode = 'ambil' and o.status not in ('selesai', 'batal') then pp.no_hp end,
         pm.nama, pm.no_hp, mt.plat, mt.merk_kendaraan, mt.warna_kendaraan, pm.foto_url,
         (select round(avg(r.nilai), 1) from ratings r where r.untuk = o.mitra_id),
         (select count(*)::int from orders x where x.mitra_id = o.mitra_id and x.status = 'selesai'),
         case when o.status = 'diterima' then st_y(mt.lokasi_terakhir::geometry) end,
         case when o.status = 'diterima' then st_x(mt.lokasi_terakhir::geometry) end,
         case when o.status = 'diterima' then mt.updated_at end,
         coalesce((select jsonb_agg(jsonb_build_object('nama', i.nama, 'harga', i.harga, 'jumlah', i.jumlah,
                                                       'catatan', i.catatan, 'opsi', _teks_opsi(i.opsi))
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

drop function if exists public.riwayat_merchant(timestamptz, timestamptz);
create function public.riwayat_merchant(p_dari timestamptz, p_sampai timestamptz)
returns table (
  order_id uuid, status status_order, status_merchant text, dibuat_at timestamptz, selesai_at timestamptz,
  total_makanan int, catatan text, alasan_merchant text, metode text, pelanggan_nama text, mitra_nama text, items jsonb
)
language sql stable security definer set search_path = public as $$
  select o.id, o.status, o.status_merchant, o.dibuat_at, o.selesai_at, o.total_makanan, o.catatan, o.alasan_merchant,
         o.metode, pp.nama, pm.nama,
         coalesce((select jsonb_agg(jsonb_build_object('nama', i.nama, 'harga', i.harga, 'jumlah', i.jumlah,
                                                       'catatan', i.catatan, 'opsi', _teks_opsi(i.opsi))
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

-- Mitra: tampilkan varian & alat makan pada item
create or replace function public.order_aktif_mitra()
returns table (order_id uuid, layanan text, status status_order, alamat_jemput text, alamat_tujuan text, catatan text,
               tarif integer, jarak_km numeric, jemput_lat double precision, jemput_lng double precision,
               tujuan_lat double precision, tujuan_lng double precision, pelanggan_nama text, pelanggan_hp text,
               dibuat_at timestamptz, merchant_nama text, merchant_hp text, total_makanan integer,
               status_merchant text, items jsonb)
language sql stable security definer set search_path = public as $$
  select o.id, o.layanan, o.status, o.alamat_jemput, o.alamat_tujuan,
         concat_ws(' · ', o.catatan, o.catatan_alamat, case when o.alat_makan then 'Minta alat makan' end),
         o.tarif, o.jarak_km,
         st_y(o.titik_jemput::geometry), st_x(o.titik_jemput::geometry),
         st_y(o.titik_tujuan::geometry), st_x(o.titik_tujuan::geometry),
         p.nama, p.no_hp, o.dibuat_at,
         mc.nama, mc.no_hp, o.total_makanan, o.status_merchant,
         case when o.merchant_id is null then null else
           coalesce((select jsonb_agg(jsonb_build_object('nama', i.nama, 'jumlah', i.jumlah,
                                                         'catatan', concat_ws('; ', _teks_opsi(i.opsi), i.catatan))
                                      order by i.id)
                       from order_item i where i.order_id = o.id), '[]'::jsonb) end
    from orders o
    join profiles p on p.id = o.pelanggan_id
    left join merchant mc on mc.id = o.merchant_id
   where o.mitra_id = auth.uid() and o.status in ('diterima', 'dijemput', 'dalam_perjalanan')
   order by o.dibuat_at;
$$;


-- Pelanggan membatalkan: stok menu dikembalikan & toko diberi tahu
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
  if o.layanan = 'makan' then
    perform _kembalikan_stok(p_order);
    perform _kirim_notif((select pemilik_id from merchant where id = o.merchant_id), 'merchant',
      'Pesanan dibatalkan pelanggan', 'Pesanan #' || upper(left(replace(o.id::text, '-', ''), 5)) || ' dibatalkan.',
      jsonb_build_object('jenis', 'batal', 'order_id', o.id::text));
  end if;
end $$;

-- ===================== Hak akses =====================
revoke all on function public.merchant_sekitar(double precision, double precision) from public, anon;
revoke all on function public.menu_toko(uuid) from public, anon;
revoke all on function public.pesan_makanan(uuid, jsonb, geography, text, text, text, boolean, text, text) from public, anon;
revoke all on function public.merchant_serahkan_pelanggan(uuid, text) from public, anon;
revoke all on function public.ulas_toko(uuid, int, text) from public, anon;
revoke all on function public.balas_ulasan(uuid, text) from public, anon;
revoke all on function public.ulasan_toko_list(uuid, int) from public, anon;
revoke all on function public.rating_toko(uuid) from public, anon;
revoke all on function public.pesanan_merchant() from public, anon;
revoke all on function public.riwayat_merchant(timestamptz, timestamptz) from public, anon;
grant execute on function public.merchant_sekitar(double precision, double precision) to authenticated;
grant execute on function public.menu_toko(uuid) to authenticated;
grant execute on function public.pesan_makanan(uuid, jsonb, geography, text, text, text, boolean, text, text) to authenticated;
grant execute on function public.merchant_serahkan_pelanggan(uuid, text) to authenticated;
grant execute on function public.ulas_toko(uuid, int, text) to authenticated;
grant execute on function public.balas_ulasan(uuid, text) to authenticated;
grant execute on function public.ulasan_toko_list(uuid, int) to authenticated;
grant execute on function public.rating_toko(uuid) to authenticated;
grant execute on function public.pesanan_merchant() to authenticated;
grant execute on function public.riwayat_merchant(timestamptz, timestamptz) to authenticated;
grant execute on function public.merchant_proses(uuid, int) to authenticated;
grant execute on function public.merchant_siap(uuid) to authenticated;
grant execute on function public.order_aktif_mitra() to authenticated;
grant execute on function public.batalkan_order(uuid) to authenticated;
