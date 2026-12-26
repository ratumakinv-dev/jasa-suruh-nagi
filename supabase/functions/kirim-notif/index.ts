// Jasa Suruh Nagi — Edge Function "kirim-notif"
// Dipanggil oleh database (pg_net) untuk mengirim notifikasi lewat Firebase Cloud Messaging (HTTP v1).
//
// Secrets yang dibutuhkan (Supabase → Edge Functions → Secrets):
//   FCM_SERVICE_ACCOUNT  = isi lengkap file JSON service account Firebase
//   NOTIF_SECRET         = teks rahasia, sama dengan app_rahasia.notif_secret di database
//
// Matikan "Verify JWT" untuk fungsi ini; keamanannya memakai header x-notif-secret.

type ServiceAccount = {
  project_id: string;
  client_email: string;
  private_key: string;
  token_uri?: string;
};

type Permintaan = {
  tokens: string[];
  title: string;
  body: string;
  data?: Record<string, string>;
  channel?: string;
};

let cache: { token: string; habis: number } | null = null;

function b64url(data: ArrayBuffer | Uint8Array | string): string {
  const bytes = typeof data === "string"
    ? new TextEncoder().encode(data)
    : data instanceof Uint8Array ? data : new Uint8Array(data);
  let s = "";
  for (const b of bytes) s += String.fromCharCode(b);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

async function kunciPrivat(pem: string): Promise<CryptoKey> {
  const isi = pem.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const der = Uint8Array.from(atob(isi), (c) => c.charCodeAt(0));
  return crypto.subtle.importKey(
    "pkcs8",
    der,
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
}

export async function buatJwt(sa: ServiceAccount, sekarang = Math.floor(Date.now() / 1000)) {
  const header = b64url(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const klaim = b64url(JSON.stringify({
    iss: sa.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: sa.token_uri ?? "https://oauth2.googleapis.com/token",
    iat: sekarang,
    exp: sekarang + 3600,
  }));
  const isi = `${header}.${klaim}`;
  const ttd = await crypto.subtle.sign("RSASSA-PKCS1-v1_5", await kunciPrivat(sa.private_key), new TextEncoder().encode(isi));
  return `${isi}.${b64url(ttd)}`;
}

async function aksesToken(sa: ServiceAccount): Promise<string> {
  if (cache && cache.habis > Date.now() + 60_000) return cache.token;
  const res = await fetch(sa.token_uri ?? "https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "content-type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: await buatJwt(sa),
    }),
  });
  if (!res.ok) throw new Error(`Token Google gagal: ${res.status} ${await res.text()}`);
  const j = await res.json();
  cache = { token: j.access_token, habis: Date.now() + (j.expires_in ?? 3600) * 1000 };
  return cache.token;
}

async function kirimSatu(sa: ServiceAccount, akses: string, token: string, p: Permintaan) {
  // Tawaran order ke mitra dikirim sebagai pesan DATA saja: aplikasi JSN Mitra
  // sendiri yang menampilkan notifikasi bertombol TERIMA / TOLAK.
  const tawaran = p.data?.jenis === "tawaran";
  const message = tawaran
    ? {
      token,
      data: { ...(p.data ?? {}), judul: p.title, isi: p.body },
      android: { priority: "HIGH", ttl: `${p.data?.detik ?? "45"}s` },
    }
    : {
      token,
      notification: { title: p.title, body: p.body },
      data: p.data ?? {},
      android: {
        priority: "HIGH",
        ttl: p.channel === "order" ? "45s" : "3600s",
        notification: {
          sound: "default",
          default_vibrate_timings: true,
          notification_priority: "PRIORITY_MAX",
        },
      },
    };
  const res = await fetch(`https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`, {
    method: "POST",
    headers: { authorization: `Bearer ${akses}`, "content-type": "application/json" },
    body: JSON.stringify({ message }),
  });
  return { token: token.slice(0, 12) + "…", status: res.status, ok: res.ok, galat: res.ok ? undefined : await res.text() };
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response("Gunakan POST", { status: 405 });
  const rahasia = Deno.env.get("NOTIF_SECRET");
  if (!rahasia) return new Response("NOTIF_SECRET belum diatur", { status: 500 });
  if (req.headers.get("x-notif-secret") !== rahasia) {
    return new Response("Tidak diizinkan", { status: 401 });
  }
  const saJson = Deno.env.get("FCM_SERVICE_ACCOUNT");
  if (!saJson) return new Response("FCM_SERVICE_ACCOUNT belum diatur", { status: 500 });

  try {
    const sa = JSON.parse(saJson) as ServiceAccount;
    const p = (await req.json()) as Permintaan;
    if (!Array.isArray(p.tokens) || p.tokens.length === 0) {
      return Response.json({ dikirim: 0 });
    }
    const data: Record<string, string> = {};
    for (const [k, v] of Object.entries(p.data ?? {})) data[k] = String(v);
    const akses = await aksesToken(sa);
    const hasil = await Promise.all(p.tokens.slice(0, 20).map((t) => kirimSatu(sa, akses, t, { ...p, data })));
    return Response.json({ dikirim: hasil.filter((h) => h.ok).length, hasil });
  } catch (e) {
    return Response.json({ galat: String(e) }, { status: 500 });
  }
});
