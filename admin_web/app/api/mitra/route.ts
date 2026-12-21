import { createClient } from "@supabase/supabase-js";
import { randomBytes } from "crypto";

// Berjalan di server: memakai SECRET key untuk membuat akun mitra.
// Hanya bisa dipanggil oleh pengguna yang sudah login dengan peran admin.

function rapikanHp(v: string): string {
  let s = v.replace(/[^0-9]/g, "");
  if (s.startsWith("0")) s = "62" + s.slice(1);
  return s;
}

export async function POST(req: Request) {
  const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
  const secret = process.env.SUPABASE_SECRET_KEY;
  if (!url || !secret) {
    return Response.json({ error: "SUPABASE_SECRET_KEY belum diatur di server." }, { status: 500 });
  }
  const admin = createClient(url, secret, { auth: { persistSession: false } });

  // 1) Pastikan pemanggil adalah admin
  const token = req.headers.get("authorization")?.replace(/^Bearer\s+/i, "");
  if (!token) return Response.json({ error: "Belum login." }, { status: 401 });
  const { data: u, error: eu } = await admin.auth.getUser(token);
  if (eu || !u.user) return Response.json({ error: "Sesi tidak valid." }, { status: 401 });
  const { data: p } = await admin.from("profiles").select("peran").eq("id", u.user.id).maybeSingle();
  if (p?.peran !== "admin") return Response.json({ error: "Khusus admin." }, { status: 403 });

  // 2) Validasi isian
  const body = await req.json().catch(() => ({}));
  const nama = String(body.nama ?? "").trim();
  const noHp = rapikanHp(String(body.no_hp ?? ""));
  const kendaraan = String(body.kendaraan ?? "motor").trim() || "motor";
  const plat = String(body.plat ?? "").trim() || null;
  if (!nama) return Response.json({ error: "Nama wajib diisi." }, { status: 400 });
  if (noHp.length < 10 || !noHp.startsWith("62")) {
    return Response.json({ error: "Nomor HP belum benar." }, { status: 400 });
  }

  // 3) Buat akun. Tahap 1: mitra belum punya aplikasi, jadi dipakai email internal
  //    + password acak. Nanti saat aplikasi mitra jadi, login diganti.
  const { data: dibuat, error: ec } = await admin.auth.admin.createUser({
    email: `mitra-${noHp}@mitra.jasasuruhnagi.id`,
    password: randomBytes(18).toString("base64url"),
    email_confirm: true,
    user_metadata: { full_name: nama },
  });
  if (ec || !dibuat.user) {
    const pesan = ec?.message?.includes("already") ? "Mitra dengan nomor ini sudah ada." : ec?.message;
    return Response.json({ error: pesan ?? "Gagal membuat akun." }, { status: 400 });
  }
  const id = dibuat.user.id;

  // Profil dibuat otomatis oleh trigger; lengkapi perannya
  const { error: ep } = await admin
    .from("profiles")
    .update({ nama, no_hp: noHp, peran: "mitra" })
    .eq("id", id);
  const { error: em } = await admin.from("mitra").insert({
    profile_id: id,
    kendaraan,
    plat,
    status_verifikasi: "disetujui",
    aktif: true,
  });
  if (ep || em) {
    await admin.auth.admin.deleteUser(id);
    return Response.json({ error: (ep ?? em)!.message }, { status: 500 });
  }

  return Response.json({ ok: true, id });
}
