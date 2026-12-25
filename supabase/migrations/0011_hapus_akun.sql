-- Jasa Suruh Nagi — 0011: hapus akun (wajib Google Play)
--
-- Dipanggil HANYA oleh Edge Function "hapus-akun" (memakai secret key) sebelum akun login dihapus.
-- Data pribadi dikosongkan; riwayat order tetap ada tanpa nama/nomor HP (untuk laporan & keluhan),
-- sesuai Kebijakan Privasi. Akun login dihapus dengan "soft delete" oleh Edge Function,
-- sehingga baris profil (rujukan order) tetap ada tetapi tidak bisa lagi dipakai login.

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
    select 1 from orders
     where (pelanggan_id = p_user or mitra_id = p_user)
       and status in ('menunggu', 'diterima', 'dijemput', 'dalam_perjalanan')
  ) then
    raise exception 'Masih ada order yang berjalan. Selesaikan atau batalkan dulu, lalu coba lagi.';
  end if;

  -- Notifikasi & tawaran yang masih terbuka
  delete from device_tokens where user_id = p_user;
  update order_tawaran set kedaluwarsa_at = now()
   where mitra_id = p_user and status = 'ditawarkan';

  -- Data mitra: kosongkan identitas & dokumen (file foto dihapus oleh Edge Function).
  -- Penanda jsn.ajukan_ulang mengizinkan perubahan status melewati penjaga verifikasi.
  perform set_config('jsn.ajukan_ulang', '1', true);
  update mitra
     set aktif = false, plat = null, lokasi_terakhir = null,
         foto_diri = null, foto_ktp = null, foto_sim = null, foto_kendaraan = null,
         status_verifikasi = 'ditolak', alasan_tolak = 'Akun dihapus oleh pengguna',
         updated_at = now()
   where profile_id = p_user;
  perform set_config('jsn.ajukan_ulang', '', true);

  -- Komentar rating yang ditulis pengguna ini (nilai bintang tetap untuk statistik)
  update ratings set komentar = null where dari = p_user;

  -- Profil: anonim
  update profiles
     set nama = 'Pengguna dihapus', no_hp = null, foto_url = null
   where id = p_user;
end $$;

revoke all on function public._siapkan_hapus_akun(uuid) from public, anon, authenticated;
grant execute on function public._siapkan_hapus_akun(uuid) to service_role;
