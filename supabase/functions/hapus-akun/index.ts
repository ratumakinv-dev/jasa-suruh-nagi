// Jasa Suruh Nagi — Edge Function "hapus-akun"
// Pengguna yang login menghapus akunnya sendiri (wajib Google Play).
//   1. Periksa token login pengguna.
//   2. _siapkan_hapus_akun(): tolak bila ada order berjalan, lalu kosongkan data pribadi.
//   3. Hapus foto dokumen pribadi di bucket "dokumen-mitra/<user_id>/" dan "dokumen-usaha/<user_id>/".
//   4. Hapus akun login (soft delete: baris tetap ada agar riwayat order tidak rusak,
//      tetapi email/Google terlepas dan tidak bisa dipakai login lagi).
import { createClient } from "npm:@supabase/supabase-js@2";

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function jawab(isi: unknown, status = 200) {
  return new Response(JSON.stringify(isi), {
    status,
    headers: { ...CORS, "content-type": "application/json" },
  });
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

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  if (req.method !== "POST") return jawab({ galat: "Gunakan POST" }, 405);

  const token = (req.headers.get("authorization") ?? "").replace(/^Bearer\s+/i, "");
  if (!token) return jawab({ galat: "Belum login" }, 401);

  const admin = createClient(Deno.env.get("SUPABASE_URL")!, kunciRahasia(), {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const { data: u, error: eUser } = await admin.auth.getUser(token);
  if (eUser || !u?.user) return jawab({ galat: "Sesi tidak valid. Silakan login ulang." }, 401);
  const id = u.user.id;

  // 2. Kosongkan data pribadi (menolak bila ada order berjalan / akun admin)
  const { error: eSiap } = await admin.rpc("_siapkan_hapus_akun", { p_user: id });
  if (eSiap) return jawab({ galat: eSiap.message }, 409);

  // 3. Foto dokumen pribadi (mitra & merchant)
  for (const bucket of ["dokumen-mitra", "dokumen-usaha"]) {
    try {
      const { data: file } = await admin.storage.from(bucket).list(id, { limit: 1000 });
      const path = (file ?? []).map((f) => `${id}/${f.name}`);
      if (path.length) await admin.storage.from(bucket).remove(path);
    } catch (e) {
      console.error("hapus dokumen gagal", bucket, e);
    }
  }

  // 4. Akun login
  const { error: eHapus } = await admin.auth.admin.deleteUser(id, true);
  if (eHapus) return jawab({ galat: "Data sudah dikosongkan, tetapi akun login gagal dihapus: " + eHapus.message }, 500);

  return jawab({ ok: true });
});
