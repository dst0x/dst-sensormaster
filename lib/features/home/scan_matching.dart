import 'package:sensor_modbus/core/modbus/register_codec.dart';
import 'package:sensor_modbus/data/models/sensor_profile.dart';

// Pencocokan profil saat scan.
//
// Bug lapangan 24 Des 2026: sensor cuaca W87XM di slave 7/8
// terdeteksi sebagai MEC10/RK500-07. Penyebabnya kandidat dulu
// disaring defaultSlave == slave yang menjawab (W87XM default 1,
// jadi tidak pernah jadi kandidat di slave 7/8) dan cocok cukup
// parameter pertama terbaca, padahal register 0 hampir semua
// sensor bisa dibaca sensor lain.
//
// Sekarang: alamat bawaan hanya prioritas skor, bukan saringan.
// Blok register 0..15 dibaca sekali, semua profil dengan baud/
// parity/stop bawaan yang sama dinilai dari seluruh parameternya
// di dalam blok plus kewajaran nilai. Profil hanya dinyatakan
// cocok bila skornya jelas di atas kandidat lain; ragu berarti
// "profil belum cocok", bukan tebakan nama sensor.

// Timeout probe. Datasheet W87XM bab 8 mewajibkan jeda antar
// frame >=500 ms; timeout 250 ms lama membuat frame berikutnya
// dikirim sebelum sensor selesai menjawab, apalagi ada sensor
// lain di bus yang sama, lalu W87XM diam. Minimal 600 ms di
// baud <=9600, 500 ms di atasnya, baud rendah lebih lama.
Duration probeTimeout(int baudRate) {
  final frameMs = (15 * 10 * 1000 / baudRate).ceil();
  final floor = baudRate <= 9600 ? 600 : 500;
  final total = frameMs * 2 + 500;
  return Duration(milliseconds: total < floor ? floor : total);
}

// Jeda sepi antar probe. Sama alasannya: W87XM butuh >=500 ms
// antar frame. Jeda ini hanya setelah ada yang menjawab atau
// frame terlambat terlihat; alamat kosong tidak perlu menunggu
// selama itu karena timeout-nya sendiri sudah jeda sepi.
const interFrameGap = Duration(milliseconds: 550);

// Jeda antar percobaan alamat. Tanpa ini alamat berikutnya
// langsung ditembak begitu timeout habis, dan jawaban terlambat
// bisa menabrak probe itu.
const scanAddressGap = Duration(milliseconds: 100);

class ProfileMatch {
  final SensorProfile profile;
  final double score;
  final int matchedParameters;
  const ProfileMatch(this.profile, this.score, this.matchedParameters);
}

// Kewajaran nilai teknik per satuan. Sentinel 0x7FFF (channel
// kosong di W87XM dan keluarga sejenis) tidak dihitung cocok,
// tapi juga tidak menghukum: channel memang boleh tidak terpasang.
bool plausibleValue(SensorParameter parameter, double value, int raw) {
  if (raw == 0x7FFF || raw == 0xFFFF) return false;
  if (!value.isFinite) return false;
  // Float denormal nyaris nol: hasil membaca dua register integer
  // sensor lain sebagai float32, bukan nilai turbiditas dsb.
  if (parameter.type == RegisterType.float32 &&
      value != 0 &&
      value.abs() < 1e-6) {
    return false;
  }
  final unit = parameter.unit;
  final name = parameter.name.toLowerCase();
  if (unit == '%RH' || unit == '%') return value >= 0 && value <= 100;
  if (unit == '°C') return value >= -40 && value <= 85;
  if (unit == '°') return value >= 0 && value <= 360;
  if (unit == 'hPa') return value >= 300 && value <= 1200;
  if (unit == 'pH') return value >= 0 && value <= 14;
  if (unit == 'm/s') return value >= 0 && value <= 75;
  if (unit == 'NTU') return value >= 0 && value <= 4000;
  if (unit == 'ppm') return value >= 0 && value <= 10000;
  if (unit == 'W/m²') return value >= 0 && value <= 2000;
  if (name.contains('direction') || name.contains('compass')) {
    return value >= 0 && value <= 360;
  }
  // Satuan lain: cukup tidak negatif besar / tidak meledak.
  return value >= -100000 && value <= 1000000;
}

// Apakah register parameter pertama cocok dengan profil yang sudah
// dipilih pengguna. Channel kosong (0x7FFF) tetap dianggap cocok.
bool fitsProfile(SensorParameter parameter, List<int> registers) {
  if (registers.length < parameter.type.registerCount) return false;
  final raw = registers.first;
  if (raw == 0x7FFF) return true;
  final value = decodeRegister(
    registers.sublist(0, parameter.type.registerCount),
    parameter.type,
    parameter.scale,
    parameter.offset,
    wordSwap: parameter.wordSwap,
    byteSwap: parameter.byteSwap,
  );
  return plausibleValue(parameter, value, raw);
}

// Nilai semua profil terhadap blok register yang sudah dibaca.
// [registers] isi register mulai alamat 0. Hanya profil dengan
// function dan setting bawaan sama yang dinilai; alamat bawaan
// memberi bonus kecil, tidak menyaring.
List<ProfileMatch> scoreProfiles(
  List<SensorProfile> profiles,
  List<int> registers, {
  required int slaveId,
  required int baudRate,
  required String parity,
  required int stopBits,
  required int function,
}) {
  final matches = <ProfileMatch>[];
  for (final profile in profiles) {
    if (profile.function != function ||
        profile.defaultBaud != baudRate ||
        profile.defaultParity != parity ||
        profile.defaultStopBits != stopBits ||
        profile.parameters.isEmpty) {
      continue;
    }
    var matched = 0;
    var inBlock = 0;
    var sentinel = 0;
    for (final parameter in profile.parameters) {
      final end = parameter.address + parameter.type.registerCount;
      if (parameter.address < 0 || end > registers.length) continue;
      inBlock++;
      final raw = registers[parameter.address];
      if (raw == 0x7FFF) {
        sentinel++;
        continue;
      }
      final value = decodeRegister(
        registers.sublist(parameter.address, end),
        parameter.type,
        parameter.scale,
        parameter.offset,
        wordSwap: parameter.wordSwap,
        byteSwap: parameter.byteSwap,
      );
      if (plausibleValue(parameter, value, raw)) matched++;
    }
    if (inBlock == 0 || matched == 0) continue;
    // Cakupan: parameter di blok yang wajar. Profil satu parameter
    // (mis. RK500-07 float di reg 0) tidak boleh mengalahkan
    // profil belasan parameter yang semuanya wajar hanya karena
    // register 0 kebetulan terbaca.
    final coverage = matched / inBlock;
    var score = matched * coverage;
    if (profile.defaultSlave == slaveId) score += 0.5;
    if (profile.verify == VerifyStatus.terverifikasi) score += 0.25;
    // Sentinel channel kosong adalah pola keluarga W87XM, bukan
    // bukti melawan; beri sedikit nilai bila sisanya wajar.
    if (sentinel > 0 && matched >= 3) score += 0.25;
    matches.add(ProfileMatch(profile, score, matched));
  }
  matches.sort((a, b) => b.score.compareTo(a.score));
  return matches;
}

// Profil dinyatakan cocok hanya bila buktinya kuat dan jelas
// mengalahkan kandidat kedua. Selain itu null: tampilkan
// "profil belum cocok, pilih manual", jangan nama yang salah.
SensorProfile? confidentMatch(List<ProfileMatch> matches) {
  if (matches.isEmpty) return null;
  final best = matches.first;
  final total = best.profile.parameters.length;
  final needed = total < 3 ? total : 3;
  if (best.matchedParameters < needed) return null;
  if (matches.length > 1) {
    final second = matches[1];
    // Margin: skor terbaik harus 1,5x kandidat kedua, kecuali
    // kandidat kedua hanya cocok 1 parameter generik.
    if (second.matchedParameters >= 2 && best.score < second.score * 1.5) {
      return null;
    }
  }
  return best.profile;
}

// Sidik jari keluarga W87XM/W87XP1 dari datasheet (tidak ada
// register ID): reg 0x0010 kode baud (nilai x4800), 0x0014
// protokol = 1, 0x0020 alamat harus sama dengan slave yang
// menjawab. Ketiganya cocok = sangat khas keluarga ini.
bool isW87Fingerprint({
  required int baudCode,
  required int protocol,
  required int addressRegister,
  required int slaveId,
  required int baudRate,
}) {
  return protocol == 1 &&
      addressRegister == slaveId &&
      baudCode * 4800 == baudRate;
}

bool isW87Profile(SensorProfile profile) =>
    profile.id == 'bgt-w87xm1' || profile.id == 'bgt-w87xp1';
