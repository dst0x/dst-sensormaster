# Kontribusi

1. Baca `docs/ARCHITECTURE.md` sebelum mengubah struktur.
2. Register sensor wajib dari datasheet; tandai status verifikasi dengan jujur,
   jangan mengarang register.
3. Nama file `snake_case`, class `PascalCase`, import `package:sensor_modbus/...`,
   dokumentasi dartdoc Bahasa Indonesia untuk API publik.
4. Sebelum commit wajib hijau:

   ```bash
   dart format lib test
   flutter analyze
   flutter test
   ```

5. Pesan commit jelas: apa, kenapa, file yang berubah, cara menguji.
6. Jangan commit binary (APK, bundle, ZIP, PDF laporan) — lihat `.gitignore`.
