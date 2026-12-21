-- Jasa Suruh Nagi — 0002: profil otomatis saat daftar + data kecamatan
-- Jalankan SETELAH 0001_skema_awal.sql

-- ===== Buat baris profiles otomatis setiap ada pengguna baru =====
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, nama, no_hp, foto_url)
  values (
    new.id,
    coalesce(new.raw_user_meta_data->>'full_name',
             new.raw_user_meta_data->>'name',
             split_part(coalesce(new.email, ''), '@', 1),
             'Pengguna'),
    new.phone,
    new.raw_user_meta_data->>'avatar_url'
  )
  on conflict (id) do nothing;
  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- Pengguna tidak boleh menaikkan perannya sendiri menjadi admin.
-- (SQL Editor di dashboard tidak punya auth.uid(), jadi tetap boleh mengubah peran.)
create or replace function public.cegah_ubah_peran() returns trigger
language plpgsql as $$
begin
  if new.peran is distinct from old.peran
     and auth.uid() is not null
     and not public.is_admin() then
    raise exception 'Peran hanya bisa diubah admin';
  end if;
  return new;
end $$;

drop trigger if exists profiles_cegah_peran on public.profiles;
create trigger profiles_cegah_peran
  before update on public.profiles
  for each row execute function public.cegah_ubah_peran();

-- ===== Kecamatan Kabupaten Flores Timur =====
-- PERIKSA dulu dengan data resmi BPS/Pemda sebelum dipakai untuk laporan.
insert into public.wilayah (kecamatan)
select k from (values
  ('Larantuka'), ('Ile Mandiri'), ('Lewolema'), ('Demon Pagong'),
  ('Tanjung Bunga'), ('Titehena'), ('Ile Bura'), ('Wulanggitang'),
  ('Solor Barat'), ('Solor Timur'), ('Solor Selatan'),
  ('Adonara'), ('Adonara Barat'), ('Adonara Tengah'), ('Adonara Timur'),
  ('Wotan Ulumado'), ('Ile Boleng'), ('Witihama'), ('Kelubagolit')
) as v(k)
where not exists (select 1 from public.wilayah w where w.kecamatan = v.k and w.desa is null);
