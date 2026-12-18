# Arsitektur dst-sensormaster

Satu codebase Flutter untuk Android, Ubuntu/Linux, dan Windows.
Aturan yang dijaga: register sensor hanya berasal dari datasheet,
tidak dikarang. Yang belum terverifikasi ditandai apa adanya.

## Struktur folder

```
lib/
  main.dart
  app/            MaterialApp + tema Varian D hitam-hijau lime
  core/
    modbus/       CRC, frame FC03/04/06/16, konversi register
    transport/    SerialTransport dan implementasinya:
                  USB Android, COM Windows, termios Linux, sensor virtual
  data/
    models/       SensorProfile, CatalogEntry
    builtin/      9 profil prioritas yang ditulis tangan
    sensor_assets.dart   memuat dua aset JSON di bawah
  features/
    home/         layar utama, auto-scan, kartu koneksi, grid parameter
    catalog/      katalog sensor + editor profil kustom
    config/       formulir slave/baud/parity/stop bit
  shared/widgets/ dropdown baud/parity/stop bit
assets/
  profil_sensor.json    164 profil siap baca hasil ekstraksi datasheet
  katalog_sensor.json   427 entri katalog semua sensor Drive
test/             mengikuti struktur lib/
android/ linux/ windows/   runner platform Flutter
```

## Alur baca sensor

1. Masuk layar Baca Sensor, auto-scan langsung jalan: baud x parity x
   stop bit x slave 0-255.
2. Perangkat yang menjawab dicocokkan ke profil dari setting bawaannya,
   lalu diuji baca parameter pertamanya. Pengguna memilih sensornya.
3. Polling 1 detik: frame baca register, parse respons, konversi
   skala/offset, tampil sebagai nilai bersatuan. Hex hanya di panel debug.
4. Konfigurasi menulis FC06 ke register konfigurasi profil. Register
   yang belum terverifikasi datasheet memicu peringatan dulu.

## Transport per platform

| Platform | Cara akses serial | Catatan |
|---|---|---|
| Android | USB host lewat platform channel Kotlin | CH340/CP210x/FTDI/PL2303, perlu izin USB |
| Ubuntu/Linux | termios lewat dart:ffi, /dev/ttyUSB* | pengguna harus masuk grup dialout |
| Windows | Win32 COM lewat dart:ffi | build di PC Windows |
| Semua | sensor virtual | demo dan uji tanpa hardware |

## Gaya kode

- Nama file snake_case, class PascalCase, import package:.
- Nama variabel menyebut benda domainnya (slaveId, registerAddress,
  frameLog), bukan data/result/handler.
- Komentar hanya untuk hal yang tidak terbaca dari kode: alasan
  protokol, urutan byte, kenapa timeout segitu. Tidak ada dartdoc
  yang mengulang nama fungsi.
- Bahasa komentar Indonesia, istilah protokol tetap Inggris.
- Sebelum commit: dart format, flutter analyze, flutter test harus hijau.
