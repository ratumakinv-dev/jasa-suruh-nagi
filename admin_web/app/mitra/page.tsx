"use client";

import { useCallback, useEffect, useState, type FormEvent } from "react";
import { sb, linkWa, waktu, type Mitra } from "@/lib/supabase";

export default function HalamanMitra() {
  const [list, setList] = useState<Mitra[]>([]);
  const [error, setError] = useState("");

  const muat = useCallback(async () => {
    const { data, error } = await sb()
      .from("mitra_admin")
      .select("*")
      .order("status_verifikasi")
      .order("nama");
    if (error) setError(error.message);
    else setList((data ?? []) as Mitra[]);
  }, []);

  useEffect(() => {
    muat();
  }, [muat]);

  async function ubah(id: string, isi: Partial<Pick<Mitra, "aktif" | "status_verifikasi">>) {
    const { error } = await sb().from("mitra").update(isi).eq("profile_id", id);
    if (error) alert("Gagal: " + error.message);
    muat();
  }

  return (
    <>
      <div className="judul">
        <h1>Mitra</h1>
        <span className="redup">{list.filter((m) => m.aktif).length} aktif dari {list.length}</span>
      </div>
      {list.some((m) => m.status_verifikasi === "menunggu") && (
        <div className="kartu" style={{ marginBottom: 12, borderLeft: "4px solid var(--tenun)" }}>
          <strong>{list.filter((m) => m.status_verifikasi === "menunggu").length} pendaftar menunggu verifikasi.</strong>{" "}
          Periksa data & hubungi lewat WA, lalu ubah kolom Verifikasi menjadi <em>Disetujui</em>.
        </div>
      )}
      <TambahMitra onSelesai={muat} />
      {error && <p className="galat">{error}</p>}
      <table style={{ marginTop: 16 }}>
        <thead>
          <tr>
            <th>Nama</th><th>No HP</th><th>Kendaraan</th><th>Plat</th>
            <th>Rating</th><th>Selesai</th>
            <th>Verifikasi</th><th>Status</th><th>Diubah</th><th></th>
          </tr>
        </thead>
        <tbody>
          {list.map((m) => {
            const wa = linkWa(m.no_hp, `Halo ${m.nama}, ini admin Jasa Suruh Nagi.`);
            return (
              <tr key={m.profile_id}>
                <td><strong>{m.nama}</strong></td>
                <td>{m.no_hp}</td>
                <td>{m.kendaraan}</td>
                <td>{m.plat ?? "-"}</td>
                <td>
                  {m.rating_rata != null ? (
                    <span title={`${m.jumlah_rating} penilaian`}>★ {Number(m.rating_rata).toFixed(1)} <span className="redup">({m.jumlah_rating})</span></span>
                  ) : (
                    <span className="redup">-</span>
                  )}
                </td>
                <td>{m.order_selesai ?? 0}</td>
                <td>
                  <select
                    value={m.status_verifikasi}
                    onChange={(e) => ubah(m.profile_id, { status_verifikasi: e.target.value as Mitra["status_verifikasi"] })}
                  >
                    <option value="menunggu">Menunggu</option>
                    <option value="disetujui">Disetujui</option>
                    <option value="ditolak">Ditolak</option>
                  </select>
                </td>
                <td>
                  <button
                    className={m.aktif ? "kecil" : "garis kecil"}
                    onClick={() => ubah(m.profile_id, { aktif: !m.aktif })}
                  >
                    {m.aktif ? "Aktif" : "Istirahat"}
                  </button>
                </td>
                <td className="redup">{waktu(m.updated_at)}</td>
                <td>{wa && <a className="tombol garis kecil" href={wa} target="_blank" rel="noreferrer">WA</a>}</td>
              </tr>
            );
          })}
          {list.length === 0 && (
            <tr><td colSpan={10} className="kosong">Belum ada mitra. Tambahkan di atas.</td></tr>
          )}
        </tbody>
      </table>
    </>
  );
}

function TambahMitra({ onSelesai }: { onSelesai: () => void }) {
  const [nama, setNama] = useState("");
  const [hp, setHp] = useState("");
  const [kendaraan, setKendaraan] = useState("motor");
  const [plat, setPlat] = useState("");
  const [proses, setProses] = useState(false);
  const [pesan, setPesan] = useState("");

  async function simpan(e: FormEvent) {
    e.preventDefault();
    setProses(true);
    setPesan("");
    const { data } = await sb().auth.getSession();
    const res = await fetch("/api/mitra", {
      method: "POST",
      headers: {
        "content-type": "application/json",
        authorization: `Bearer ${data.session?.access_token ?? ""}`,
      },
      body: JSON.stringify({ nama, no_hp: hp, kendaraan, plat }),
    });
    const hasil = await res.json().catch(() => ({}));
    setProses(false);
    if (!res.ok) {
      setPesan("Gagal: " + (hasil.error ?? res.statusText));
      return;
    }
    setPesan(`${nama} ditambahkan.`);
    setNama(""); setHp(""); setPlat("");
    onSelesai();
  }

  return (
    <form className="kartu" onSubmit={simpan}>
      <strong>Tambah mitra</strong>
      <div className="form-baris" style={{ marginTop: 10 }}>
        <label>Nama<input value={nama} onChange={(e) => setNama(e.target.value)} required /></label>
        <label>No HP / WA<input value={hp} onChange={(e) => setHp(e.target.value)} placeholder="0812…" required /></label>
        <label>
          Kendaraan
          <select value={kendaraan} onChange={(e) => setKendaraan(e.target.value)}>
            <option value="motor">Motor</option>
            <option value="mobil">Mobil</option>
            <option value="pickup">Pick-up</option>
          </select>
        </label>
        <label>Plat<input value={plat} onChange={(e) => setPlat(e.target.value)} placeholder="EB 1234 XX" /></label>
        <button disabled={proses}>{proses ? "Menyimpan…" : "Tambah"}</button>
      </div>
      {pesan && <p className={pesan.startsWith("Gagal") ? "galat" : "redup"}>{pesan}</p>}
    </form>
  );
}
