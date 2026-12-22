-- Jasa Suruh Nagi — 0008: memperketat keamanan (hasil Security Advisor Supabase)
--
-- 1. Order: pelanggan tidak bisa lagi mengubah order secara langsung (tarif, status, mitra).
--    Pelanggan membatalkan lewat fungsi batalkan_order(); mitra lewat ubah_status_mitra();
--    hanya admin yang boleh UPDATE langsung.
-- 2. Order baru: status, mitra, tarif & jarak selalu diisi ulang oleh server.
-- 3. Fungsi: pengguna belum login (anon) tidak bisa memanggil fungsi apa pun;
--    pengguna login hanya bisa memanggil fungsi yang memang dipakai aplikasi.
-- 4. search_path dikunci untuk semua fungsi.
-- 5. Rating hanya bisa diberikan oleh pihak di order yang sudah selesai.

-- ===== 1. Order: hanya admin yang boleh UPDATE langsung =====
drop policy if exists "pihak terkait ubah order" on public.orders;
create policy "admin ubah order" on public.orders
  for update using (public.is_admin()) with check (public.is_admin());

-- Pelanggan membatalkan ordernya sendiri (sebelum dijemput)
create or replace function public.batalkan_order(p_order uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  n int;
begin
  update orders set status = 'batal'
   where id = p_order and pelanggan_id = auth.uid()
     and status in ('menunggu', 'diterima');
  get diagnostics n = row_count;
  if n = 0 then
    raise exception 'Pesanan tidak bisa dibatalkan (sudah dijemput, selesai, atau bukan milik Anda)';
  end if;
end $$;

-- ===== 2. Order baru dibersihkan oleh server =====
create or replace function public._bersihkan_order_baru() returns trigger
language plpgsql set search_path = public as $$
declare
  t record;
  l layanan;
begin
  if public.is_admin() or auth.uid() is null then
    return new;  -- admin / server boleh mengisi bebas
  end if;

  new.status      := 'menunggu';
  new.mitra_id    := null;
  new.selesai_at  := null;
  new.dibuat_at   := now();

  select * into l from layanan where kode = new.layanan and aktif;
  if not found then
    raise exception 'Layanan % tidak tersedia', new.layanan;
  end if;

  if new.titik_tujuan is not null then
    select * into t from hitung_tarif(new.layanan, new.titik_jemput, new.titik_tujuan);
    new.jarak_km := t.jarak_km;
    new.tarif    := t.tarif;
  else
    new.jarak_km := null;
    new.tarif    := l.tarif_minimum;
  end if;
  return new;
end $$;

drop trigger if exists orders_bersihkan_trg on public.orders;
create trigger orders_bersihkan_trg
  before insert on public.orders
  for each row execute function public._bersihkan_order_baru();

-- ===== 5. Rating hanya untuk order selesai, oleh & untuk pihak di order itu =====
drop policy if exists "beri rating" on public.ratings;
create policy "beri rating" on public.ratings for insert with check (
  dari = auth.uid()
  and exists (
    select 1 from public.orders o
     where o.id = order_id and o.status = 'selesai'
       and ((o.pelanggan_id = auth.uid() and o.mitra_id = untuk)
         or (o.mitra_id = auth.uid() and o.pelanggan_id = untuk))
  )
);

-- Profil baru hanya boleh ber-peran pelanggan (peran lain diatur admin / persetujuan mitra)
drop policy if exists "buat profil sendiri" on public.profiles;
create policy "buat profil sendiri" on public.profiles
  for insert with check (id = auth.uid() and peran = 'pelanggan');

-- ===== 4. Kunci search_path =====
alter function public._radius_m()               set search_path = public;
alter function public._waktu_tawar()            set search_path = public;
alter function public._lokasi_segar()           set search_path = public;
alter function public._jaga_verifikasi_mitra()  set search_path = public;
alter function public.set_selesai_at()          set search_path = public;
alter function public.cegah_ubah_peran()        set search_path = public;
alter function public.hitung_tarif(text, geography, geography)  set search_path = public;
alter function public.mitra_terdekat(geography, int, int)        set search_path = public;

-- ===== 3. Hak menjalankan fungsi =====
-- Cabut dari semua, lalu berikan hanya yang dipakai aplikasi.
do $$
declare
  f record;
begin
  for f in
    select p.oid::regprocedure as sig
      from pg_proc p
      join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public'
       and not exists (select 1 from pg_depend d                 -- lewati fungsi milik ekstensi (PostGIS dll.)
                        where d.objid = p.oid and d.deptype = 'e')
  loop
    execute format('revoke all on function %s from public, anon, authenticated', f.sig);
    execute format('grant execute on function %s to service_role', f.sig);
  end loop;
end $$;

-- Dipakai aturan RLS & trigger, jadi wajib bisa dijalankan pengguna login
grant execute on function public.is_admin() to authenticated;

-- Aplikasi pelanggan
grant execute on function public.hitung_tarif(text, geography, geography)            to authenticated;
grant execute on function public.mitra_sekitar(double precision, double precision)   to authenticated;
grant execute on function public.cek_tawaran(uuid)                                    to authenticated;
grant execute on function public.info_mitra_order(uuid)                               to authenticated;
grant execute on function public.batalkan_order(uuid)                                 to authenticated;
-- Aplikasi mitra
grant execute on function public.update_lokasi(double precision, double precision)   to authenticated;
grant execute on function public.tawaran_saya()                                       to authenticated;
grant execute on function public.terima_tawaran(bigint)                               to authenticated;
grant execute on function public.tolak_tawaran(bigint)                                to authenticated;
grant execute on function public.order_aktif_mitra()                                  to authenticated;
grant execute on function public.ubah_status_mitra(uuid, status_order)                to authenticated;
-- Keduanya
grant execute on function public.simpan_token(text, text)                             to authenticated;
grant execute on function public.hapus_token(text)                                    to authenticated;

-- Fungsi baru di masa depan tidak otomatis bisa dipanggil siapa pun
alter default privileges in schema public revoke execute on functions from public, anon, authenticated;
