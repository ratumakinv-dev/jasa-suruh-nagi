-- Jasa Suruh Nagi — 0014: dokumen pendaftaran lebih lengkap
--
-- MITRA
--   * Jenis kendaraan lebih banyak: motor, motor_matic, bentor, mobil, minibus, pickup, truk.
--   * Data kendaraan: merk & tipe, warna, tahun.
--   * Foto baru: STNK dan bukti pajak kendaraan (selain wajah+KTP, KTP, SIM, kendaraan lengkap).
--   * Ajukan ulang mewajibkan keenam foto.
-- MERCHANT
--   * Foto dokumen usaha (wajib saat mendaftar): izin / identitas usaha, foto diri pemilik,
--     KTP pemilik, foto lokasi usaha. Disimpan di bucket PRIVAT "dokumen-usaha".
--   * Ajukan ulang mewajibkan keempat dokumen.

-- ===================================================================
-- 1. MITRA
-- ===================================================================
alter table public.mitra
  add column if not exists foto_stnk        text,
  add column if not exists foto_pajak       text,
  add column if not exists merk_kendaraan   text,
  add column if not exists warna_kendaraan  text,
  add column if not exists tahun_kendaraan  int;

do $$ begin
  alter table public.mitra add constraint mitra_kendaraan_cek
    check (kendaraan in ('motor', 'motor_matic', 'bentor', 'mobil', 'minibus', 'pickup', 'truk')) not valid;
exception when duplicate_object then null; end $$;
do $$ begin
  alter table public.mitra add constraint mitra_data_kendaraan_cek
    check (char_length(merk_kendaraan) <= 60 and char_length(warna_kendaraan) <= 30
           and (tahun_kendaraan is null or tahun_kendaraan between 1980 and 2100));
exception when duplicate_object then null; end $$;

create or replace function public.ajukan_ulang_verifikasi() returns void
language plpgsql security definer set search_path = public as $$
declare m mitra;
begin
  select * into m from mitra where profile_id = auth.uid();
  if not found then raise exception 'Anda belum mendaftar sebagai mitra'; end if;
  if m.status_verifikasi <> 'ditolak' then raise exception 'Pendaftaran tidak dalam status ditolak'; end if;
  if m.foto_diri is null or m.foto_ktp is null or m.foto_sim is null or m.foto_kendaraan is null
     or m.foto_stnk is null or m.foto_pajak is null then
    raise exception 'Lengkapi semua foto dokumen terlebih dahulu';
  end if;
  perform set_config('jsn.ajukan_ulang', '1', true);
  update mitra
     set status_verifikasi = 'menunggu', alasan_tolak = null, aktif = false,
         diajukan_at = now(), diverifikasi_at = null, diverifikasi_oleh = null
   where profile_id = auth.uid();
  perform set_config('jsn.ajukan_ulang', '', true);
end $$;
revoke all on function public.ajukan_ulang_verifikasi() from public, anon;
grant execute on function public.ajukan_ulang_verifikasi() to authenticated;

-- View dashboard: kolom baru ditambahkan di akhir (urutan lama tetap)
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
  m.foto_stnk, m.foto_pajak, m.merk_kendaraan, m.warna_kendaraan, m.tahun_kendaraan
from public.mitra m
join public.profiles p on p.id = m.profile_id;
grant select on public.mitra_admin to authenticated;

-- ===================================================================
-- 2. MERCHANT
-- ===================================================================
alter table public.merchant
  add column if not exists foto_izin     text,   -- path di bucket dokumen-usaha
  add column if not exists foto_pemilik  text,
  add column if not exists foto_ktp      text,
  add column if not exists foto_tempat   text;

-- Penjaga: pendaftaran toko baru oleh pengguna wajib menyertakan 4 dokumen,
-- dan path dokumen harus berada di folder milik sendiri.
create or replace function public._jaga_merchant() returns trigger
language plpgsql set search_path = public as $$
declare v_folder text;
begin
  if auth.uid() is not null and not public.is_admin() then
    v_folder := auth.uid()::text || '/';
    if (new.foto_izin is not null and left(new.foto_izin, length(v_folder)) <> v_folder)
       or (new.foto_pemilik is not null and left(new.foto_pemilik, length(v_folder)) <> v_folder)
       or (new.foto_ktp is not null and left(new.foto_ktp, length(v_folder)) <> v_folder)
       or (new.foto_tempat is not null and left(new.foto_tempat, length(v_folder)) <> v_folder) then
      raise exception 'Dokumen usaha tidak valid';
    end if;
    if tg_op = 'INSERT' then
      if new.foto_izin is null or new.foto_pemilik is null or new.foto_ktp is null or new.foto_tempat is null then
        raise exception 'Lengkapi dokumen usaha: izin usaha, foto diri, KTP, dan foto lokasi usaha';
      end if;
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
revoke all on function public._jaga_merchant() from public, anon, authenticated;

create or replace function public.ajukan_ulang_merchant() returns void
language plpgsql security definer set search_path = public as $$
declare t merchant;
begin
  select * into t from merchant where pemilik_id = auth.uid();
  if not found then raise exception 'Anda belum mendaftarkan toko'; end if;
  if t.status_verifikasi <> 'ditolak' then raise exception 'Pendaftaran toko tidak dalam status ditolak'; end if;
  if t.foto_izin is null or t.foto_pemilik is null or t.foto_ktp is null or t.foto_tempat is null then
    raise exception 'Lengkapi semua dokumen usaha terlebih dahulu';
  end if;
  perform set_config('jsn.ajukan_ulang', '1', true);
  update merchant set status_verifikasi = 'menunggu', alasan_tolak = null, buka = false
   where pemilik_id = auth.uid();
  perform set_config('jsn.ajukan_ulang', '', true);
end $$;
revoke all on function public.ajukan_ulang_merchant() from public, anon;
grant execute on function public.ajukan_ulang_merchant() to authenticated;

-- Bucket privat dokumen usaha: folder "<user_id>/..."
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('dokumen-usaha', 'dokumen-usaha', false, 5242880, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update
  set public = false, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "dokumen usaha: lihat" on storage.objects;
drop policy if exists "dokumen usaha: unggah" on storage.objects;
drop policy if exists "dokumen usaha: ganti" on storage.objects;
drop policy if exists "dokumen usaha: hapus" on storage.objects;
create policy "dokumen usaha: lihat" on storage.objects for select to authenticated
  using (bucket_id = 'dokumen-usaha'
         and ((storage.foldername(name))[1] = auth.uid()::text or public.is_admin()));
create policy "dokumen usaha: unggah" on storage.objects for insert to authenticated
  with check (bucket_id = 'dokumen-usaha' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "dokumen usaha: ganti" on storage.objects for update to authenticated
  using (bucket_id = 'dokumen-usaha' and (storage.foldername(name))[1] = auth.uid()::text)
  with check (bucket_id = 'dokumen-usaha' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "dokumen usaha: hapus" on storage.objects for delete to authenticated
  using (bucket_id = 'dokumen-usaha'
         and ((storage.foldername(name))[1] = auth.uid()::text or public.is_admin()));

-- ===================================================================
-- 3. Hapus akun: kosongkan juga dokumen baru
-- ===================================================================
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
         foto_stnk = null, foto_pajak = null,
         merk_kendaraan = null, warna_kendaraan = null, tahun_kendaraan = null,
         status_verifikasi = 'ditolak', alasan_tolak = 'Akun dihapus oleh pengguna',
         updated_at = now()
   where profile_id = p_user;
  update merchant
     set buka = false, status_verifikasi = 'ditolak', alasan_tolak = 'Akun dihapus oleh pengguna', no_hp = null,
         foto_izin = null, foto_pemilik = null, foto_ktp = null, foto_tempat = null
   where pemilik_id = p_user;
  perform set_config('jsn.ajukan_ulang', '', true);

  update menu set tersedia = false where merchant_id in (select id from merchant where pemilik_id = p_user);
  update ratings set komentar = null where dari = p_user;
  update profiles set nama = 'Pengguna dihapus', no_hp = null, foto_url = null where id = p_user;
end $$;
revoke all on function public._siapkan_hapus_akun(uuid) from public, anon, authenticated;
grant execute on function public._siapkan_hapus_akun(uuid) to service_role;
