"use client";

import { useCallback, useEffect, useState } from "react";
import { sb, linkWa, waktu, rupiah } from "@/lib/supabase";

type Toko = {
  id: string;
  nama: string;
  kategori: string;
  deskripsi: string | null;
  no_hp: string | null;
  alamat: string | null;
  foto: string | null;
  jam_buka: string | null;
  buka: boolean;
  status_verifikasi: "menunggu" | "disetujui" | "ditolak";
  alasan_tolak: string | null;
  foto_izin: string | null;
  foto_pemilik: string | null;
  foto_ktp: string | null;
  foto_tempat: string | null;
  dibuat_at: string;
  pemilik: { nama: string | null } | null;
  menu: { count: number }[];
};

type Menu = { id: number; nama: string; harga: number; foto: string | null; tersedia: boolean; kategori: string | null };

const KATEGORI: Record<string, string> = { makanan: "Makanan", minuman: "Minuman", kue: "Kue & jajanan", lainnya: "Lainnya" };
const DOKUMEN_USAHA: { kolom: "foto_izin" | "foto_pemilik" | "foto_ktp" | "foto_tempat"; label: string }[] = [
  { kolom: "foto_izin", label: "Izin / identitas usaha" },
  { kolom: "foto_pemilik", label: "Foto diri pemilik" },
  { kolom: "foto_ktp", label: "KTP pemilik" },
  { kolom: "foto_tempat", label: "Lokasi / tempat usaha" },
];
const ALASAN = ["Foto izin usaha tidak jelas", "KTP tidak sesuai dengan pemilik", "Foto toko kurang jelas", "Lokasi di peta tidak sesuai", "Nomor HP tidak bisa dihubungi", "Data toko belum lengkap"];

export default function HalamanMerchant() {
  const [list, setList] = useState<Toko[]>([]);
  const [filter, setFilter] = useState<"semua" | "menunggu" | "disetujui" | "ditolak">("semua");
  const [periksa, setPeriksa] = useState<Toko | null>(null);
  const [galat, setGalat] = useState("");

  const muat = useCallback(async () => {
    const { data, error } = await sb()
      .from("merchant")
      .select(
        "id, nama, kategori, deskripsi, no_hp, alamat, foto, jam_buka, buka, status_verifikasi, alasan_tolak, foto_izin, foto_pemilik, foto_ktp, foto_tempat, dibuat_at, pemilik:profiles!merchant_pemilik_id_fkey(nama), menu(count)",
      )
      .order("dibuat_at", { ascending: false });
    if (error) setGalat(error.message);
    else setList((data ?? []) as unknown as Toko[]);
  }, []);

  useEffect(() => {
    muat();
  }, [muat]);

  const tampil = list.filter((t) => filter === "semua" || t.status_verifikasi === filter);
  const menunggu = list.filter((t) => t.status_verifikasi === "menunggu").length;

  return (
    <>
      <div className="judul">
        <h1>Merchant</h1>
        <div className="tab">
          {(["semua", "menunggu", "disetujui", "ditolak"] as const).map((f) => (
            <button key={f} className={filter === f ? "aktif" : ""} onClick={() => setFilter(f)}>
              {f === "semua" ? "Semua" : f === "menunggu" ? `Menunggu (${menunggu})` : f === "disetujui" ? "Disetujui" : "Ditolak"}
            </button>
          ))}
        </div>
      </div>
      {galat && <p className="galat">Gagal memuat: {galat}</p>}
      <table>
        <thead>
          <tr>
            <th>Toko</th>
            <th>Pemilik</th>
            <th>Menu</th>
            <th>Status</th>
            <th>Buka</th>
            <th>Didaftarkan</th>
          </tr>
        </thead>
        <tbody>
          {tampil.map((t) => (
            <tr key={t.id}>
              <td>
                <div style={{ display: "flex", gap: 10, alignItems: "center" }}>
                  {t.foto ? (
                    // eslint-disable-next-line @next/next/no-img-element
                    <img src={t.foto} alt="" style={{ width: 44, height: 44, objectFit: "cover", borderRadius: 10 }} />
                  ) : (
                    <div style={{ width: 44, height: 44, borderRadius: 10, background: "#f3f5f7" }} />
                  )}
                  <div>
                    <strong>{t.nama}</strong>
                    <div className="redup kecil">{KATEGORI[t.kategori] ?? t.kategori} · {t.jam_buka ?? "-"}</div>
                  </div>
                </div>
              </td>
              <td>
                {t.pemilik?.nama ?? "-"}
                <div className="redup kecil">{t.no_hp ? `+${t.no_hp}` : ""}</div>
              </td>
              <td>{t.menu?.[0]?.count ?? 0}</td>
              <td>
                <span className={"lencana " + (t.status_verifikasi === "menunggu" ? "menunggu" : t.status_verifikasi === "disetujui" ? "selesai" : "batal")}>
                  {t.status_verifikasi === "menunggu" ? "Menunggu" : t.status_verifikasi === "disetujui" ? "Disetujui" : "Ditolak"}
                </span>{" "}
                <button className="garis kecil" onClick={() => setPeriksa(t)}>
                  Periksa
                </button>
              </td>
              <td>{t.buka ? <span className="lencana selesai">Buka</span> : <span className="redup">Tutup</span>}</td>
              <td className="redup">{waktu(t.dibuat_at)}</td>
            </tr>
          ))}
          {!tampil.length && (
            <tr>
              <td colSpan={6} className="kosong">
                Belum ada merchant. Pemilik toko mendaftar lewat aplikasi JSN Merchant.
              </td>
            </tr>
          )}
        </tbody>
      </table>
      {periksa && (
        <PeriksaToko
          toko={periksa}
          onTutup={() => setPeriksa(null)}
          onSelesai={() => {
            setPeriksa(null);
            muat();
          }}
        />
      )}
    </>
  );
}

function PeriksaToko({ toko, onTutup, onSelesai }: { toko: Toko; onTutup: () => void; onSelesai: () => void }) {
  const [menu, setMenu] = useState<Menu[]>([]);
  const [lokasi, setLokasi] = useState<{ lat: number; lng: number } | null>(null);
  const [alasan, setAlasan] = useState(toko.alasan_tolak ?? "");
  const [proses, setProses] = useState(false);
  const [galat, setGalat] = useState("");
  const [dok, setDok] = useState<Record<string, string>>({});

  useEffect(() => {
    const path = DOKUMEN_USAHA.map((d) => toko[d.kolom]).filter((p): p is string => !!p);
    if (path.length)
      sb()
        .storage.from("dokumen-usaha")
        .createSignedUrls(path, 600)
        .then(({ data, error }) => {
          if (error) setGalat("Gagal memuat dokumen: " + error.message);
          const peta: Record<string, string> = {};
          for (const d of data ?? []) if (d.path && d.signedUrl) peta[d.path] = d.signedUrl;
          setDok(peta);
        });
  }, [toko]);

  useEffect(() => {
    sb()
      .from("menu")
      .select("id, nama, harga, foto, tersedia, kategori")
      .eq("merchant_id", toko.id)
      .order("id")
      .then(({ data }) => setMenu((data ?? []) as Menu[]));
    sb()
      .from("merchant")
      .select("lokasi")
      .eq("id", toko.id)
      .single()
      .then(({ data }) => {
        const v = (data as { lokasi?: unknown } | null)?.lokasi;
        const p = bacaTitik(v);
        if (p) setLokasi(p);
      });
  }, [toko.id]);

  async function putuskan(status: "disetujui" | "ditolak") {
    setGalat("");
    if (status === "ditolak" && !alasan.trim()) {
      setGalat("Tuliskan alasan penolakan.");
      return;
    }
    setProses(true);
    const { error } = await sb().rpc("verifikasi_merchant", {
      p_merchant: toko.id,
      p_status: status,
      p_alasan: status === "ditolak" ? alasan.trim() : null,
    });
    setProses(false);
    if (error) setGalat(error.message);
    else onSelesai();
  }

  const wa = linkWa(toko.no_hp, `Halo, ini admin Jasa Suruh Nagi tentang pendaftaran toko ${toko.nama}.`);

  return (
    <div className="latar-modal" onClick={onTutup}>
      <div className="modal" onClick={(e) => e.stopPropagation()}>
        <div className="judul-kartu">
          <div>
            <h2 style={{ margin: 0 }}>{toko.nama}</h2>
            <span className="redup">
              {KATEGORI[toko.kategori] ?? toko.kategori} · {toko.jam_buka ?? "-"} · pemilik {toko.pemilik?.nama ?? "-"}
            </span>
          </div>
          <button className="garis kecil" onClick={onTutup}>
            Tutup
          </button>
        </div>
        {toko.foto && (
          // eslint-disable-next-line @next/next/no-img-element
          <img src={toko.foto} alt="" style={{ width: "100%", maxHeight: 260, objectFit: "cover", borderRadius: 14, marginTop: 12 }} />
        )}
        <p style={{ marginTop: 10 }}>
          {toko.deskripsi ?? <span className="redup">Tanpa deskripsi</span>}
          <br />
          <span className="redup">Alamat:</span> {toko.alamat ?? "-"}{" "}
          {lokasi && (
            <a href={`https://www.google.com/maps?q=${lokasi.lat},${lokasi.lng}`} target="_blank" rel="noreferrer">
              (lihat di peta)
            </a>
          )}
        </p>
        <strong>Dokumen usaha</strong>
        {!DOKUMEN_USAHA.every((d) => toko[d.kolom]) && (
          <p className="galat" style={{ marginTop: 6 }}>Dokumen belum lengkap.</p>
        )}
        <div className="grid-dokumen">
          {DOKUMEN_USAHA.map((d) => {
            const path = toko[d.kolom];
            const src = path ? dok[path] : undefined;
            return (
              <figure key={d.kolom}>
                {src ? (
                  <a href={src} target="_blank" rel="noreferrer">
                    {/* eslint-disable-next-line @next/next/no-img-element */}
                    <img src={src} alt={d.label} />
                  </a>
                ) : (
                  <div className="kosong-foto">{path ? "Memuat…" : "Belum diunggah"}</div>
                )}
                <figcaption>{d.label}</figcaption>
              </figure>
            );
          })}
        </div>
        <strong>Menu ({menu.length})</strong>
        <div className="grid-dokumen">
          {menu.map((m) => (
            <figure key={m.id}>
              {m.foto ? (
                // eslint-disable-next-line @next/next/no-img-element
                <img src={m.foto} alt={m.nama} />
              ) : (
                <div className="kosong-foto">Tanpa foto</div>
              )}
              <figcaption>
                {m.nama} · {rupiah(m.harga)} {m.tersedia ? "" : "(habis)"}
              </figcaption>
            </figure>
          ))}
        </div>
        <label style={{ display: "block", marginTop: 14 }}>
          <strong>Alasan penolakan</strong> <span className="redup">(dikirim ke pemilik bila ditolak)</span>
          <textarea rows={2} value={alasan} onChange={(e) => setAlasan(e.target.value)} />
        </label>
        <div className="chip-baris">
          {ALASAN.map((a) => (
            <button key={a} type="button" className="garis kecil" onClick={() => setAlasan(a)}>
              {a}
            </button>
          ))}
        </div>
        {galat && <p className="galat">{galat}</p>}
        <div className="aksi-modal">
          {wa && (
            <a className="tombol garis kecil" href={wa} target="_blank" rel="noreferrer">
              Hubungi WA
            </a>
          )}
          <span style={{ flex: 1 }} />
          <button className="bahaya" disabled={proses} onClick={() => putuskan("ditolak")}>
            Tolak
          </button>
          <button disabled={proses} onClick={() => putuskan("disetujui")}>
            {proses ? "Menyimpan…" : "Setujui"}
          </button>
        </div>
      </div>
    </div>
  );
}

/** Kolom geography dari Supabase: hex EWKB atau GeoJSON. */
function bacaTitik(v: unknown): { lat: number; lng: number } | null {
  if (!v) return null;
  if (typeof v === "object" && v !== null && "coordinates" in v) {
    const c = (v as { coordinates: number[] }).coordinates;
    return { lat: c[1], lng: c[0] };
  }
  if (typeof v !== "string") return null;
  try {
    const b = new Uint8Array(v.match(/.{2}/g)!.map((h) => parseInt(h, 16)));
    const dv = new DataView(b.buffer);
    const le = b[0] === 1;
    const jenis = dv.getUint32(1, le);
    let o = 5;
    if (jenis & 0x20000000) o += 4;
    return { lng: dv.getFloat64(o, le), lat: dv.getFloat64(o + 8, le) };
  } catch {
    return null;
  }
}
