# Cara Tambah Profil Sensor

Register **wajib** dari datasheet/manual sensor. Jangan mengarang
register: profil tanpa register cukup masuk katalog berstatus jelas.

## 1. Profil siap baca (aset JSON)

Tambahkan entri ke `assets/profil_sensor.json` pada array `profiles`:

```json
{
  "id": "contoh-sensor",
  "name": "Nama Sensor",
  "sku": "MTI.XXX",
  "category": "Cuaca",
  "defaultSlave": 1,
  "defaultBaud": 9600,
  "defaultParity": "N",
  "defaultStopBits": 1,
  "function": 3,
  "verify": "terverifikasi",
  "note": "Sumber: manual X bab Y, register Z.",
  "sourceFile": "nama-file-datasheet.pdf",
  "config": { "slaveAddress": 48, "baudRate": null, "parity": null, "stopBits": null },
  "parameters": [
    { "name": "Suhu", "address": 0, "type": "int16", "scale": 0.1,
      "offset": 0, "unit": "°C", "decimals": 1,
      "wordSwap": false, "byteSwap": false }
  ]
}
```

- `type`: `uint16` | `int16` | `uint32` | `int32` | `float32`.
- `verify`: `terverifikasi` | `sebagian` | `belum`.
- `config`: register tulis Slave ID/Baud/Parity/Stop Bit; `null`
  bila belum terverifikasi (aplikasi memberi peringatan sebelum menulis).
- `wordSwap`/`byteSwap`: untuk urutan kata/byte float32 & int32 nonstandar.

## 2. Profil bawaan (kode)

Profil prioritas yang selalu ada: `lib/data/builtin/builtin_profiles.dart`.

## 3. Profil kustom (pengguna)

Di aplikasi: Katalog → Lengkapi register. Tersimpan selama sesi.

## 4. Verifikasi

```bash
flutter test   # aset profil valid, ID unik, parameter tidak kosong
```
