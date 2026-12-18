import 'package:flutter/material.dart';

/// Palet Varian D hitam-hijau lime pilihan Dani.
///
/// Flat, hairline 1px, sudut membulat lembut, aksen hijau hemat,
/// tanpa gradien/glassmorphism (anti AI slop, elegan minimalis).
abstract final class AppColors {
  /// Hijau lime utama (tombol, aksen aktif).
  static const accent = Color(0xFFA6E22E);

  /// Teks utama putih.
  static const ink = Color(0xFFFFFFFF);

  /// Teks sekunder abu.
  static const muted = Color(0xFF9A9A9A);

  /// Latar hitam pekat.
  static const background = Color(0xFF0B0B0B);

  /// Permukaan kartu, sedikit lebih terang dari latar.
  static const surface = Color(0xFF161616);

  /// Garis hairline pemisah.
  static const border = Color(0xFF2A2A2A);

  /// Isi indikator navigasi (hijau sangat tua).
  static const indicator = Color(0xFF1E2A12);
}

/// Tema Material aplikasi Sensor Modbus Mertani.
abstract final class AppTheme {
  /// Tema gelap hitam-hijau lime.
  static ThemeData get dark => ThemeData(
    useMaterial3: true,
    scaffoldBackgroundColor: AppColors.background,
    brightness: Brightness.dark,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.accent,
      brightness: Brightness.dark,
      surface: AppColors.surface,
    ),
    textTheme: const TextTheme(
      headlineSmall: TextStyle(
        color: AppColors.ink,
        fontWeight: FontWeight.w700,
      ),
      titleMedium: TextStyle(color: AppColors.ink, fontWeight: FontWeight.w600),
      bodyMedium: TextStyle(color: AppColors.ink),
      bodySmall: TextStyle(color: AppColors.muted),
    ),
    cardTheme: CardThemeData(
      color: AppColors.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.border),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surface,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.border),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.accent,
        foregroundColor: Colors.black,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      ),
    ),
  );
}
