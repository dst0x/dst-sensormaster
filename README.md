# dst-sensormaster — Sensor Modbus Mertani

Repo: `dst0x/dst-sensormaster`. Dokumentasi: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) · [docs/BUILD.md](docs/BUILD.md) · [docs/TAMBAH_PROFIL_SENSOR.md](docs/TAMBAH_PROFIL_SENSOR.md) · [CHANGELOG.md](CHANGELOG.md)

Aplikasi lintas platform (Android + Windows + Ubuntu/Linux, satu codebase Flutter) untuk membaca, memantau, dan mengonfigurasi sensor industri lewat USB-to-RS485 / serial Modbus RTU.

## Fitur
1. **Auto-parsing** — pilih profil, parameter tampil nilai desimal terkonversi + satuan, polling 1 detik. Hex hanya di panel Debug.
2. **Konfigurasi** — ubah Slave Address, Baud Rate, Parity, Stop Bit via FC06, dengan peringatan bila register belum terverifikasi datasheet.
3. **Auto-scan** — baud 2400–115200, parity N/E/O, stop bit 1/2, slave 1–32.
4. **Katalog lengkap** — semua sensor folder Google Drive (450 file, 427 entri setelah duplikat digabung, versi PAKAI YANG INI/TERBARU diutamakan), cari + filter kategori Cuaca/WQMS/Level/Tanah/Gas/Flow.
5. **Profil kustom** — nama, register, tipe uint16/int16/uint32/int32/float32, skala, satuan.
6. **Mode Simulasi** — sensor virtual menjawab Modbus, demo tanpa hardware.

Alur: masuk Baca Sensor → auto-scan otomatis → pilih sensor terdeteksi → nilai real-time → ubah pengaturan → sambung ulang + verifikasi scan.

## Profil siap baca & status verifikasi
| Profil | SKU | Status |
|---|---|---|
| Soil 3-in-1 | MTI.AWS.INF.MEC10 | Belum ada datasheet — register pola umum |
| Holykell HPT607 | MTI.WL.SM.HK.607 | Sebagian (F518 TERBARU, reg 0x0013) |
| MACSENSOR L703 | MTI.WL.SM.MC.L703 | Sebagian (F518 PAKAI YANG INI) |
| Daruifuno DPH790 pH | MTI.WQMS.DRFN.DPH790 | Sebagian (via MCC200 FC04 float) |
| Daruifuno DEC790 EC/TDS | MTI.WQMS.DRFN.DEC790 | Sebagian |
| Daruifuno MLSS321 TSS | MTI.WQMS.DRFN.MLSS321 | Sebagian (via MCC200) |
| BGT WS-601SS2 | MTI.RR.TB.BT.SS2 | Sebagian (pulse utama, RS485 alamat 2) |
| Infwin DigiGas CO | MTI.AWS.INF.DIGIGAS | Terverifikasi (9600 8N1 slave 1 reg 0x0001) |
| SEN66 PM2.5/VOC | MTI.AWS.SEN.SEN66 | Belum ada datasheet — kerangka saja |

Sensor katalog lain berstatus "register belum diekstrak", tidak dikarang. Lengkapi via tombol Lengkapi register.

## Android
Install APK (sideload, debug signing). Colok adapter USB-to-RS485 (CH340/CP210x/FTDI) via OTG, A/B ke sensor, power sesuai datasheet. Matikan Simulasi, pilih profil, izinkan USB, Hubungkan — atau Auto-Scan dulu.

## Windows
Di PC Windows (Flutter + Visual Studio C++):
```powershell
cd sensor-modbus-flutter
flutter pub get
flutter build windows --release
```
Hasil `build\windows\x64\runner\Release\`. Adapter muncul sebagai port COM.
Android dari source: `flutter build apk --release`.

## Ubuntu / Linux
Bundle siap jalan: `sensor-modbus-ubuntu-x64.tar.gz` (x86_64, dibangun di Ubuntu 24.04).
```bash
tar -xzf sensor-modbus-ubuntu-x64.tar.gz
cd sensor-modbus-ubuntu
./sensor_modbus
```
Folder `data/` dan `lib/` harus tetap di samping executable. Kebutuhan: GTK 3 (`sudo apt install libgtk-3-0` bila belum ada). Adapter USB-to-RS485 muncul sebagai `/dev/ttyUSB0` / `/dev/ttyACM0`; beri izin akses sekali:
```bash
sudo usermod -aG dialout $USER   # lalu logout/login ulang
ls -l /dev/ttyUSB* ; groups
```
Build dari source di Ubuntu:
```bash
sudo apt install clang cmake ninja-build pkg-config libgtk-3-dev liblzma-dev libstdc++-12-dev
flutter config --enable-linux-desktop
flutter build linux --release
# hasil: build/linux/x64/release/bundle/
```

## Teknis
Modbus RTU murni Dart (CRC16, FC03/04/06/16, parsing tipe data, skala/offset). Android USB host platform channel Kotlin bulk transfer CH340/CP210x/FTDI. Windows COM via Win32 dart:ffi. Linux `/dev/ttyUSB*`/`/dev/ttyACM*` via libc termios dart:ffi (`lib/core/transport/linux_serial.dart`). Katalog `assets/katalog_sensor.json`.

## Batasan jujur
- Transport Android USB & Windows COM belum teruji hardware nyata; terverifikasi: logika Modbus, parsing, simulasi, auto-scan sensor virtual (unit test). Transport Linux terverifikasi lewat pasangan PTY virtual (frame Modbus terkirim & respons terbaca), belum hardware RS485 nyata.
- Register konfigurasi kebanyakan profil belum terverifikasi; aplikasi memperingatkan. Kode parity 0/1/2 pola umum.
- Profil kustom tersimpan selama sesi (belum persisten antar-restart).
- Auto-scan slave 1–32.
- PL2303 dikenali, baud bawaan adapter.

## Uji
`flutter test`

## Update 18 Des 2026 — Ekstraksi semua sensor + Varian D
- Semua datasheet folder Drive diekstrak per kategori: **164 profil siap baca (656 parameter)** di `assets/profil_sensor.json`, ditambah 9 profil bawaan. Rincian: Cuaca 53, WQMS 57, Level 27, Tanah 14, Gas 10, Flow 3.
- Entri tanpa register tetap di katalog berstatus jelas (136 tidak-ada-register, 60 bukan-Modbus, 12 tidak-terbaca, 3 duplikat, 41 non-sensor dilewati). Laporan: `laporan-ekstraksi-semua-sensor.pdf/.xlsx`, data per kategori di `ekstraksi/`.
- Tema **Varian D Dashboard Instrumen Padat** hitam-hijau lime: latar #0B0B0B, kartu #161616 border hairline, tombol pill #A6E22E teks hitam, search pill abu gelap, bottom nav hitam, grid parameter padat.
- Alur baru: masuk layar **Baca Sensor** langsung **auto-scan otomatis**, hasil daftar sensor terdeteksi (slave/baud/parity/stop + profil cocok), pilih **Baca** lalu parameter tampil real-time. Tombol **Scan ulang** tetap ada.
- APK dirakit dari AOT Flutter + aset baru, ditandatangani kunci debug. Bila update gagal karena tanda tangan berbeda dari versi sebelumnya, uninstall versi lama dulu. Transport USB/COM tetap belum teruji hardware nyata.

## Lisensi

Copyright 2026 Dani Setiyono. Dilisensikan di bawah [Apache License 2.0](LICENSE).
