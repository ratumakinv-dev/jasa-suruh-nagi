import 'package:flutter/foundation.dart';

import 'api.dart';

/// Satu baris keranjang: menu + varian terpilih + jumlah + catatan.
class BarisKeranjang {
  final MenuToko menu;
  final List<({String grup, String nama, int harga})> opsi;
  int jumlah;
  String? catatan;
  BarisKeranjang(this.menu, this.opsi, this.jumlah, this.catatan);

  int get hargaSatuan => menu.harga + opsi.fold(0, (s, o) => s + o.harga);
  int get subtotal => hargaSatuan * jumlah;
  int get hematSatuan => menu.adaCoret ? menu.hargaCoret! - menu.harga : 0;
  String get teksOpsi => opsi.map((o) => o.nama).join(', ');

  /// Kunci unik: menu yang sama dengan varian berbeda = baris berbeda.
  String get kunci => '${menu.id}|${opsi.map((o) => '${o.grup}=${o.nama}').join(';')}';
}

/// Keranjang satu toko (dipakai bersama halaman toko & checkout).
class Keranjang extends ChangeNotifier {
  final Toko toko;
  Keranjang(this.toko);

  final List<BarisKeranjang> baris = [];

  int get totalItem => baris.fold(0, (s, b) => s + b.jumlah);
  int get totalHarga => baris.fold(0, (s, b) => s + b.subtotal);
  int get totalHemat => baris.fold(0, (s, b) => s + b.hematSatuan * b.jumlah);
  bool get kosong => baris.isEmpty;

  int jumlahMenu(int menuId) => baris.where((b) => b.menu.id == menuId).fold(0, (s, b) => s + b.jumlah);

  void tambah(MenuToko m, {List<({String grup, String nama, int harga})> opsi = const [], int jumlah = 1, String? catatan}) {
    final baru = BarisKeranjang(m, opsi, jumlah, (catatan ?? '').trim().isEmpty ? null : catatan!.trim());
    final ada = baris.where((b) => b.kunci == baru.kunci && b.catatan == baru.catatan).firstOrNull;
    if (ada != null) {
      ada.jumlah = (ada.jumlah + jumlah).clamp(1, 50);
    } else {
      baris.add(baru);
    }
    notifyListeners();
  }

  void ubah(BarisKeranjang b, int delta) {
    b.jumlah += delta;
    if (b.jumlah <= 0) baris.remove(b);
    if (b.jumlah > 50) b.jumlah = 50;
    notifyListeners();
  }

  /// Kurangi satu dari baris terakhir menu ini (untuk tombol − di kartu menu).
  void kurangiMenu(int menuId) {
    final b = baris.lastWhere((b) => b.menu.id == menuId, orElse: () => throw StateError('kosong'));
    ubah(b, -1);
  }

  void ubahCatatan(BarisKeranjang b, String? catatan) {
    b.catatan = (catatan ?? '').trim().isEmpty ? null : catatan!.trim();
    notifyListeners();
  }

  void kosongkan() {
    baris.clear();
    notifyListeners();
  }
}
