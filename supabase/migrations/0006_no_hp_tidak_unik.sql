-- Jasa Suruh Nagi — 0006: nomor HP boleh dipakai lebih dari satu akun
-- (mis. orang yang sama punya akun pelanggan dan akun mitra dengan Gmail berbeda).
alter table public.profiles drop constraint if exists profiles_no_hp_key;
create index if not exists profiles_no_hp_idx on public.profiles (no_hp);
