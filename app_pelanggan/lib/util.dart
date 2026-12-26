String rupiah(num? n) {
  if (n == null) return '-';
  final s = n.round().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return 'Rp$b';
}

const labelStatus = {
  'menunggu': 'Mencari mitra…',
  'diterima': 'Mitra menuju lokasi',
  'dijemput': 'Sudah dijemput / diambil',
  'dalam_perjalanan': 'Dalam perjalanan',
  'selesai': 'Selesai',
  'batal': 'Dibatalkan',
};

const namaLayanan = {
  'ojek': 'Motor',
  'mobil': 'Mobil',
  'pickup': 'Mobil Pickup',
  'truk': 'Truk',
  'antar': 'Antar Barang',
  'beli': 'Titip Beli',
  'suruh': 'Suruh Bebas',
  'makan': 'Makanan',
};
