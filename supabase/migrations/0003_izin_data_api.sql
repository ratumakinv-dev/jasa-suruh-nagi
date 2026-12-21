-- Jasa Suruh Nagi — 0003: izin akses Data API
-- Proyek Supabase baru (sejak 30 Mei 2026) tidak lagi memberi GRANT otomatis
-- ke anon/authenticated, sehingga aplikasi mendapat error 42501
-- "permission denied for table ...". RLS tetap membatasi baris mana yang boleh.
-- Pengguna belum login (anon) sengaja TIDAK diberi akses apa pun.

grant usage on schema public to authenticated, service_role;

-- Data referensi: semua pengguna login boleh baca; ubah dibatasi RLS (admin saja)
grant select, insert, update, delete on public.layanan to authenticated;
grant select, insert, update, delete on public.wilayah to authenticated;
grant usage, select on sequence public.wilayah_id_seq to authenticated;

-- Data pengguna & order (baris dibatasi RLS)
grant select, insert, update on public.profiles     to authenticated;
grant select, insert, update on public.mitra        to authenticated;
grant select, insert, update on public.orders       to authenticated;
grant select                 on public.order_events to authenticated;
grant select, insert         on public.ratings      to authenticated;

-- Fungsi yang dipanggil aplikasi
grant execute on function public.hitung_tarif(text, geography, geography) to authenticated;
grant execute on function public.mitra_terdekat(geography, int, int)      to authenticated;
grant execute on function public.is_admin()                               to authenticated;

-- service_role (dipakai server/Edge Function nanti, melewati RLS)
grant all on all tables    in schema public to service_role;
grant all on all sequences in schema public to service_role;
grant execute on all functions in schema public to service_role;
