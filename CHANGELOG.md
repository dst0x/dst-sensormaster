# Changelog

Format mengikuti Keep a Changelog; versi mengikuti pubspec.

## Belum dirilis

### Ditambahkan
- Tab Kalibrasi: hierarki Kategori -> Tipe sensor -> Profil di
  katalog, pemilih profil, dan kalibrasi. Baca/tulis FC06/FC16
  dengan konfirmasi nilai lama -> baru hanya untuk register
  terverifikasi (RIKA RK500-07 0x0050, Water Surface Evaporation
  0x0202); Desun, MEC10, dan kanal Daruifuno/MCC200 ber-badge
  Belum terverifikasi dan tulisnya nonaktif. Kalkulator kurva
  tanah MEC10 dan dua titik kualitas air berjalan lokal.
- Ikon garis tipis digambar sendiri per kategori, tipe sensor,
  dan parameter.

### Diubah
- Desain 16 Ringkas Elegan diterapkan ke semua tab: tipe lebih
  kecil, radius dan padding lebih ramping, tetap lega. Nama
  profil yang ditampilkan cukup tipe singkatnya saja, mis.
  MEC10 dan RK330-01, bukan nama panjang datasheet.
- Ikon tema di header langsung berganti terang/gelap saat
  ditekan, tanpa menu pilihan Terang/Gelap/Sistem.
- Subdomain kategori/tipe sensor pindah ke bar di bawah
  navigation bar (desktop) dan di bawah header (HP), satu state
  untuk tab Baca, Kalibrasi, dan Katalog; chip kategori/tipe di
  kartu Koneksi dihapus. Kategori dan tipe tampil satu baris
  dalam satu card, dipisahkan garis vertikal.
- Layout desktop tiga kolom: panel Konfigurasi pindah ke bawah
  profil di kolom kiri, debug frame di bawah panel parameter kanan,
  kartu parameter tengah mengikuti centang panel kanan. Temuan
  auto-scan tampil progresif saat scan berjalan dan rentang slave
  yang dipindai 0-255 dengan timeout probe menyesuaikan baud.
- Gaya penulisan kode dirapikan: nama variabel/fungsi memakai istilah
  domain sensor dan Modbus, komentar hanya menjelaskan alasan protokol,
  barrel file dan widget tak terpakai dihapus, layar utama dipecah
  jadi kartu-kartu terpisah. Perilaku aplikasi tidak berubah.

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
- Desain Varian D Dashboard Instrumen Padat hitam-hijau lime.

### Diubah
- Struktur project dirapikan ke standar profesional: `lib/app`, `lib/core`
  (modbus, transport), `lib/data` (models, builtin, repositories), `lib/features`
  (home, catalog, config), `lib/shared` (konstanta, widget); test mengikuti struktur lib;
  dokumentasi di `docs/`; analysis_options ketat.
