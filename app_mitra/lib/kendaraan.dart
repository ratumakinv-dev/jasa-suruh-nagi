import 'package:flutter/widgets.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Jenis kendaraan mitra (kode sama dengan kolom mitra.kendaraan).
typedef JenisKendaraan = ({String kode, String label, IconData ikon, String sub});

const jenisKendaraan = <JenisKendaraan>[
  (kode: 'motor', label: 'Motor', ikon: Symbols.two_wheeler_rounded, sub: 'Ojek, antar barang & makanan'),
  (kode: 'motor_matic', label: 'Motor matic', ikon: Symbols.moped_rounded, sub: 'Ojek, antar barang & makanan'),
  (kode: 'bentor', label: 'Bentor / roda tiga', ikon: Symbols.electric_rickshaw_rounded, sub: 'Penumpang & barang sedang'),
  (kode: 'mobil', label: 'Mobil', ikon: Symbols.directions_car_rounded, sub: 'Penumpang & belanja'),
  (kode: 'minibus', label: 'Minibus / travel', ikon: Symbols.airport_shuttle_rounded, sub: 'Rombongan & antar kota'),
  (kode: 'pickup', label: 'Pick-up', ikon: Symbols.local_shipping_rounded, sub: 'Barang besar & pindahan'),
  (kode: 'truk', label: 'Truk', ikon: Symbols.local_shipping_rounded, sub: 'Barang sangat besar'),
];

JenisKendaraan kendaraanDari(String? kode) =>
    jenisKendaraan.firstWhere((k) => k.kode == kode, orElse: () => jenisKendaraan.first);
