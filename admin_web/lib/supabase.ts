"use client";

import { createClient, type SupabaseClient } from "@supabase/supabase-js";

let client: SupabaseClient | null = null;

/** Klien Supabase di browser (memakai publishable key; dibatasi RLS). */
export function sb(): SupabaseClient {
  if (!client) {
    client = createClient(
      process.env.NEXT_PUBLIC_SUPABASE_URL!,
      process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY!,
    );
  }
  return client;
}

export type Order = {
  id: string;
  layanan: string;
  status: Status;
  tarif: number | null;
  jarak_km: number | null;
  alamat_jemput: string | null;
  alamat_tujuan: string | null;
  catatan: string | null;
  dibuat_at: string;
  selesai_at: string | null;
  pelanggan_id: string;
  mitra_id: string | null;
  jemput_lat: number;
  jemput_lng: number;
  tujuan_lat: number | null;
  tujuan_lng: number | null;
  pelanggan_nama: string;
  pelanggan_hp: string | null;
  mitra_nama: string | null;
  mitra_hp: string | null;
  ditawarkan_ke: string | null;
  jumlah_tawaran: number;
};

export const KENDARAAN: Record<string, string> = {
  motor: "Motor",
  motor_matic: "Motor matic",
  bentor: "Bentor / roda tiga",
  mobil: "Mobil",
  minibus: "Minibus / travel",
  pickup: "Pick-up",
  truk: "Truk",
};

export type Mitra = {
  profile_id: string;
  nama: string;
  no_hp: string | null;
  kendaraan: string;
  plat: string | null;
  status_verifikasi: "menunggu" | "disetujui" | "ditolak";
  aktif: boolean;
  updated_at: string;
  rating_rata?: number | null;
  jumlah_rating?: number;
  order_selesai?: number;
  foto_diri?: string | null;
  foto_ktp?: string | null;
  foto_sim?: string | null;
  foto_kendaraan?: string | null;
  foto_stnk?: string | null;
  foto_pajak?: string | null;
  merk_kendaraan?: string | null;
  warna_kendaraan?: string | null;
  tahun_kendaraan?: number | null;
  kelengkapan?: string[] | null;
  alasan_tolak?: string | null;
  diajukan_at?: string | null;
  diverifikasi_at?: string | null;
};

export type Pengumuman = {
  id: number;
  judul: string;
  isi: string | null;
  gambar: string | null;
  tautan: string | null;
  warna: string;
  target: "pelanggan" | "mitra" | "semua";
  aktif: boolean;
  mulai_at: string;
  selesai_at: string | null;
  urutan: number;
  dikirim_notif_at: string | null;
  dibuat_at: string;
};

export const WARNA_PENGUMUMAN: Record<string, [string, string]> = {
  laut: ["#1E74D6", "#0B2545"],
  navy: ["#0B2545", "#1E3A66"],
  kuning: ["#F5B700", "#E07A00"],
  tenun: ["#D64545", "#8E1F2B"],
  hijau: ["#12A16B", "#0B6B47"],
  ungu: ["#6A3BD9", "#3B1F8E"],
};

export type Status =
  | "menunggu"
  | "diterima"
  | "dijemput"
  | "dalam_perjalanan"
  | "selesai"
  | "batal";

export const STATUS: { kode: Status; label: string }[] = [
  { kode: "menunggu", label: "Menunggu" },
  { kode: "diterima", label: "Diterima mitra" },
  { kode: "dijemput", label: "Dijemput" },
  { kode: "dalam_perjalanan", label: "Dalam perjalanan" },
  { kode: "selesai", label: "Selesai" },
  { kode: "batal", label: "Batal" },
];

export const NAMA_LAYANAN: Record<string, string> = {
  ojek: "Motor",
  mobil: "Mobil",
  pickup: "Mobil Pickup",
  truk: "Truk",
  antar: "Antar Barang",
  beli: "Titip Beli",
  suruh: "Suruh Bebas",
  makan: "Makanan",
};

export function rupiah(n: number | null | undefined): string {
  if (n == null) return "-";
  return "Rp" + Math.round(n).toLocaleString("id-ID");
}

export function waktu(iso: string): string {
  return new Date(iso).toLocaleString("id-ID", {
    day: "2-digit",
    month: "short",
    hour: "2-digit",
    minute: "2-digit",
  });
}

export function linkPeta(lat: number | null, lng: number | null): string | null {
  if (lat == null || lng == null) return null;
  return `https://www.google.com/maps?q=${lat},${lng}`;
}

export function linkWa(hp: string | null, teks: string): string | null {
  if (!hp) return null;
  return `https://wa.me/${hp.replace(/[^0-9]/g, "")}?text=${encodeURIComponent(teks)}`;
}
