import 'package:flutter/material.dart';

// Dua palet satu identitas: hijau lime yang sama, latar dan teks
// dibalik. Gelap adalah Varian D pilihan Dani, terang padanannya
// untuk pemakaian siang di lapangan.
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.accent,
    required this.onAccent,
    required this.ink,
    required this.muted,
    required this.background,
    required this.surface,
    required this.surfaceMuted,
    required this.border,
    required this.indicator,
  });

  final Color accent;
  final Color onAccent;
  final Color ink;
  final Color muted;
  final Color background;
  final Color surface;
  final Color surfaceMuted;
  final Color border;
  final Color indicator;

  static const dark = AppPalette(
    accent: Color(0xFFA6E22E),
    onAccent: Color(0xFF0B0B0B),
    ink: Color(0xFFFFFFFF),
    muted: Color(0xFF9A9A9A),
    background: Color(0xFF0B0B0B),
    surface: Color(0xFF161616),
    surfaceMuted: Color(0xFF1C1C1C),
    border: Color(0xFF2A2A2A),
    indicator: Color(0xFF1E2A12),
  );

  // Lime murni terlalu pucat untuk teks di atas putih, jadi aksen
  // terang digelapkan sedikit; tombol tetap lime dengan teks hitam.
  static const light = AppPalette(
    accent: Color(0xFF4E7A00),
    onAccent: Color(0xFF0B0B0B),
    ink: Color(0xFF141414),
    muted: Color(0xFF6B6B6B),
    background: Color(0xFFFAFAF7),
    surface: Color(0xFFFFFFFF),
    surfaceMuted: Color(0xFFF1F1EC),
    border: Color(0xFFE3E3DA),
    indicator: Color(0xFFE4F2C8),
  );

  @override
  AppPalette copyWith({
    Color? accent,
    Color? onAccent,
    Color? ink,
    Color? muted,
    Color? background,
    Color? surface,
    Color? surfaceMuted,
    Color? border,
    Color? indicator,
  }) {
    return AppPalette(
      accent: accent ?? this.accent,
      onAccent: onAccent ?? this.onAccent,
      ink: ink ?? this.ink,
      muted: muted ?? this.muted,
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceMuted: surfaceMuted ?? this.surfaceMuted,
      border: border ?? this.border,
      indicator: indicator ?? this.indicator,
    );
  }

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    return AppPalette(
      accent: Color.lerp(accent, other.accent, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceMuted: Color.lerp(surfaceMuted, other.surfaceMuted, t)!,
      border: Color.lerp(border, other.border, t)!,
      indicator: Color.lerp(indicator, other.indicator, t)!,
    );
  }
}

extension PaletteContext on BuildContext {
  AppPalette get palette => Theme.of(this).extension<AppPalette>()!;
}

ThemeData sensorTheme(Brightness brightness) {
  final palette = brightness == Brightness.dark
      ? AppPalette.dark
      : AppPalette.light;
  final buttonColor = brightness == Brightness.dark
      ? palette.accent
      : const Color(0xFFA6E22E);
  return ThemeData(
    useMaterial3: true,
    scaffoldBackgroundColor: palette.background,
    brightness: brightness,
    extensions: [palette],
    colorScheme: ColorScheme.fromSeed(
      seedColor: palette.accent,
      brightness: brightness,
      surface: palette.surface,
    ),
    // Desain 16 Ringkas Elegan: tipe lebih kecil dan rapat untuk
    // layar desktop, tetap bernapas dan mudah dibaca di HP.
    visualDensity: VisualDensity.compact,
    textTheme: TextTheme(
      headlineSmall: TextStyle(
        color: palette.ink,
        fontSize: 20,
        fontWeight: FontWeight.w700,
      ),
      titleMedium: TextStyle(
        color: palette.ink,
        fontSize: 14.5,
        fontWeight: FontWeight.w600,
      ),
      titleSmall: TextStyle(
        color: palette.ink,
        fontSize: 13.5,
        fontWeight: FontWeight.w600,
      ),
      bodyMedium: TextStyle(color: palette.ink, fontSize: 13.5),
      bodySmall: TextStyle(color: palette.muted, fontSize: 12),
      labelLarge: TextStyle(color: palette.ink, fontSize: 13),
    ),
    cardTheme: CardThemeData(
      color: palette.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: palette.border),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: palette.surface,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: palette.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: palette.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: palette.accent),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: buttonColor,
        foregroundColor: palette.onAccent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: palette.surfaceMuted,
      side: BorderSide(color: palette.border),
      labelStyle: TextStyle(color: palette.ink, fontSize: 11.5),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    ),
    listTileTheme: const ListTileThemeData(
      dense: true,
      contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 2),
    ),
    dialogTheme: DialogThemeData(backgroundColor: palette.surface),
    popupMenuTheme: PopupMenuThemeData(color: palette.surface),
    dividerTheme: DividerThemeData(color: palette.border),
    iconTheme: IconThemeData(color: palette.ink),
  );
}
