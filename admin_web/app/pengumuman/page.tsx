"use client";

import { useCallback, useEffect, useState, type FormEvent } from "react";
import { sb, waktu, WARNA_PENGUMUMAN, type Pengumuman } from "@/lib/supabase";

const TARGET = { pelanggan: "Aplikasi pelanggan", mitra: "Aplikasi mitra", semua: "Semua aplikasi" } as const;

type Isian = {
  judul: string;
  isi: string;
  tautan: string;
  warna: string;
  target: Pengumuman["target"];
  mulai: string;
  selesai: string;
  urutan: number;
  aktif: boolean;
  gambar: string | null;
};

const KOSONG: Isian = {
  judul: "",
  isi: "",
  tautan: "",
  warna: "laut",
  target: "pelanggan",
  mulai: "",
  selesai: "",
  urutan: 0,
  aktif: true,
  gambar: null,
};

/** ISO → nilai <input type="datetime-local"> (waktu lokal browser) */
function keLokal(iso: string | null): string {
  if (!iso) return "";
  const d = new Date(iso);
  return new Date(d.getTime() - d.getTimezoneOffset() * 60000).toISOString().slice(0, 16);
}

function statusTayang(p: Pengumuman): { label: string; kelas: string } {
  const now = Date.now();
  if (!p.aktif) return { label: "Nonaktif", kelas: "batal" };
  if (new Date(p.mulai_at).getTime() > now) return { label: "Terjadwal", kelas: "" };
  if (p.selesai_at && new Date(p.selesai_at).getTime() <= now) return { label: "Berakhir", kelas: "batal" };
  return { label: "Tayang", kelas: "selesai" };
}

export default function HalamanPengumuman() {
  const [list, setList] = useState<Pengumuman[]>([]);
  const [isian, setIsian] = useState<Isian>(KOSONG);
  const [editId, setEditId] = useState<number | null>(null);
  const [file, setFile] = useState<File | null>(null);
  const [proses, setProses] = useState(false);
  const [pesan, setPesan] = useState("");

  const muat = useCallback(async () => {
    const { data, error } = await sb()
      .from("pengumuman")
      .select("*")
      .order("aktif", { ascending: false })
      .order("urutan")
      .order("dibuat_at", { ascending: false });
    if (error) setPesan("Gagal memuat: " + error.message);
    else setList((data ?? []) as Pengumuman[]);
  }, []);

  useEffect(() => {
    muat();
  }, [muat]);

  function ubah<K extends keyof Isian>(k: K, v: Isian[K]) {
    setIsian((s) => ({ ...s, [k]: v }));
  }

  function mulaiEdit(p: Pengumuman) {
    setEditId(p.id);
    setFile(null);
    setIsian({
      judul: p.judul,
      isi: p.isi ?? "",
      tautan: p.tautan ?? "",
      warna: p.warna,
      target: p.target,
      mulai: keLokal(p.mulai_at),
      selesai: keLokal(p.selesai_at),
      urutan: p.urutan,
      aktif: p.aktif,
      gambar: p.gambar,
    });
    window.scrollTo({ top: 0, behavior: "smooth" });
  }

  function batal() {
    setEditId(null);
    setIsian(KOSONG);
    setFile(null);
  }

  async function simpan(e: FormEvent) {
    e.preventDefault();
    setProses(true);
    setPesan("");
    let gambar = isian.gambar;
    if (file) {
      if (file.size > 2 * 1024 * 1024) {
        setProses(false);
        setPesan("Gagal: gambar maksimal 2 MB.");
        return;
      }
      const ext = (file.name.split(".").pop() || "jpg").toLowerCase();
      const path = `banner-${Date.now()}.${ext}`;
      const up = await sb().storage.from("promo").upload(path, file, { contentType: file.type, upsert: false });
      if (up.error) {
        setProses(false);
        setPesan("Gagal mengunggah gambar: " + up.error.message);
        return;
      }
      gambar = sb().storage.from("promo").getPublicUrl(path).data.publicUrl;
    }
    const baris = {
      judul: isian.judul.trim(),
      isi: isian.isi.trim() || null,
      tautan: isian.tautan.trim() || null,
      warna: isian.warna,
      target: isian.target,
      mulai_at: isian.mulai ? new Date(isian.mulai).toISOString() : new Date().toISOString(),
      selesai_at: isian.selesai ? new Date(isian.selesai).toISOString() : null,
      urutan: Number(isian.urutan) || 0,
      aktif: isian.aktif,
      gambar,
    };
    const { error } = editId
      ? await sb().from("pengumuman").update(baris).eq("id", editId)
      : await sb().from("pengumuman").insert(baris);
    setProses(false);
    if (error) {
      setPesan("Gagal: " + error.message);
      return;
    }
    setPesan(editId ? "Perubahan disimpan." : "Pengumuman ditambahkan.");
    batal();
    muat();
  }

  async function aktifkan(p: Pengumuman) {
    const { error } = await sb().from("pengumuman").update({ aktif: !p.aktif }).eq("id", p.id);
    if (error) alert("Gagal: " + error.message);
    muat();
  }

  async function hapus(p: Pengumuman) {
    if (!confirm(`Hapus pengumuman "${p.judul}"?`)) return;
    const { error } = await sb().from("pengumuman").delete().eq("id", p.id);
    if (error) alert("Gagal: " + error.message);
    muat();
  }

  async function siarkan(p: Pengumuman) {
    const ulang = p.dikirim_notif_at ? `\n\nCatatan: sudah pernah dikirim ${waktu(p.dikirim_notif_at)}.` : "";
    if (!confirm(`Kirim "${p.judul}" sebagai notifikasi ke ${TARGET[p.target].toLowerCase()}?${ulang}`)) return;
    const { data, error } = await sb().rpc("siarkan_pengumuman", { p_id: p.id });
    if (error) alert("Gagal: " + error.message);
    else alert(`Dikirim ke ${data ?? 0} perangkat.`);
    muat();
  }

  const [w1, w2] = WARNA_PENGUMUMAN[isian.warna] ?? WARNA_PENGUMUMAN.laut;
  const pratinjauGambar = file ? URL.createObjectURL(file) : isian.gambar;

  return (
    <>
      <div className="judul">
        <h1>Pengumuman &amp; Promo</h1>
        <span className="redup">Tampil sebagai banner di beranda aplikasi</span>
      </div>

      <div className="dua-kolom" style={{ marginTop: 0 }}>
        <form className="kartu" onSubmit={simpan}>
          <strong>{editId ? "Ubah pengumuman" : "Pengumuman baru"}</strong>
          <div style={{ display: "grid", gap: 10, marginTop: 10 }}>
            <label>
              Judul <span className="redup">({isian.judul.length}/80)</span>
              <input value={isian.judul} maxLength={80} onChange={(e) => ubah("judul", e.target.value)} required placeholder="Gratis ongkir minggu ini!" />
            </label>
            <label>
              Isi singkat <span className="redup">({isian.isi.length}/300)</span>
              <textarea rows={2} maxLength={300} value={isian.isi} onChange={(e) => ubah("isi", e.target.value)} placeholder="Berlaku untuk Ojek di Larantuka, 25–31 Desember." />
            </label>
            <div className="form-baris">
              <label>
                Tampil di
                <select value={isian.target} onChange={(e) => ubah("target", e.target.value as Isian["target"])}>
                  {Object.entries(TARGET).map(([k, v]) => (
                    <option key={k} value={k}>{v}</option>
                  ))}
                </select>
              </label>
              <label>
                Urutan
                <input type="number" value={isian.urutan} onChange={(e) => ubah("urutan", Number(e.target.value))} />
              </label>
            </div>
            <div>
              Warna
              <div className="chip-baris">
                {Object.entries(WARNA_PENGUMUMAN).map(([k, [a, b]]) => (
                  <button
                    key={k}
                    type="button"
                    title={k}
                    className={"bulat-warna" + (isian.warna === k ? " dipilih" : "")}
                    style={{ background: `linear-gradient(135deg, ${a}, ${b})` }}
                    onClick={() => ubah("warna", k)}
                  />
                ))}
              </div>
            </div>
            <div className="form-baris">
              <label>
                Mulai tayang
                <input type="datetime-local" value={isian.mulai} onChange={(e) => ubah("mulai", e.target.value)} />
              </label>
              <label>
                Berakhir <span className="redup">(kosong = terus)</span>
                <input type="datetime-local" value={isian.selesai} onChange={(e) => ubah("selesai", e.target.value)} />
              </label>
            </div>
            <label>
              Tautan saat diketuk <span className="redup">(opsional, mis. https://wa.me/62812…)</span>
              <input value={isian.tautan} onChange={(e) => ubah("tautan", e.target.value)} placeholder="https://…" />
            </label>
            <label>
              Gambar <span className="redup">(opsional, maks. 2 MB, ditampilkan di kanan banner)</span>
              <input type="file" accept="image/jpeg,image/png,image/webp" onChange={(e) => setFile(e.target.files?.[0] ?? null)} />
            </label>
            {isian.gambar && !file && (
              <button type="button" className="garis kecil" style={{ justifySelf: "start" }} onClick={() => ubah("gambar", null)}>
                Hapus gambar
              </button>
            )}
            <label style={{ display: "flex", gap: 8, alignItems: "center" }}>
              <input type="checkbox" style={{ width: "auto" }} checked={isian.aktif} onChange={(e) => ubah("aktif", e.target.checked)} />
              Aktif
            </label>
            <div style={{ display: "flex", gap: 8 }}>
              <button disabled={proses}>{proses ? "Menyimpan…" : editId ? "Simpan perubahan" : "Tambah"}</button>
              {editId && (
                <button type="button" className="garis" onClick={batal}>
                  Batal
                </button>
              )}
            </div>
            {pesan && <p className={pesan.startsWith("Gagal") ? "galat" : "redup"}>{pesan}</p>}
          </div>
        </form>

        <div className="kartu">
          <strong>Pratinjau di HP</strong>
          <div className="hp-pratinjau">
            <div className="banner" style={{ background: `linear-gradient(135deg, ${w1}, ${w2})` }}>
              <div className="banner-teks">
                <b>{isian.judul || "Judul pengumuman"}</b>
                <span>{isian.isi || "Isi singkat pengumuman tampil di sini."}</span>
                {isian.tautan && <em>Lihat selengkapnya ›</em>}
              </div>
              {pratinjauGambar && (
                // eslint-disable-next-line @next/next/no-img-element
                <img src={pratinjauGambar} alt="" />
              )}
            </div>
          </div>
          <p className="redup kecil">
            Banner bergeser otomatis bila ada lebih dari satu pengumuman. Urutan kecil tampil lebih dulu.
          </p>
        </div>
      </div>

      <table style={{ marginTop: 16 }}>
        <thead>
          <tr>
            <th>Pengumuman</th>
            <th>Tampil di</th>
            <th>Jadwal</th>
            <th>Status</th>
            <th>Notifikasi</th>
            <th></th>
          </tr>
        </thead>
        <tbody>
          {list.map((p) => {
            const st = statusTayang(p);
            const [a, b] = WARNA_PENGUMUMAN[p.warna] ?? WARNA_PENGUMUMAN.laut;
            return (
              <tr key={p.id}>
                <td>
                  <span className="bulat-warna kecil" style={{ background: `linear-gradient(135deg, ${a}, ${b})` }} />{" "}
                  <strong>{p.judul}</strong>
                  {p.isi && <div className="redup kecil">{p.isi}</div>}
                </td>
                <td>{TARGET[p.target]}</td>
                <td className="redup">
                  {waktu(p.mulai_at)}
                  {p.selesai_at ? ` – ${waktu(p.selesai_at)}` : " – terus"}
                </td>
                <td>
                  <span className={"lencana " + st.kelas}>{st.label}</span>
                </td>
                <td className="redup">{p.dikirim_notif_at ? `Terkirim ${waktu(p.dikirim_notif_at)}` : "-"}</td>
                <td style={{ whiteSpace: "nowrap" }}>
                  <button className="garis kecil" onClick={() => mulaiEdit(p)}>Ubah</button>{" "}
                  <button className="garis kecil" onClick={() => aktifkan(p)}>{p.aktif ? "Nonaktifkan" : "Aktifkan"}</button>{" "}
                  <button className="garis kecil" onClick={() => siarkan(p)}>Kirim notif</button>{" "}
                  <button className="bahaya kecil" onClick={() => hapus(p)}>Hapus</button>
                </td>
              </tr>
            );
          })}
          {list.length === 0 && (
            <tr>
              <td colSpan={6} className="kosong">Belum ada pengumuman.</td>
            </tr>
          )}
        </tbody>
      </table>
    </>
  );
}
