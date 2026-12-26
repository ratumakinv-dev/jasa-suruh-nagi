"use client";

import { useEffect, useState } from "react";
import { sb, linkWa, waktu, KENDARAAN, type Mitra } from "@/lib/supabase";

const DOKUMEN: { kolom: keyof Mitra; label: string }[] = [
  { kolom: "foto_diri", label: "Wajah + KTP" },
  { kolom: "foto_ktp", label: "KTP" },
  { kolom: "foto_sim", label: "SIM" },
  { kolom: "foto_stnk", label: "STNK" },
  { kolom: "foto_pajak", label: "Bukti pajak kendaraan" },
  { kolom: "foto_kendaraan", label: "Kendaraan & kelengkapan" },
];

const ALASAN_CEPAT = [
  "Foto KTP buram / tidak terbaca",
  "Foto wajah tidak jelas atau tidak memegang KTP",
  "SIM tidak berlaku / tidak sesuai kendaraan",
  "Plat kendaraan tidak terlihat atau berbeda",
  "STNK tidak sesuai / pajak kendaraan mati",
  "Nama tidak sesuai KTP",
];

export default function PeriksaMitra({
  mitra,
  onTutup,
  onSelesai,
}: {
  mitra: Mitra;
  onTutup: () => void;
  onSelesai: () => void;
}) {
  const [url, setUrl] = useState<Record<string, string>>({});
  const [besar, setBesar] = useState<string | null>(null);
  const [alasan, setAlasan] = useState(mitra.alasan_tolak ?? "");
  const [proses, setProses] = useState(false);
  const [galat, setGalat] = useState("");

  useEffect(() => {
    const path = DOKUMEN.map((d) => mitra[d.kolom] as string | null).filter((p): p is string => !!p);
    if (!path.length) return;
    sb()
      .storage.from("dokumen-mitra")
      .createSignedUrls(path, 600)
      .then(({ data, error }) => {
        if (error) setGalat("Gagal memuat foto: " + error.message);
        const peta: Record<string, string> = {};
        for (const d of data ?? []) if (d.path && d.signedUrl) peta[d.path] = d.signedUrl;
        setUrl(peta);
      });
  }, [mitra]);

  useEffect(() => {
    const esc = (e: KeyboardEvent) => e.key === "Escape" && (besar ? setBesar(null) : onTutup());
    window.addEventListener("keydown", esc);
    return () => window.removeEventListener("keydown", esc);
  }, [besar, onTutup]);

  async function putuskan(status: "disetujui" | "ditolak") {
    setGalat("");
    if (status === "ditolak" && !alasan.trim()) {
      setGalat("Tuliskan alasan penolakan agar mitra tahu apa yang harus diperbaiki.");
      return;
    }
    setProses(true);
    const { error } = await sb().rpc("verifikasi_mitra", {
      p_mitra: mitra.profile_id,
      p_status: status,
      p_alasan: status === "ditolak" ? alasan.trim() : null,
    });
    setProses(false);
    if (error) setGalat(error.message);
    else onSelesai();
  }

  const lengkap = DOKUMEN.every((d) => mitra[d.kolom]);
  const wa = linkWa(mitra.no_hp, `Halo ${mitra.nama}, ini admin Jasa Suruh Nagi tentang pendaftaran mitra Anda.`);

  return (
    <div className="latar-modal" onClick={onTutup}>
      <div className="modal" onClick={(e) => e.stopPropagation()}>
        <div className="judul-kartu">
          <div>
            <h2 style={{ margin: 0 }}>{mitra.nama}</h2>
            <span className="redup">
              {KENDARAAN[mitra.kendaraan] ?? mitra.kendaraan} · {mitra.plat ?? "tanpa plat"} · {mitra.no_hp ?? "-"}
              {mitra.merk_kendaraan && (
                <>
                  <br />
                  {mitra.merk_kendaraan} · {mitra.warna_kendaraan ?? "-"} · {mitra.tahun_kendaraan ?? "-"}
                </>
              )}
              {!!mitra.kelengkapan?.length && (
                <>
                  <br />
                  Kelengkapan: {mitra.kelengkapan.join(", ")}
                </>
              )}
              {mitra.diajukan_at && <> · diajukan {waktu(mitra.diajukan_at)}</>}
            </span>
          </div>
          <button className="garis kecil" onClick={onTutup}>
            Tutup
          </button>
        </div>

        {!lengkap && (
          <p className="galat" style={{ marginTop: 12 }}>
            Dokumen belum lengkap. Mitra yang mendaftar sebelum fitur ini ada bisa diminta mengunggah lewat aplikasi.
          </p>
        )}

        <div className="grid-dokumen">
          {DOKUMEN.map((d) => {
            const path = mitra[d.kolom] as string | null;
            const src = path ? url[path] : undefined;
            return (
              <figure key={d.kolom}>
                {src ? (
                  // eslint-disable-next-line @next/next/no-img-element
                  <img src={src} alt={d.label} onClick={() => setBesar(src)} />
                ) : (
                  <div className="kosong-foto">{path ? "Memuat…" : "Belum diunggah"}</div>
                )}
                <figcaption>{d.label}</figcaption>
              </figure>
            );
          })}
        </div>

        <label style={{ display: "block", marginTop: 14 }}>
          <strong>Alasan penolakan</strong> <span className="redup">(dikirim ke mitra bila ditolak)</span>
          <textarea rows={2} value={alasan} onChange={(e) => setAlasan(e.target.value)} placeholder="Contoh: Foto KTP buram, mohon foto ulang di tempat terang." />
        </label>
        <div className="chip-baris">
          {ALASAN_CEPAT.map((a) => (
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
        <p className="redup kecil" style={{ marginTop: 8 }}>
          Status sekarang: <strong>{mitra.status_verifikasi}</strong>
          {mitra.diverifikasi_at && <> · diperiksa {waktu(mitra.diverifikasi_at)}</>}. Mitra menerima notifikasi setelah Anda memutuskan.
        </p>
      </div>

      {besar && (
        <div className="latar-modal gelap" onClick={(e) => { e.stopPropagation(); setBesar(null); }}>
          {/* eslint-disable-next-line @next/next/no-img-element */}
          <img className="foto-besar" src={besar} alt="Dokumen" />
        </div>
      )}
    </div>
  );
}
