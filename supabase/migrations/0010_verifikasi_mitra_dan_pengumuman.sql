-- Jasa Suruh Nagi — 0010: verifikasi dokumen mitra + pengumuman/promo
--
-- 1. Mitra mengunggah 4 foto saat mendaftar (wajah memegang KTP, KTP, SIM, kendaraan dengan plat).
--    Foto disimpan di bucket PRIVAT "dokumen-mitra" (hanya pemilik & admin yang bisa membuka).
--    Admin menyetujui / menolak dengan alasan; mitra menerima notifikasi dan bisa mengajukan ulang.
-- 2. Tabel "pengumuman" untuk banner di beranda aplikasi + bucket publik "promo" untuk gambarnya.
--    Admin bisa mengirim pengumuman sebagai notifikasi push ke semua pengguna aplikasi.

-- ===================================================================
-- 1. VERIFIKASI MITRA
-- ===================================================================
alter table public.mitra
  add column if not exists foto_diri        text,   -- path di bucket dokumen-mitra
  add column if not exists foto_ktp         text,
  add column if not exists foto_sim         text,
  add column if not exists foto_kendaraan   text,
  add column if not exists alasan_tolak     text,
  add column if not exists diajukan_at      timestamptz not null default now(),
  add column if not exists diverifikasi_at  timestamptz,
  add column if not exists diverifikasi_oleh uuid references public.profiles(id);

-- Penjaga: non-admin tidak bisa mengubah status / alasan / data verifikasi.
-- Pengecualian: fungsi ajukan_ulang_verifikasi() (menyalakan penanda jsn.ajukan_ulang).
create or replace function public._jaga_verifikasi_mitra() returns trigger
language plpgsql set search_path = public as $$
begin
  if auth.uid() is not null and not public.is_admin() then
    if tg_op = 'INSERT' then
      new.status_verifikasi := 'menunggu';
      new.aktif := false;
      new.alasan_tolak := null;
      new.diverifikasi_at := null;
      new.diverifikasi_oleh := null;
      new.diajukan_at := now();
    elsif coalesce(current_setting('jsn.ajukan_ulang', true), '') = '1' then
      null;  -- diatur oleh ajukan_ulang_verifikasi()
    else
      new.status_verifikasi := old.status_verifikasi;
      new.alasan_tolak := old.alasan_tolak;
      new.diverifikasi_at := old.diverifikasi_at;
      new.diverifikasi_oleh := old.diverifikasi_oleh;
      new.diajukan_at := old.diajukan_at;
      if old.status_verifikasi <> 'disetujui' then new.aktif := false; end if;
    end if;
  end if;
  return new;
end $$;

-- Mitra yang ditolak memperbaiki foto/data lalu mengajukan ulang.
create or replace function public.ajukan_ulang_verifikasi() returns void
language plpgsql security definer set search_path = public as $$
declare m mitra;
begin
  select * into m from mitra where profile_id = auth.uid();
  if not found then raise exception 'Anda belum mendaftar sebagai mitra'; end if;
  if m.status_verifikasi <> 'ditolak' then raise exception 'Pendaftaran tidak dalam status ditolak'; end if;
  if m.foto_diri is null or m.foto_ktp is null or m.foto_sim is null or m.foto_kendaraan is null then
    raise exception 'Lengkapi semua foto dokumen terlebih dahulu';
  end if;
  perform set_config('jsn.ajukan_ulang', '1', true);
  update mitra
     set status_verifikasi = 'menunggu', alasan_tolak = null, aktif = false,
         diajukan_at = now(), diverifikasi_at = null, diverifikasi_oleh = null
   where profile_id = auth.uid();
  perform set_config('jsn.ajukan_ulang', '', true);
end $$;

-- Admin: setujui / tolak (alasan wajib bila ditolak). Mitra mendapat notifikasi.
create or replace function public.verifikasi_mitra(p_mitra uuid, p_status status_verif, p_alasan text default null)
returns void
language plpgsql security definer set search_path = public as $$
begin
  if not is_admin() then raise exception 'Hanya admin'; end if;
  if p_status = 'ditolak' and coalesce(btrim(p_alasan), '') = '' then
    raise exception 'Tuliskan alasan penolakan';
  end if;
  update mitra
     set status_verifikasi = p_status,
         alasan_tolak      = case when p_status = 'ditolak' then btrim(p_alasan) end,
         aktif             = case when p_status = 'disetujui' then aktif else false end,
         diverifikasi_at   = case when p_status = 'menunggu' then null else now() end,
         diverifikasi_oleh = case when p_status = 'menunggu' then null else auth.uid() end
   where profile_id = p_mitra;
  if not found then raise exception 'Mitra tidak ditemukan'; end if;

  if p_status = 'disetujui' then
    perform _kirim_notif(p_mitra, 'mitra', 'Pendaftaran disetujui 🎉',
      'Selamat! Akun mitra Anda sudah aktif. Buka aplikasi dan nyalakan status Siap terima order.',
      jsonb_build_object('jenis', 'verifikasi', 'status', 'disetujui'));
  elsif p_status = 'ditolak' then
    perform _kirim_notif(p_mitra, 'mitra', 'Pendaftaran perlu diperbaiki',
      'Alasan: ' || btrim(p_alasan) || '. Buka aplikasi untuk memperbaiki dan mengajukan ulang.',
      jsonb_build_object('jenis', 'verifikasi', 'status', 'ditolak'));
  end if;
end $$;

revoke all on function public.ajukan_ulang_verifikasi()                       from public, anon;
revoke all on function public.verifikasi_mitra(uuid, status_verif, text)      from public, anon;
grant execute on function public.ajukan_ulang_verifikasi()                    to authenticated;
grant execute on function public.verifikasi_mitra(uuid, status_verif, text)   to authenticated;

-- Dashboard: kolom dokumen di akhir view mitra_admin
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
  m.alasan_tolak, m.diajukan_at, m.diverifikasi_at
from public.mitra m
join public.profiles p on p.id = m.profile_id;

grant select on public.mitra_admin to authenticated;

-- Bucket privat untuk dokumen mitra: file di folder "<user_id>/..."
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('dokumen-mitra', 'dokumen-mitra', false, 5242880, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update
  set public = false, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "dokumen mitra: lihat" on storage.objects;
drop policy if exists "dokumen mitra: unggah" on storage.objects;
drop policy if exists "dokumen mitra: ganti" on storage.objects;
drop policy if exists "dokumen mitra: hapus" on storage.objects;

create policy "dokumen mitra: lihat" on storage.objects for select to authenticated
  using (bucket_id = 'dokumen-mitra'
         and ((storage.foldername(name))[1] = auth.uid()::text or public.is_admin()));
create policy "dokumen mitra: unggah" on storage.objects for insert to authenticated
  with check (bucket_id = 'dokumen-mitra' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "dokumen mitra: ganti" on storage.objects for update to authenticated
  using (bucket_id = 'dokumen-mitra' and (storage.foldername(name))[1] = auth.uid()::text)
  with check (bucket_id = 'dokumen-mitra' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "dokumen mitra: hapus" on storage.objects for delete to authenticated
  using (bucket_id = 'dokumen-mitra'
         and ((storage.foldername(name))[1] = auth.uid()::text or public.is_admin()));

-- ===================================================================
-- 2. PENGUMUMAN / PROMO
-- ===================================================================
create table if not exists public.pengumuman (
  id           bigserial primary key,
  judul        text not null check (char_length(judul) between 1 and 80),
  isi          text check (char_length(isi) <= 300),
  gambar       text,                 -- URL publik gambar (bucket "promo") — opsional
  tautan       text,                 -- link saat banner diketuk (web / wa.me) — opsional
  warna        text not null default 'laut'
               check (warna in ('laut', 'navy', 'kuning', 'tenun', 'hijau', 'ungu')),
  target       text not null default 'pelanggan' check (target in ('pelanggan', 'mitra', 'semua')),
  aktif        boolean not null default true,
  mulai_at     timestamptz not null default now(),
  selesai_at   timestamptz,
  urutan       int not null default 0,
  dikirim_notif_at timestamptz,
  dibuat_at    timestamptz not null default now(),
  dibuat_oleh  uuid references public.profiles(id) default auth.uid()
);
create index if not exists pengumuman_tampil_idx on public.pengumuman (aktif, target, urutan);

alter table public.pengumuman enable row level security;

drop policy if exists "pengumuman: lihat yang tayang" on public.pengumuman;
drop policy if exists "pengumuman: admin kelola" on public.pengumuman;
create policy "pengumuman: lihat yang tayang" on public.pengumuman for select to authenticated
  using (aktif and mulai_at <= now() and (selesai_at is null or selesai_at > now()));
create policy "pengumuman: admin kelola" on public.pengumuman for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

grant select, insert, update, delete on public.pengumuman to authenticated;
grant usage, select on sequence public.pengumuman_id_seq to authenticated;

-- Kirim pengumuman sebagai notifikasi push ke semua perangkat target (per 200 token).
create or replace function public.siarkan_pengumuman(p_id bigint) returns int
language plpgsql security definer set search_path = public as $$
declare
  p        pengumuman;
  v_url    text := (select nilai from app_rahasia where kunci = 'notif_url');
  v_secret text := (select nilai from app_rahasia where kunci = 'notif_secret');
  v_total  int := 0;
  v_batch  text[];
begin
  if not is_admin() then raise exception 'Hanya admin'; end if;
  select * into p from pengumuman where id = p_id;
  if not found then raise exception 'Pengumuman tidak ditemukan'; end if;
  if v_url is null or v_secret is null then raise exception 'Notifikasi belum disiapkan'; end if;

  for v_batch in
    select array_agg(token)
      from (select token, (row_number() over (order by token) - 1) / 200 as kelompok
              from device_tokens
             where updated_at > now() - interval '60 days'
               and (p.target = 'semua' or app = p.target)) t
     group by kelompok
  loop
    perform net.http_post(
      url     := v_url,
      headers := jsonb_build_object('Content-Type', 'application/json', 'x-notif-secret', v_secret),
      body    := jsonb_build_object(
        'tokens', to_jsonb(v_batch),
        'title',  p.judul,
        'body',   coalesce(p.isi, ''),
        'data',   jsonb_build_object('jenis', 'pengumuman', 'id', p.id::text),
        'channel', 'info'));
    v_total := v_total + coalesce(array_length(v_batch, 1), 0);
  end loop;

  update pengumuman set dikirim_notif_at = now() where id = p_id;
  return v_total;
end $$;

revoke all on function public.siarkan_pengumuman(bigint) from public, anon;
grant execute on function public.siarkan_pengumuman(bigint) to authenticated;

-- Bucket publik untuk gambar banner (hanya admin yang bisa mengunggah)
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('promo', 'promo', true, 2097152, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update
  set public = true, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "promo: admin unggah" on storage.objects;
drop policy if exists "promo: admin ganti" on storage.objects;
drop policy if exists "promo: admin hapus" on storage.objects;
create policy "promo: admin unggah" on storage.objects for insert to authenticated
  with check (bucket_id = 'promo' and public.is_admin());
create policy "promo: admin ganti" on storage.objects for update to authenticated
  using (bucket_id = 'promo' and public.is_admin()) with check (bucket_id = 'promo' and public.is_admin());
create policy "promo: admin hapus" on storage.objects for delete to authenticated
  using (bucket_id = 'promo' and public.is_admin());
