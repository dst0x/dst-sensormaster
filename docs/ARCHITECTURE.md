# Arsitektur — dst-sensormaster (Sensor Modbus Mertani)

Satu codebase Flutter untuk Android, Ubuntu/Linux, dan Windows.
Prinsip: lapisan bawah tidak tahu UI; fitur tidak tahu detail platform;
register sensor hanya berasal dari datasheet (tidak dikarang).

## Struktur folder

```
lib/
  main.dart                  Titik masuk tipis
  app/
    app.dart                 MaterialApp
    app_theme.dart           Palet Varian D hitam-hijau lime + tema
  core/
    modbus/
      modbus.dart            Barrel export inti Modbus
      modbus_crc.dart        CRC-16 Modbus RTU
      modbus_frame.dart      Bangun frame FC03/04/06/16, parse respons, exception
      register_codec.dart    RegType + decode/encode register ke nilai teknik
    transport/
      transport.dart         Barrel export lapisan transport
      serial_transport.dart  SerialConfig + antarmuka SerialTransport
      simulation_transport.dart  Sensor virtual (demo/uji tanpa hardware)
      android_usb_transport.dart USB host Android via platform channel Kotlin
      desktop_serial_transports.dart  Pembungkus COM Windows & serial Linux
      windows_serial.dart    Win32 COM via dart:ffi
      linux_serial.dart      termios /dev/ttyUSB* via dart:ffi
      transport_factory.dart realTransport() memilih per platform
  data/
    models/
      sensor_profile.dart    SensorProfile, SensorParameter, ConfigRegisters, VerifyStatus
      catalog_entry.dart     Entri katalog sensor Drive
    builtin/
      builtin_profiles.dart  9 profil bawaan prioritas
    repositories/
      sensor_repository.dart Muat aset JSON profil + katalog
  features/
    home/home_page.dart      Layar utama: baca, auto-scan otomatis, konfigurasi, katalog
    catalog/catalog_view.dart        Katalog: cari + filter kategori
    catalog/custom_profile_dialog.dart  Editor profil kustom
    config/config_form.dart  Formulir Slave ID/Baud/Parity/Stop Bit
  shared/
    app_constants.dart       Konstanta serial/scan/polling terpusat
    widgets/section_card.dart  Kartu bagian standar
assets/
  profil_sensor.json         164 profil siap baca hasil ekstraksi datasheet
  katalog_sensor.json        427 entri katalog semua sensor Drive
test/                        Mengikuti struktur lib/ (core, data)
docs/                        Dokumentasi ini
android/ linux/ windows/     Runner platform Flutter
```

## Alur data

1. Masuk layar Baca Sensor → auto-scan otomatis memindai
   baud × parity × stop bit × slave 1–32 (`AppConstants`).
2. Sensor terdeteksi dicocokkan ke profil (slave/baud/parity/stop +
   uji baca parameter pertama). Pengguna memilih sensor.
3. Polling 1 detik: `ModbusFrame.readRequest` → `SerialTransport.transact`
   → `parseReadResponse` → `decodeValue` (skala/offset) → nilai matang
   bersatuan. Hex hanya tampil di panel debug.
4. Konfigurasi menulis FC06 ke register konfigurasi profil; register
   yang belum terverifikasi datasheet memicu peringatan dulu.

## Transport per platform

| Platform | Implementasi | Catatan |
|---|---|---|
| Android | USB host Kotlin (CH340/CP210x/FTDI) | Izin USB, OTG |
| Ubuntu/Linux | termios FFI, `/dev/ttyUSB*` `/dev/ttyACM*` | Grup `dialout` |
| Windows | Win32 COM FFI | Build di PC Windows |
| Semua | `SimulationTransport` | Sensor virtual untuk demo/uji |

## Aturan kode

- Nama file `snake_case`, class `PascalCase`, import `package:`.
- API publik berdokumentasi dartdoc (Bahasa Indonesia).
- `analysis_options.yaml`: strict casts/inference + lint pilihan.
- Wajib hijau sebelum commit: `dart format`, `flutter analyze`, `flutter test`.
