-- Jasa Suruh Nagi — 0007: notifikasi push (Firebase Cloud Messaging)
-- Alur: trigger database -> pg_net -> Edge Function "kirim-notif" -> FCM -> HP.
-- Setelah menjalankan file ini, isi 2 baris pengaturan di bagian paling bawah.

create extension if not exists pg_net;

-- ===== Token perangkat =====
create table public.device_tokens (
  token       text primary key,
  user_id     uuid not null references auth.users(id) on delete cascade,
  app         text not null check (app in ('pelanggan', 'mitra')),
  updated_at  timestamptz not null default now()
);
create index device_tokens_user_idx on public.device_tokens (user_id, app);

alter table public.device_tokens enable row level security;
create policy "lihat token sendiri" on public.device_tokens for select using (user_id = auth.uid());
grant select on public.device_tokens to authenticated;
grant all on public.device_tokens to service_role;

-- Simpan / pindahkan token ke pengguna yang sedang login (HP bisa ganti akun)
create or replace function public.simpan_token(p_token text, p_app text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'Belum login'; end if;
  insert into device_tokens (token, user_id, app, updated_at)
  values (p_token, auth.uid(), p_app, now())
  on conflict (token) do update
    set user_id = excluded.user_id, app = excluded.app, updated_at = now();
end $$;

create or replace function public.hapus_token(p_token text) returns void
language sql security definer set search_path = public as $$
  delete from device_tokens where token = p_token and user_id = auth.uid();
$$;

grant execute on function public.simpan_token(text, text) to authenticated;
grant execute on function public.hapus_token(text)         to authenticated;

-- ===== Pengaturan rahasia (tidak bisa dibaca aplikasi) =====
create table public.app_rahasia (
  kunci text primary key,
  nilai text not null
);
alter table public.app_rahasia enable row level security;  -- tanpa policy = tertutup
revoke all on public.app_rahasia from anon, authenticated;

-- ===== Pengirim =====
create or replace function public._kirim_notif(
  p_user uuid, p_app text, p_judul text, p_isi text, p_data jsonb default '{}'::jsonb
) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_url    text := (select nilai from app_rahasia where kunci = 'notif_url');
  v_secret text := (select nilai from app_rahasia where kunci = 'notif_secret');
  v_tokens text[];
begin
  if v_url is null or v_secret is null then return; end if;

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
      'channel', case when p_app = 'mitra' then 'order' else 'status' end
    )
  );
exception when others then
  -- notifikasi tidak boleh menggagalkan transaksi order
  raise warning 'kirim notif gagal: %', sqlerrm;
end $$;

revoke all on function public._kirim_notif(uuid, text, text, text, jsonb) from public;

-- ===== Mitra: tawaran order baru =====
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
      || coalesce(nullif(o.alamat_jemput, ''), 'lihat peta') || '. Buka dalam 30 detik.',
    jsonb_build_object('jenis', 'tawaran', 'order_id', o.id::text)
  );
  return null;
end $$;

create trigger order_tawaran_notif_trg
  after insert on public.order_tawaran
  for each row execute function public._notif_tawaran();

-- ===== Perubahan status order =====
create or replace function public._notif_status_order() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  nama_mitra text;
  judul text;
  isi text;
begin
  if new.status is not distinct from old.status and new.mitra_id is not distinct from old.mitra_id then
    return null;
  end if;

  -- Ke pelanggan (kecuali perubahan dibuat pelanggan sendiri, mis. membatalkan)
  if auth.uid() is distinct from new.pelanggan_id and new.status is distinct from old.status then
    select p.nama into nama_mitra from profiles p where p.id = new.mitra_id;
    judul := case new.status
      when 'diterima'         then 'Mitra menuju lokasi Anda'
      when 'dijemput'         then 'Mitra sudah sampai'
      when 'dalam_perjalanan' then 'Dalam perjalanan'
      when 'selesai'          then 'Pesanan selesai'
      when 'batal'            then 'Pesanan dibatalkan'
      when 'menunggu'         then 'Mencari mitra lain'
    end;
    isi := case new.status
      when 'diterima'         then coalesce(nama_mitra, 'Mitra') || ' menerima pesanan Anda.'
      when 'dijemput'         then coalesce(nama_mitra, 'Mitra') || ' sudah di titik jemput.'
      when 'dalam_perjalanan' then 'Menuju tujuan bersama ' || coalesce(nama_mitra, 'mitra') || '.'
      when 'selesai'          then 'Terima kasih sudah memakai Jasa Suruh Nagi.'
      when 'batal'            then 'Hubungi admin bila ada pertanyaan.'
      when 'menunggu'         then 'Mitra sebelumnya melepas pesanan. Kami carikan yang lain.'
    end;
    if judul is not null then
      perform _kirim_notif(new.pelanggan_id, 'pelanggan', judul, isi,
        jsonb_build_object('jenis', 'status', 'order_id', new.id::text, 'status', new.status::text));
    end if;
  end if;

  -- Ke mitra: ditugaskan langsung oleh admin, atau order dibatalkan pelanggan
  if new.mitra_id is not null and new.mitra_id is distinct from old.mitra_id
     and auth.uid() is distinct from new.mitra_id then
    perform _kirim_notif(new.mitra_id, 'mitra', 'Order ditugaskan admin',
      'Buka aplikasi untuk melihat detail order.',
      jsonb_build_object('jenis', 'tugas', 'order_id', new.id::text));
  elsif new.status = 'batal' and old.mitra_id is not null and auth.uid() is distinct from old.mitra_id then
    perform _kirim_notif(old.mitra_id, 'mitra', 'Order dibatalkan',
      'Order yang Anda pegang dibatalkan.',
      jsonb_build_object('jenis', 'batal', 'order_id', new.id::text));
  end if;
  return null;
end $$;

create trigger orders_notif_trg
  after update of status, mitra_id on public.orders
  for each row execute function public._notif_status_order();

-- ===== PENGATURAN: isi lalu jalankan 2 baris ini (ganti nilainya) =====
-- insert into app_rahasia values ('notif_url', 'https://<project-ref>.supabase.co/functions/v1/kirim-notif')
--   on conflict (kunci) do update set nilai = excluded.nilai;
-- insert into app_rahasia values ('notif_secret', '<teks-rahasia-yang-sama-dengan-NOTIF_SECRET>')
--   on conflict (kunci) do update set nilai = excluded.nilai;
