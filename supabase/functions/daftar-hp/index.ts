// Jasa Suruh Nagi — Edge Function "daftar-hp"
// Daftar akun dengan NOMOR HP + password, tanpa email dan tanpa SMS.
//   * Akun dibuat dengan email internal "<62xxxxxxxxxx>@hp.jasasuruhnagi.id" yang
//     langsung dianggap terverifikasi — tidak ada email yang dikirim.
//   * Aplikasi lalu masuk dengan signInWithPassword(email internal, password).
//   * Nomor HP disimpan di profiles.no_hp.
// verify_jwt = false (pengguna belum punya sesi saat mendaftar).
import { createClient } from "npm:@supabase/supabase-js@2";

const DOMAIN = "hp.jasasuruhnagi.id";

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function jawab(isi: unknown, status = 200) {
  return new Response(JSON.stringify(isi), { status, headers: { ...CORS, "content-type": "application/json" } });
}

function kunciRahasia(): string {
  const json = Deno.env.get("SUPABASE_SECRET_KEYS");
  if (json) {
    try {
      const k = JSON.parse(json) as Record<string, string>;
      if (k["default"]) return k["default"];
      const pertama = Object.values(k)[0];
      if (pertama) return pertama;
    } catch (_) { /* lanjut ke kunci lama */ }
  }
  return Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
}

function normalHp(v: string): string | null {
  let d = v.replace(/[^0-9]/g, "");
  if (d.startsWith("0")) d = "62" + d.slice(1);
  if (d.startsWith("8")) d = "62" + d;
  if (!d.startsWith("62") || d.length < 10 || d.length > 15) return null;
  return d;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  if (req.method !== "POST") return jawab({ galat: "Gunakan POST" }, 405);

  let isi: { nama?: string; hp?: string; sandi?: string };
  try {
    isi = await req.json();
  } catch (_) {
    return jawab({ galat: "Data tidak valid" }, 400);
  }
  const nama = (isi.nama ?? "").trim().slice(0, 80);
  const hp = normalHp(isi.hp ?? "");
  const sandi = isi.sandi ?? "";
  if (nama.length < 2) return jawab({ galat: "Nama wajib diisi" }, 400);
  if (!hp) return jawab({ galat: "Nomor HP belum benar (contoh 0812xxxxxxxx)" }, 400);
  if (sandi.length < 6 || sandi.length > 72) return jawab({ galat: "Password minimal 6 karakter" }, 400);

  const admin = createClient(Deno.env.get("SUPABASE_URL")!, kunciRahasia(), {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const { data, error } = await admin.auth.admin.createUser({
    email: `${hp}@${DOMAIN}`,
    password: sandi,
    email_confirm: true,
    user_metadata: { full_name: nama, no_hp: hp, daftar_dengan: "hp" },
  });
  if (error) {
    const m = error.message.toLowerCase();
    if (m.includes("already") || m.includes("exists") || m.includes("registered")) {
      return jawab({ galat: "Nomor HP ini sudah terdaftar. Silakan masuk dengan nomor HP & password." }, 409);
    }
    console.error("createUser gagal", error);
    return jawab({ galat: "Pendaftaran gagal. Coba lagi." }, 500);
  }

  // profil dibuat trigger handle_new_user; lengkapi nama & nomor HP
  const { error: eProfil } = await admin.from("profiles").update({ nama, no_hp: hp }).eq("id", data.user.id);
  if (eProfil) console.error("update profil gagal", eProfil);

  return jawab({ ok: true });
});
