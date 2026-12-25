"use client";

import { useEffect, useState, type ReactNode, type FormEvent } from "react";
import Link from "next/link";
import { usePathname } from "next/navigation";
import type { Session } from "@supabase/supabase-js";
import { sb } from "@/lib/supabase";

type Cek = "memuat" | "keluar" | "bukan-admin" | "admin";

/** Halaman publik (tanpa login admin), mis. permintaan hapus akun untuk Google Play. */
const HALAMAN_PUBLIK = ["/hapus-akun"];

/** Membungkus semua halaman: wajib login dengan akun ber-peran admin. */
export default function AdminGate({ children }: { children: ReactNode }) {
  const path = usePathname();
  if (HALAMAN_PUBLIK.some((p) => path === p || path.startsWith(p + "/"))) {
    return <main className="isi publik">{children}</main>;
  }
  return <GerbangAdmin>{children}</GerbangAdmin>;
}

function GerbangAdmin({ children }: { children: ReactNode }) {
  const [session, setSession] = useState<Session | null | undefined>(undefined);
  const [cek, setCek] = useState<Cek>("memuat");
  const [nama, setNama] = useState("");

  useEffect(() => {
    const supabase = sb();
    supabase.auth.getSession().then(({ data }) => setSession(data.session));
    const { data } = supabase.auth.onAuthStateChange((_e, s) => setSession(s));
    return () => data.subscription.unsubscribe();
  }, []);

  useEffect(() => {
    if (session === undefined) return;
    if (session === null) {
      setCek("keluar");
      return;
    }
    sb()
      .from("profiles")
      .select("nama, peran")
      .eq("id", session.user.id)
      .maybeSingle()
      .then(({ data }) => {
        setNama(data?.nama ?? "");
        setCek(data?.peran === "admin" ? "admin" : "bukan-admin");
      });
  }, [session]);

  if (cek === "memuat") return <div className="tengah">Memuat…</div>;
  if (cek === "keluar") return <Login />;
  if (cek === "bukan-admin")
    return (
      <div className="tengah kartu sempit">
        <h2>Bukan akun admin</h2>
        <p>Akun ini tidak punya akses ke dashboard.</p>
        <button onClick={() => sb().auth.signOut()}>Keluar</button>
      </div>
    );

  return (
    <>
      <Nav nama={nama} />
      <main className="isi">{children}</main>
    </>
  );
}

function Nav({ nama }: { nama: string }) {
  const path = usePathname();
  const menu = [
    { href: "/", label: "Order" },
    { href: "/mitra", label: "Mitra" },
    { href: "/merchant", label: "Merchant" },
    { href: "/layanan", label: "Tarif" },
    { href: "/pengumuman", label: "Pengumuman" },
    { href: "/laporan", label: "Laporan" },
  ];
  return (
    <header className="nav">
      <strong>Jasa Suruh Nagi · Admin</strong>
      <nav>
        {menu.map((m) => (
          <Link key={m.href} href={m.href} className={path === m.href ? "aktif" : ""}>
            {m.label}
          </Link>
        ))}
      </nav>
      <span className="kanan">
        {nama}{" "}
        <button className="kecil" onClick={() => sb().auth.signOut()}>
          Keluar
        </button>
      </span>
    </header>
  );
}

function Login() {
  const [email, setEmail] = useState("");
  const [sandi, setSandi] = useState("");
  const [error, setError] = useState("");
  const [proses, setProses] = useState(false);

  async function masuk(e: FormEvent) {
    e.preventDefault();
    setProses(true);
    setError("");
    const { error } = await sb().auth.signInWithPassword({ email, password: sandi });
    if (error) setError(error.message);
    setProses(false);
  }

  return (
    <form className="tengah kartu sempit" onSubmit={masuk}>
      <h2>Masuk Admin</h2>
      <label>
        Email
        <input type="email" value={email} onChange={(e) => setEmail(e.target.value)} required />
      </label>
      <label>
        Password
        <input type="password" value={sandi} onChange={(e) => setSandi(e.target.value)} required />
      </label>
      {error && <p className="galat">{error}</p>}
      <button disabled={proses}>{proses ? "Memproses…" : "Masuk"}</button>
    </form>
  );
}
