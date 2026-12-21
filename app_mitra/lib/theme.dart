import 'package:flutter/material.dart';

/// Warna: biru laut Flores + merah tenun ikat.
class Warna {
  static const laut = Color(0xFF0B5C7A);
  static const lautMuda = Color(0xFFE3F1F6);
  static const tenun = Color(0xFF9E2B25);
  static const pasir = Color(0xFFF6EFE3);
}

ThemeData buatTema() {
  final scheme = ColorScheme.fromSeed(
    seedColor: Warna.laut,
    primary: Warna.laut,
    secondary: Warna.tenun,
    surface: Colors.white,
  );
  return ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    scaffoldBackgroundColor: Warna.pasir,
    appBarTheme: const AppBarTheme(
      backgroundColor: Warna.laut,
      foregroundColor: Colors.white,
      centerTitle: false,
    ),
    // Tombol besar supaya mudah ditekan
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(56),
        textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    ),
    textTheme: const TextTheme(
      bodyMedium: TextStyle(fontSize: 16),
      bodyLarge: TextStyle(fontSize: 17),
    ),
  );
}
