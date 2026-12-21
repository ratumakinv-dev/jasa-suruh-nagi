"use client";

import { useEffect, useState } from "react";
import { sb, rupiah } from "@/lib/supabase";

type Layanan = {
  kode: string;
  nama: string;
  tarif_dasar: number;
  tarif_per_km: number;
  tarif_minimum: number;
  aktif: boolean;
};

export default function HalamanTarif() {
  const [list, setList] = useState<Layanan[]>([]);
  const [simpan, setSimpan] = useState<string | null>(null);

  useEffect(() => {
    sb().from("layanan").select("*").order("kode").then(({ data }) => setList((data ?? []) as Layanan[]));
  }, []);

  function ganti(kode: string, kolom: keyof Layanan, nilai: number | boolean | string) {
    setList((l) => l.map((x) => (x.kode === kode ? { ...x, [kolom]: nilai } : x)));
  }

  async function simpanBaris(l: Layanan) {
    setSimpan(l.kode);
    const { error } = await sb()
      .from("layanan")
      .update({
        nama: l.nama,
        tarif_dasar: l.tarif_dasar,
        tarif_per_km: l.tarif_per_km,
        tarif_minimum: l.tarif_minimum,
        aktif: l.aktif,
      })
      .eq("kode", l.kode);
    setSimpan(null);
    if (error) alert("Gagal: " + error.message);
  }

  const contoh = (l: Layanan, km: number) =>
    Math.max(l.tarif_minimum, l.tarif_dasar + Math.ceil(km * 1.3 * l.tarif_per_km));

  return (
    <>
      <div className="judul">
        <h1>Tarif layanan</h1>
        <span className="redup">
          Tarif = dasar + (jarak garis lurus × 1,3 × per km), tidak kurang dari minimum
        </span>
      </div>
      <table>
        <thead>
          <tr>
            <th>Layanan</th><th>Tarif dasar</th><th>Per km</th><th>Minimum</th>
            <th>Contoh 2 km</th><th>Contoh 5 km</th><th>Tampil</th><th></th>
          </tr>
        </thead>
        <tbody>
          {list.map((l) => (
            <tr key={l.kode}>
              <td><input value={l.nama} onChange={(e) => ganti(l.kode, "nama", e.target.value)} /></td>
              {(["tarif_dasar", "tarif_per_km", "tarif_minimum"] as const).map((k) => (
                <td key={k}>
                  <input
                    type="number"
                    min={0}
                    step={500}
                    value={l[k]}
                    onChange={(e) => ganti(l.kode, k, Number(e.target.value))}
                  />
                </td>
              ))}
              <td>{rupiah(contoh(l, 2))}</td>
              <td>{rupiah(contoh(l, 5))}</td>
              <td>
                <input
                  type="checkbox"
                  style={{ width: "auto" }}
                  checked={l.aktif}
                  onChange={(e) => ganti(l.kode, "aktif", e.target.checked)}
                />
              </td>
              <td>
                <button className="kecil" disabled={simpan === l.kode} onClick={() => simpanBaris(l)}>
                  {simpan === l.kode ? "…" : "Simpan"}
                </button>
              </td>
            </tr>
          ))}
        </tbody>
      </table>
    </>
  );
}
