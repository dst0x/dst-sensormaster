# Kontribusi

1. Baca docs/ARCHITECTURE.md sebelum mengubah struktur.
2. Register sensor wajib dari datasheet. Tandai status verifikasinya
   dengan jujur, jangan mengarang register.
3. Ikuti gaya kode di docs/ARCHITECTURE.md: nama domain yang spesifik,
   komentar seperlunya untuk alasan protokol saja.
4. Sebelum commit, ketiganya harus hijau:

   ```bash
   dart format lib test
   flutter analyze
   flutter test
   ```

5. Pesan commit singkat dalam bahasa Inggris, satu baris cukup.
   Contoh: `refactor: tidy naming and code comments`,
   `fix: scan timeout too short for slow sensors`.
6. Jangan commit binary (APK, bundle, ZIP, PDF laporan), lihat .gitignore.
