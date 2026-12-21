"use client";

import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import {
  sb, STATUS, NAMA_LAYANAN, rupiah, waktu, linkPeta, linkWa,
  type Order, type Mitra, type Status,
} from "@/lib/supabase";

const AKTIF: Status[] = ["menunggu", "diterima", "dijemput", "dalam_perjalanan"];

type Filter = "aktif" | Status | "semua";

export default function HalamanOrder() {
  const [orders, setOrders] = useState<Order[]>([]);
  const [mitra, setMitra] = useState<Mitra[]>([]);
  const [filter, setFilter] = useState<Filter>("aktif");
  const [error, setError] = useState("");
  const jumlahMenungguLalu = useRef<number | null>(null);

  const muat = useCallback(async () => {
    const { data, error } = await sb()
      .from("orders_admin")
      .select("*")
      .order("dibuat_at", { ascending: false })
      .limit(300);
    if (error) setError(error.message);
    else {
      setError("");
      setOrders((data ?? []) as Order[]);
    }
  }, []);

  useEffect(() => {
    muat();
    sb()
      .from("mitra_admin")
      .select("profile_id, nama, no_hp, kendaraan, plat, status_verifikasi, aktif, updated_at")
      .eq("status_verifikasi", "disetujui")
      .order("nama")
      .then(({ data }) => setMitra((data ?? []) as Mitra[]));

    // Muat ulang setiap ada perubahan di tabel orders
    const ch = sb()
      .channel("orders-admin")
      .on("postgres_changes", { event: "*", schema: "public", table: "orders" }, () => muat())
      .subscribe();
    // Cadangan bila realtime terputus
    const t = setInterval(muat, 30000);
    return () => {
      sb().removeChannel(ch);
      clearInterval(t);
    };
  }, [muat]);

  // Bunyi + judul tab saat ada order baru menunggu
  const menunggu = orders.filter((o) => o.status === "menunggu").length;
  useEffect(() => {
    document.title = menunggu > 0 ? `(${menunggu}) Order baru · Admin` : "Admin · Jasa Suruh Nagi";
    if (jumlahMenungguLalu.current !== null && menunggu > jumlahMenungguLalu.current) bunyi();
    jumlahMenungguLalu.current = menunggu;
  }, [menunggu]);

  const tampil = useMemo(() => {
    if (filter === "semua") return orders;
    if (filter === "aktif") return orders.filter((o) => AKTIF.includes(o.status));
    return orders.filter((o) => o.status === filter);
  }, [orders, filter]);

  const hitung = (f: Filter) =>
    f === "semua" ? orders.length
      : f === "aktif" ? orders.filter((o) => AKTIF.includes(o.status)).length
      : orders.filter((o) => o.status === f).length;

  const tab: { f: Filter; label: string }[] = [
    { f: "aktif", label: "Aktif" },
    { f: "menunggu", label: "Menunggu" },
    { f: "selesai", label: "Selesai" },
    { f: "batal", label: "Batal" },
    { f: "semua", label: "Semua" },
  ];

  return (
    <>
      <div className="judul">
        <h1>Order</h1>
        <div className="tab">
          {tab.map((t) => (
            <button key={t.f} className={filter === t.f ? "aktif" : ""} onClick={() => setFilter(t.f)}>
              {t.label}
              <span className="jumlah">{hitung(t.f)}</span>
            </button>
          ))}
        </div>
        <span className="kanan redup">Diperbarui otomatis</span>
      </div>
      {error && <p className="galat">Gagal memuat: {error}</p>}
      {tampil.length === 0 ? (
        <div className="kosong">Tidak ada order di sini.</div>
      ) : (
        <div className="grid">
          {tampil.map((o) => (
            <KartuOrder key={o.id} o={o} mitra={mitra} onUbah={muat} />
          ))}
        </div>
      )}
    </>
  );
}

function KartuOrder({ o, mitra, onUbah }: { o: Order; mitra: Mitra[]; onUbah: () => void }) {
  const [pilihMitra, setPilihMitra] = useState(o.mitra_id ?? "");
  const [proses, setProses] = useState(false);

  async function ubah(isi: Partial<Pick<Order, "mitra_id" | "status">>) {
    setProses(true);
    const { error } = await sb().from("orders").update(isi).eq("id", o.id);
    setProses(false);
    if (error) alert("Gagal: " + error.message);
    else onUbah();
  }

  const mitraTerpilih = mitra.find((m) => m.profile_id === pilihMitra);
  const petaJemput = linkPeta(o.jemput_lat, o.jemput_lng);
  const petaTujuan = linkPeta(o.tujuan_lat, o.tujuan_lng);
  const kode = o.id.slice(0, 8);
  const layanan = NAMA_LAYANAN[o.layanan] ?? o.layanan;

  const teksMitra = [
    `*Order Jasa Suruh Nagi #${kode}*`,
    `Layanan: ${layanan}`,
    `Pelanggan: ${o.pelanggan_nama}${o.pelanggan_hp ? ` (wa.me/${o.pelanggan_hp})` : ""}`,
    `Jemput: ${o.alamat_jemput || "-"}${petaJemput ? `\n${petaJemput}` : ""}`,
    `Tujuan: ${o.alamat_tujuan || "-"}${petaTujuan ? `\n${petaTujuan}` : ""}`,
    o.catatan ? `Catatan: ${o.catatan}` : "",
    `Tarif: ${rupiah(o.tarif)} (tunai)`,
  ].filter(Boolean).join("\n");

  const waMitra = linkWa(mitraTerpilih?.no_hp ?? o.mitra_hp, teksMitra);
  const waPelanggan = linkWa(
    o.pelanggan_hp,
    `Halo ${o.pelanggan_nama}, ini admin Jasa Suruh Nagi soal pesanan #${kode}.`,
  );

  return (
    <div className="kartu order">
      <div className="atas">
        <span className="layanan">{layanan}</span>
        <span className={`lencana ${o.status}`}>
          {STATUS.find((s) => s.kode === o.status)?.label ?? o.status}
        </span>
      </div>
      <div className="redup">
        #{kode} · {waktu(o.dibuat_at)} · {o.jarak_km ?? "-"} km ·{" "}
        <span className="tarif">{rupiah(o.tarif)}</span>
      </div>
      <div>
        <strong>{o.pelanggan_nama}</strong>{" "}
        {o.pelanggan_hp && <span className="redup">{o.pelanggan_hp}</span>}
      </div>
      <div className="titik">
        <span>
          🔵 {o.alamat_jemput || "Titik jemput"}{" "}
          {petaJemput && <a href={petaJemput} target="_blank" rel="noreferrer">peta</a>}
        </span>
        <span>
          🔴 {o.alamat_tujuan || "Tujuan"}{" "}
          {petaTujuan && <a href={petaTujuan} target="_blank" rel="noreferrer">peta</a>}
        </span>
      </div>
      {o.catatan && <div className="catatan">{o.catatan}</div>}
      {o.status === "menunggu" && (
        <div className="redup">
          {o.ditawarkan_ke
            ? `⏳ Sedang ditawarkan ke ${o.ditawarkan_ke}`
            : o.jumlah_tawaran > 0
              ? `⚠️ Sudah ditawarkan ke ${o.jumlah_tawaran} mitra, belum ada yang menerima — tugaskan manual`
              : "⚠️ Tidak ada mitra aktif di sekitar — tugaskan manual"}
        </div>
      )}

      {o.status !== "selesai" && o.status !== "batal" && (
        <div className="aksi">
          <select value={pilihMitra} onChange={(e) => setPilihMitra(e.target.value)}>
            <option value="">— pilih mitra —</option>
            {mitra.map((m) => (
              <option key={m.profile_id} value={m.profile_id}>
                {m.nama} · {m.kendaraan}{m.aktif ? "" : " (istirahat)"}
              </option>
            ))}
          </select>
          <button
            disabled={proses || !pilihMitra || pilihMitra === o.mitra_id}
            onClick={() =>
              ubah({ mitra_id: pilihMitra, ...(o.status === "menunggu" ? { status: "diterima" } : {}) })
            }
          >
            Tugaskan
          </button>
        </div>
      )}

      <div className="aksi">
        {waMitra && (
          <a className="tombol garis kecil" href={waMitra} target="_blank" rel="noreferrer">WA mitra</a>
        )}
        {waPelanggan && (
          <a className="tombol garis kecil" href={waPelanggan} target="_blank" rel="noreferrer">WA pelanggan</a>
        )}
        <select
          value={o.status}
          disabled={proses}
          onChange={(e) => {
            const s = e.target.value as Status;
            if (s === "batal" && !confirm("Batalkan order ini?")) return;
            ubah({ status: s });
          }}
          style={{ width: "auto", marginLeft: "auto" }}
        >
          {STATUS.map((s) => (
            <option key={s.kode} value={s.kode}>{s.label}</option>
          ))}
        </select>
      </div>
      {o.mitra_nama && <div className="redup">Mitra: {o.mitra_nama}</div>}
    </div>
  );
}

function bunyi() {
  try {
    const ctx = new AudioContext();
    const osc = ctx.createOscillator();
    const gain = ctx.createGain();
    osc.frequency.value = 880;
    gain.gain.setValueAtTime(0.2, ctx.currentTime);
    gain.gain.exponentialRampToValueAtTime(0.001, ctx.currentTime + 0.6);
    osc.connect(gain).connect(ctx.destination);
    osc.start();
    osc.stop(ctx.currentTime + 0.6);
  } catch {
    /* browser belum mengizinkan suara */
  }
}
