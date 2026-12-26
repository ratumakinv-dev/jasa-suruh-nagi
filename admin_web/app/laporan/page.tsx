"use client";

import { useCallback, useEffect, useMemo, useState } from "react";
import { sb, NAMA_LAYANAN, rupiah } from "@/lib/supabase";

type BarisOrder = {
  id: string;
  layanan: string;
  status: string;
  tarif: number | null;
  jarak_km: number | null;
  dibuat_at: string;
  selesai_at: string | null;
  pelanggan_id: string;
  mitra_id: string | null;
  mitra_nama: string | null;
  alamat_jemput: string | null;
  alamat_tujuan: string | null;
};
type Event = { order_id: string; waktu: string };
type Rating = { untuk: string; nilai: number; dibuat_at: string };

const RENTANG = [
  { hari: 7, label: "7 hari" },
  { hari: 30, label: "30 hari" },
  { hari: 90, label: "90 hari" },
];
const WARNA_LAYANAN: Record<string, string> = {
  ojek: "#1E74D6",
  mobil: "#0B2545",
  pickup: "#0F8F86",
  truk: "#3B33C9",
  antar: "#F08C00",
  beli: "#0F9A5E",
  suruh: "#6A3BD9",
  makan: "#D64545",
};

function tglKunci(d: Date) {
  return d.toLocaleDateString("sv-SE", { timeZone: "Asia/Makassar" }); // YYYY-MM-DD
}

export default function HalamanLaporan() {
  const [hari, setHari] = useState(30);
  const [orders, setOrders] = useState<BarisOrder[]>([]);
  const [events, setEvents] = useState<Event[]>([]);
  const [ratings, setRatings] = useState<Rating[]>([]);
  const [memuat, setMemuat] = useState(true);
  const [galat, setGalat] = useState("");

  const muat = useCallback(async () => {
    setMemuat(true);
    const dari = new Date(Date.now() - hari * 86400000).toISOString();
    const [o, e, r] = await Promise.all([
      sb()
        .from("orders_admin")
        .select("id, layanan, status, tarif, jarak_km, dibuat_at, selesai_at, pelanggan_id, mitra_id, mitra_nama, alamat_jemput, alamat_tujuan")
        .gte("dibuat_at", dari)
        .order("dibuat_at", { ascending: true })
        .limit(10000),
      sb().from("order_events").select("order_id, waktu").eq("status", "diterima").gte("waktu", dari).limit(10000),
      sb().from("ratings").select("untuk, nilai, dibuat_at").gte("dibuat_at", dari).limit(10000),
    ]);
    const err = o.error ?? e.error ?? r.error;
    setGalat(err ? err.message : "");
    setOrders((o.data ?? []) as BarisOrder[]);
    setEvents((e.data ?? []) as Event[]);
    setRatings((r.data ?? []) as Rating[]);
    setMemuat(false);
  }, [hari]);

  useEffect(() => {
    muat();
  }, [muat]);

  const s = useMemo(() => {
    const selesai = orders.filter((o) => o.status === "selesai");
    const batal = orders.filter((o) => o.status === "batal");
    const pendapatan = selesai.reduce((t, o) => t + (o.tarif ?? 0), 0);

    // waktu dari order dibuat sampai diterima mitra (menit)
    const dibuat = new Map(orders.map((o) => [o.id, new Date(o.dibuat_at).getTime()]));
    const tungguMenit: number[] = [];
    const sudah = new Set<string>();
    for (const ev of events) {
      if (sudah.has(ev.order_id) || !dibuat.has(ev.order_id)) continue;
      sudah.add(ev.order_id);
      tungguMenit.push((new Date(ev.waktu).getTime() - dibuat.get(ev.order_id)!) / 60000);
    }
    tungguMenit.sort((a, b) => a - b);
    const median = tungguMenit.length ? tungguMenit[Math.floor(tungguMenit.length / 2)] : null;

    // per hari
    const perHari: { tgl: string; selesai: number; batal: number; lain: number }[] = [];
    const idx = new Map<string, number>();
    for (let i = hari - 1; i >= 0; i--) {
      const k = tglKunci(new Date(Date.now() - i * 86400000));
      idx.set(k, perHari.length);
      perHari.push({ tgl: k, selesai: 0, batal: 0, lain: 0 });
    }
    for (const o of orders) {
      const i = idx.get(tglKunci(new Date(o.dibuat_at)));
      if (i === undefined) continue;
      if (o.status === "selesai") perHari[i].selesai++;
      else if (o.status === "batal") perHari[i].batal++;
      else perHari[i].lain++;
    }

    // per layanan
    const perLayanan = Object.keys(NAMA_LAYANAN).map((k) => {
      const semua = orders.filter((o) => o.layanan === k);
      const ok = semua.filter((o) => o.status === "selesai");
      return { kode: k, jumlah: semua.length, selesai: ok.length, pendapatan: ok.reduce((t, o) => t + (o.tarif ?? 0), 0) };
    });

    // jam sibuk (WITA)
    const perJam = Array.from({ length: 24 }, () => 0);
    for (const o of orders) {
      const jam = Number(new Date(o.dibuat_at).toLocaleString("en-GB", { hour: "2-digit", hour12: false, timeZone: "Asia/Makassar" }));
      perJam[jam % 24]++;
    }

    // mitra
    const mitra = new Map<string, { nama: string; selesai: number; pendapatan: number; nilai: number[] }>();
    for (const o of selesai) {
      if (!o.mitra_id) continue;
      const m = mitra.get(o.mitra_id) ?? { nama: o.mitra_nama ?? "-", selesai: 0, pendapatan: 0, nilai: [] };
      m.selesai++;
      m.pendapatan += o.tarif ?? 0;
      mitra.set(o.mitra_id, m);
    }
    for (const r of ratings) mitra.get(r.untuk)?.nilai.push(r.nilai);
    const topMitra = [...mitra.values()].sort((a, b) => b.selesai - a.selesai).slice(0, 10);
    const nilaiMitra = ratings.filter((r) => mitra.has(r.untuk)).map((r) => r.nilai);

    return {
      total: orders.length,
      selesai: selesai.length,
      batal: batal.length,
      tingkatSelesai: orders.length ? Math.round((selesai.length / orders.length) * 100) : 0,
      pendapatan,
      pelanggan: new Set(orders.map((o) => o.pelanggan_id)).size,
      mitraAktif: mitra.size,
      median,
      rating: nilaiMitra.length ? nilaiMitra.reduce((a, b) => a + b, 0) / nilaiMitra.length : null,
      jumlahRating: nilaiMitra.length,
      perHari,
      perLayanan,
      perJam,
      topMitra,
    };
  }, [orders, events, ratings, hari]);

  function unduhCsv() {
    const kolom = ["tanggal", "layanan", "status", "tarif", "jarak_km", "mitra", "alamat_jemput", "alamat_tujuan"];
    const esc = (v: unknown) => `"${String(v ?? "").replace(/"/g, '""')}"`;
    const baris = orders.map((o) =>
      [
        new Date(o.dibuat_at).toLocaleString("id-ID", { timeZone: "Asia/Makassar" }),
        NAMA_LAYANAN[o.layanan] ?? o.layanan,
        o.status,
        o.tarif ?? "",
        o.jarak_km ?? "",
        o.mitra_nama ?? "",
        o.alamat_jemput ?? "",
        o.alamat_tujuan ?? "",
      ]
        .map(esc)
        .join(","),
    );
    const blob = new Blob(["\ufeff" + [kolom.join(","), ...baris].join("\n")], { type: "text/csv;charset=utf-8" });
    const a = document.createElement("a");
    a.href = URL.createObjectURL(blob);
    a.download = `laporan-jsn-${hari}-hari-${tglKunci(new Date())}.csv`;
    a.click();
    URL.revokeObjectURL(a.href);
  }

  const maksHari = Math.max(1, ...s.perHari.map((d) => d.selesai + d.batal + d.lain));
  const maksJam = Math.max(1, ...s.perJam);
  const maksLayanan = Math.max(1, ...s.perLayanan.map((l) => l.jumlah));

  return (
    <>
      <div className="judul">
        <h1>Laporan</h1>
        <div className="tab">
          {RENTANG.map((r) => (
            <button key={r.hari} className={hari === r.hari ? "aktif" : ""} onClick={() => setHari(r.hari)}>
              {r.label}
            </button>
          ))}
        </div>
        <span className="kanan">
          <button className="garis kecil" onClick={unduhCsv} disabled={!orders.length}>
            Unduh CSV
          </button>
        </span>
      </div>
      {galat && <p className="galat">Gagal memuat: {galat}</p>}
      {memuat && <p className="redup">Memuat…</p>}

      <div className="kpi">
        <Kpi label="Total order" nilai={s.total.toLocaleString("id-ID")} sub={`${s.selesai} selesai · ${s.batal} batal`} />
        <Kpi label="Tingkat selesai" nilai={`${s.tingkatSelesai}%`} sub="order selesai dari semua order" />
        <Kpi label="Nilai transaksi" nilai={rupiah(s.pendapatan)} sub="jumlah tarif order selesai" />
        <Kpi
          label="Waktu sampai diterima"
          nilai={s.median == null ? "-" : s.median < 1 ? `${Math.round(s.median * 60)} dtk` : `${s.median.toFixed(1)} mnt`}
          sub="median, sejak order dibuat"
        />
        <Kpi label="Pelanggan" nilai={String(s.pelanggan)} sub="pelanggan berbeda yang memesan" />
        <Kpi label="Mitra aktif" nilai={String(s.mitraAktif)} sub="menyelesaikan ≥ 1 order" />
        <Kpi
          label="Rating mitra"
          nilai={s.rating == null ? "-" : `★ ${s.rating.toFixed(1)}`}
          sub={`${s.jumlahRating} penilaian`}
        />
      </div>

      <div className="kartu" style={{ marginTop: 14 }}>
        <div className="judul-kartu">
          <strong>Order per hari</strong>
          <span className="legenda">
            <i style={{ background: "#1E74D6" }} /> selesai <i style={{ background: "#D64545" }} /> batal{" "}
            <i style={{ background: "#B8C3D1" }} /> lainnya
          </span>
        </div>
        <div className="batang-hari">
          {s.perHari.map((d) => {
            const t = d.selesai + d.batal + d.lain;
            return (
              <div key={d.tgl} className="kolom" title={`${d.tgl}: ${t} order (${d.selesai} selesai, ${d.batal} batal)`}>
                <div className="tumpuk" style={{ height: `${(t / maksHari) * 100}%` }}>
                  {d.lain > 0 && <span style={{ flex: d.lain, background: "#B8C3D1" }} />}
                  {d.batal > 0 && <span style={{ flex: d.batal, background: "#D64545" }} />}
                  {d.selesai > 0 && <span style={{ flex: d.selesai, background: "#1E74D6" }} />}
                </div>
              </div>
            );
          })}
        </div>
        <div className="sumbu">
          <span>{s.perHari[0]?.tgl.slice(5)}</span>
          <span>{s.perHari[s.perHari.length - 1]?.tgl.slice(5)}</span>
        </div>
      </div>

      <div className="dua-kolom">
        <div className="kartu">
          <strong>Per layanan</strong>
          <div style={{ marginTop: 12, display: "grid", gap: 12 }}>
            {s.perLayanan.map((l) => (
              <div key={l.kode}>
                <div className="baris-label">
                  <span>{NAMA_LAYANAN[l.kode]}</span>
                  <span className="redup">
                    {l.jumlah} order · {rupiah(l.pendapatan)}
                  </span>
                </div>
                <div className="rel">
                  <div style={{ width: `${(l.jumlah / maksLayanan) * 100}%`, background: WARNA_LAYANAN[l.kode] }} />
                </div>
              </div>
            ))}
          </div>
        </div>
        <div className="kartu">
          <strong>Jam sibuk (WITA)</strong>
          <div className="batang-jam">
            {s.perJam.map((n, j) => (
              <div key={j} className="kolom" title={`${String(j).padStart(2, "0")}.00: ${n} order`}>
                <div style={{ height: `${(n / maksJam) * 100}%` }} />
              </div>
            ))}
          </div>
          <div className="sumbu">
            <span>00</span>
            <span>06</span>
            <span>12</span>
            <span>18</span>
            <span>23</span>
          </div>
        </div>
      </div>

      <div className="kartu" style={{ marginTop: 14 }}>
        <strong>Mitra teratas</strong>
        <table style={{ marginTop: 10 }}>
          <thead>
            <tr>
              <th>Mitra</th>
              <th>Order selesai</th>
              <th>Nilai transaksi</th>
              <th>Rating</th>
            </tr>
          </thead>
          <tbody>
            {s.topMitra.map((m) => (
              <tr key={m.nama + m.selesai}>
                <td>
                  <strong>{m.nama}</strong>
                </td>
                <td>{m.selesai}</td>
                <td>{rupiah(m.pendapatan)}</td>
                <td>
                  {m.nilai.length
                    ? `★ ${(m.nilai.reduce((a, b) => a + b, 0) / m.nilai.length).toFixed(1)} (${m.nilai.length})`
                    : "-"}
                </td>
              </tr>
            ))}
            {!s.topMitra.length && (
              <tr>
                <td colSpan={4} className="kosong">
                  Belum ada order selesai di rentang ini.
                </td>
              </tr>
            )}
          </tbody>
        </table>
      </div>
      <p className="redup" style={{ marginTop: 10 }}>
        Waktu ditampilkan dalam WITA. Nilai transaksi adalah tarif yang dibayar tunai ke mitra.
      </p>
    </>
  );
}

function Kpi({ label, nilai, sub }: { label: string; nilai: string; sub: string }) {
  return (
    <div className="kartu kpi-isi">
      <span className="redup">{label}</span>
      <b>{nilai}</b>
      <span className="redup kecil">{sub}</span>
    </div>
  );
}
