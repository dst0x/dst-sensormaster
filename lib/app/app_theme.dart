import 'package:flutter/material.dart';

// Varian D pilihan Dani: hitam pekat, kartu sedikit lebih terang,
// garis tipis, hijau lime hanya untuk aksen dan tombol utama.
class AppColors {
  AppColors._();

  static const accent = Color(0xFFA6E22E);
  static const ink = Color(0xFFFFFFFF);
  static const muted = Color(0xFF9A9A9A);
  static const background = Color(0xFF0B0B0B);
  static const surface = Color(0xFF161616);
  static const border = Color(0xFF2A2A2A);
  static const indicator = Color(0xFF1E2A12);
}

ThemeData sensorTheme() => ThemeData(
  useMaterial3: true,
  scaffoldBackgroundColor: AppColors.background,
  brightness: Brightness.dark,
  colorScheme: ColorScheme.fromSeed(
    seedColor: AppColors.accent,
    brightness: Brightness.dark,
    surface: AppColors.surface,
  ),
  textTheme: const TextTheme(
    headlineSmall: TextStyle(color: AppColors.ink, fontWeight: FontWeight.w700),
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
