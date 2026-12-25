"use client";

import { useEffect, useState, type FormEvent } from "react";
import type { Session } from "@supabase/supabase-js";
import { sb } from "@/lib/supabase";

/** Halaman publik permintaan hapus akun (tautan ini diisi di Google Play Console). */
export default function HalamanHapusAkun() {
  const [session, setSession] = useState<Session | null>(null);
  const [email, setEmail] = useState("");
  const [sandi, setSandi] = useState("");
  const [ketik, setKetik] = useState("");
  const [proses, setProses] = useState(false);
  const [pesan, setPesan] = useState("");
  const [selesai, setSelesai] = useState(false);

  useEffect(() => {
    sb().auth.getSession().then(({ data }) => setSession(data.session));
  }, []);

  async function masuk(e: FormEvent) {
    e.preventDefault();
    setProses(true);
    setPesan("");
    const { data, error } = await sb().auth.signInWithPassword({ email: email.trim(), password: sandi });
    setProses(false);
    setSandi("");
    if (error) setPesan("Gagal masuk: email atau password salah.");
    else setSession(data.session);
  }

  async function hapus() {
    setProses(true);
    setPesan("");
    const { error } = await sb().functions.invoke("hapus-akun", { method: "POST" });
    if (error) {
      let galat = error.message;
      try {
        const isi = await (error as { context?: Response }).context?.json();
        if (isi?.galat) galat = isi.galat;
      } catch {
        /* pakai pesan bawaan */
      }
      setProses(false);
      setPesan("Gagal: " + galat);
      return;
    }
    await sb().auth.signOut({ scope: "local" }).catch(() => {});
    setProses(false);
    setSession(null);
    setSelesai(true);
  }

  return (
    <div className="kartu sempit" style={{ margin: "40px auto", maxWidth: 560 }}>
      <h1 style={{ marginTop: 0 }}>Hapus akun Jasa Suruh Nagi</h1>

      {selesai ? (
        <p>
          <strong>Akun Anda sudah dihapus.</strong> Nama, nomor HP, foto, dan dokumen Anda sudah dihapus, dan
          akun ini tidak bisa dipakai login lagi. Terima kasih telah memakai Jasa Suruh Nagi.
        </p>
      ) : (
        <>
          <p>Anda bisa menghapus akun pelanggan atau mitra Jasa Suruh Nagi dengan salah satu cara berikut.</p>

          <h3>Cara 1 — dari aplikasi</h3>
          <ul>
            <li>
              <strong>Aplikasi Jasa Suruh Nagi:</strong> menu <em>Profil</em> → <em>Hapus akun</em>.
            </li>
            <li>
              <strong>Aplikasi JSN Mitra:</strong> menu titik tiga di kanan atas → <em>Hapus akun</em>.
            </li>
          </ul>

          <h3>Cara 2 — di halaman ini</h3>
          {session ? (
            <>
              <p>
                Masuk sebagai <strong>{session.user.email}</strong>.{" "}
                <button className="garis kecil" onClick={() => sb().auth.signOut({ scope: "local" }).then(() => setSession(null))}>
                  Ganti akun
                </button>
              </p>
              <label>
                Ketik <strong>HAPUS</strong> untuk menghapus akun ini secara permanen:
                <input value={ketik} onChange={(e) => setKetik(e.target.value)} placeholder="HAPUS" />
              </label>
              <button
                className="bahaya"
                style={{ marginTop: 10 }}
                disabled={proses || ketik.trim().toUpperCase() !== "HAPUS"}
                onClick={hapus}
              >
                {proses ? "Menghapus…" : "Hapus akun saya"}
              </button>
            </>
          ) : (
            <form onSubmit={masuk} style={{ display: "grid", gap: 10 }}>
              <p className="redup" style={{ margin: 0 }}>
                Untuk akun yang dibuat dengan email dan password.
              </p>
              <label>
                Email
                <input type="email" value={email} onChange={(e) => setEmail(e.target.value)} required autoComplete="email" />
              </label>
              <label>
                Password
                <input type="password" value={sandi} onChange={(e) => setSandi(e.target.value)} required autoComplete="current-password" />
              </label>
              <button disabled={proses}>{proses ? "Memeriksa…" : "Masuk"}</button>
            </form>
          )}

          <h3>Cara 3 — lewat admin</h3>
          <p>
            Bila Anda masuk dengan Google atau tidak bisa membuka aplikasi, hubungi admin JSN dan sebutkan email
            akun Anda. Admin akan memeriksa identitas Anda lalu menghapus akun paling lambat 3 x 24 jam.
          </p>

          {pesan && <p className="galat">{pesan}</p>}

          <h3>Data apa yang dihapus</h3>
          <ul>
            <li>Dihapus: nama, nomor HP, foto profil, foto dokumen mitra, plat kendaraan, token notifikasi, dan komentar rating.</li>
            <li>
              Disimpan tanpa nama: riwayat order dan nilai bintang, untuk laporan layanan dan penyelesaian keluhan,
              sesuai Kebijakan Privasi.
            </li>
            <li>Akun tidak bisa dihapus bila masih ada order yang sedang berjalan.</li>
          </ul>
        </>
      )}
    </div>
  );
}
