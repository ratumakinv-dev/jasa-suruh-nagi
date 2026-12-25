import 'package:flutter/material.dart';

/// Warna merek JSN (diambil dari logo): biru, kuning, navy.
class Warna {
  static const navy = Color(0xFF0B2545);
  static const laut = Color(0xFF1E74D6); // biru utama
  static const lautTerang = Color(0xFF4FA3FF);
  static const lautMuda = Color(0xFFE8F1FC);
  static const kuning = Color(0xFFF5B700);
  static const kuningMuda = Color(0xFFFFF4D1);
  static const tenun = Color(0xFFD64545); // merah: batal / tujuan
  static const pasir = Color(0xFFF6F8FB); // latar halaman
  static const teks = Color(0xFF14213D);
  static const redup = Color(0xFF8A94A6);
  static const garis = Color(0xFFE6EAF0);

  static const gradasi = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [laut, navy],
  );
  static const gradasiTombol = LinearGradient(colors: [navy, laut]);
}

ThemeData buatTema() {
  final scheme = ColorScheme.fromSeed(
    seedColor: Warna.laut,
    primary: Warna.laut,
    secondary: Warna.kuning,
    surface: Colors.white,
    error: Warna.tenun,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: 'DMSans',
    scaffoldBackgroundColor: Warna.pasir,
    appBarTheme: const AppBarTheme(
      backgroundColor: Warna.pasir,
      foregroundColor: Warna.teks,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: 'DMSans', fontSize: 20, fontWeight: FontWeight.w700, color: Warna.teks),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(54),
        textStyle: const TextStyle(fontFamily: 'DMSans', fontSize: 16, fontWeight: FontWeight.w700),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(50),
        side: const BorderSide(color: Warna.garis),
        foregroundColor: Warna.teks,
        textStyle: const TextStyle(fontFamily: 'DMSans', fontSize: 15, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      hintStyle: const TextStyle(color: Warna.redup),
      prefixIconColor: Warna.redup,
      suffixIconColor: Warna.redup,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Warna.garis),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Warna.garis),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Warna.laut, width: 1.6),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Warna.tenun),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: Warna.lautMuda,
      elevation: 8,
      labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
            fontFamily: 'DMSans',
            fontSize: 12,
            fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
            color: s.contains(WidgetState.selected) ? Warna.laut : Warna.redup,
          )),
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(
            color: s.contains(WidgetState.selected) ? Warna.laut : Warna.redup,
          )),
    ),
    textTheme: const TextTheme(
      bodyMedium: TextStyle(fontSize: 15, color: Warna.teks),
      bodyLarge: TextStyle(fontSize: 16, color: Warna.teks),
    ),
  );
}
