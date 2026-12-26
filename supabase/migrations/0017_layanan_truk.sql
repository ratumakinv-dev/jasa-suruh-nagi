-- Jasa Suruh Nagi — 0017: layanan Truk terpisah dari Mobil Pickup
--   pickup → hanya mitra pick-up;  truk → hanya mitra truk.
update public.layanan set nama = 'Mobil Pickup' where kode = 'pickup';

insert into public.layanan (kode, nama, tarif_dasar, tarif_per_km, tarif_minimum, aktif) values
  ('truk', 'Truk', 50000, 10000, 100000, true)
on conflict (kode) do nothing;

create or replace function public._kendaraan_cocok(p_layanan text, p_kendaraan text) returns boolean
language sql immutable as $$
  select case p_layanan
    when 'ojek'   then p_kendaraan in ('motor', 'motor_matic')
    when 'mobil'  then p_kendaraan in ('mobil', 'minibus')
    when 'pickup' then p_kendaraan = 'pickup'
    when 'truk'   then p_kendaraan = 'truk'
    else p_kendaraan in ('motor', 'motor_matic', 'bentor')
  end
$$;
