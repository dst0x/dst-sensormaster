# Changelog

Format mengikuti Keep a Changelog; versi mengikuti pubspec.

## [1.0.0] - 2026-12-18

### Ditambahkan
- Aplikasi lintas platform Android + Ubuntu/Linux + Windows (satu codebase Flutter)
  untuk membaca, memantau, dan mengonfigurasi sensor industri via USB-to-RS485 Modbus RTU.
- Auto-parsing: parameter tampil nilai desimal terkonversi + satuan, polling 1 detik,
  hex hanya di panel debug.
- Auto-scan otomatis saat masuk layar Baca Sensor (baud × parity × stop bit × slave 1–32),
  pengguna tinggal memilih sensor terdeteksi.
- Konfigurasi Slave Address, Baud Rate, Parity, Stop Bit via FC06 dengan peringatan
  bila register belum terverifikasi datasheet.
- 164 profil siap baca (656 parameter) hasil ekstraksi semua datasheet folder Drive,
  katalog 427 entri semua sensor, 9 profil bawaan, editor profil kustom.
- Mode Simulasi sensor virtual untuk demo dan uji tanpa hardware.
- Desain Varian D Dashboard Instrumen Padat hitam-hijau lime, elegan minimalis anti AI slop.

### Diubah
- Struktur project dirapikan ke standar profesional: `lib/app`, `lib/core`
  (modbus, transport), `lib/data` (models, builtin, repositories), `lib/features`
  (home, catalog, config), `lib/shared` (konstanta, widget); test mengikuti struktur lib;
  dokumentasi di `docs/`; analysis_options ketat.
