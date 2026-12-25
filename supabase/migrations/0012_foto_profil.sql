-- Jasa Suruh Nagi — 0012: foto profil (wajah) pengguna
--
-- Bucket PUBLIK "foto-profil": foto wajah yang dilihat pelanggan saat mitra menerima order
-- (seperti foto pengemudi di aplikasi ojek online). Berbeda dengan dokumen mitra (privat).
-- Setiap pengguna hanya bisa mengunggah/mengganti/menghapus file di folder "<user_id>/" miliknya.
-- Alamat publik foto disimpan di profiles.foto_url (kolom yang sudah ada).

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('foto-profil', 'foto-profil', true, 2097152, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update
  set public = true, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "foto profil: unggah" on storage.objects;
drop policy if exists "foto profil: ganti" on storage.objects;
drop policy if exists "foto profil: hapus" on storage.objects;

create policy "foto profil: unggah" on storage.objects for insert to authenticated
  with check (bucket_id = 'foto-profil' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "foto profil: ganti" on storage.objects for update to authenticated
  using (bucket_id = 'foto-profil' and (storage.foldername(name))[1] = auth.uid()::text)
  with check (bucket_id = 'foto-profil' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "foto profil: hapus" on storage.objects for delete to authenticated
  using (bucket_id = 'foto-profil' and ((storage.foldername(name))[1] = auth.uid()::text or public.is_admin()));
