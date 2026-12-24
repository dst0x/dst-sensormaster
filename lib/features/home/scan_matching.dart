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
  // Satuan yang dulu lolos generik membuat blok MEC10 (suhu/VWC/
  // EC/salinitas/TDS/epsilon) terbaca wajar sebagai cuaca/gas:
  // noise 350 dB, sunshine 150 jam, gas ribuan ppb. Batasi.
  if (unit == 'dB') return value >= 0 && value <= 140;
  if (unit == 'ppb') return value >= 0 && value <= 2000;
  if (unit == 'µg/m³') return value >= 0 && value <= 1000;
  if (unit == 'lux') return value >= 0 && value <= 200000;
  if (unit == 'klux') return value >= 0 && value <= 200;
  if (unit == 'mm/min') return value >= 0 && value <= 10;
  if (unit == 'MJ/m²') return value >= 0 && value <= 100;
  if (unit == 'µS/cm') return value >= 0 && value <= 200000;
  if (name.contains('sunshine')) return value >= 0 && value <= 24;
  // Epsilon/dielektrik tanah: air ~80, tanah kering ~3-5.
  if (name.contains('epsilon'))
    return value == 0 || (value >= 1 && value <= 80);
  if (name.contains('direction') || name.contains('compass')) {
    return value >= 0 && value <= 360;
  }
  // Satuan lain: cukup tidak negatif besar / tidak meledak.
  return value >= -100000 && value <= 1000000;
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
    var implausible = 0;
    var evidence = 0.0;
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
      if (plausibleValue(parameter, value, raw)) {
        matched++;
        // Nilai 0 bukti lemah: register di luar peta sensor lain
        // sering 0 dan terbaca "hujan 0, angin 0, radiasi 0"
        // untuk profil cuaca belasan parameter. Tanpa diskon ini
        // MEC10 6/6 kalah skor dari cuaca 14/15 di bloknya sendiri
        // (lapangan 24 Des: slave 7 soil belum cocok).
        evidence += raw == 0 ? 0.3 : 1.0;
      } else {
        implausible++;
      }
    }
    if (inBlock == 0 || matched == 0) continue;
    // Cakupan: parameter di blok yang wajar. Profil satu parameter
    // (mis. RK500-07 float di reg 0) tidak boleh mengalahkan
    // profil belasan parameter yang semuanya wajar hanya karena
    // register 0 kebetulan terbaca.
    final judged = inBlock - sentinel;
    final coverage = judged == 0 ? 0.0 : matched / judged;
    // Parameter tidak wajar adalah bukti melawan, bukan sekadar
    // tidak menambah: suhu 299 °C di blok MEC10 harus menghukum
    // profil cuaca yang membacanya.
    var score = evidence * coverage - implausible * 1.5;
    if (profile.defaultSlave == slaveId) score += 0.5;
    if (profile.verify == VerifyStatus.terverifikasi) score += 0.25;
    // Profil kerangka tanpa datasheet (mis. SEN66) tidak boleh
    // bersaing setara: blok MEC10 terbaca wajar sebagai PM/VOC/
    // suhu/RH SEN66 dan margin gagal, soil tampil belum cocok.
    if (profile.verify == VerifyStatus.belum) score -= 2;
    // Sentinel channel kosong adalah pola keluarga W87XM, bukan
    // bukti melawan; beri sedikit nilai bila sisanya wajar.
    if (sentinel > 0 && matched >= 3) score += 0.25;
    // Sidik jari MEC10 lapangan. Bukti 24 Des 14:03 slave 7:
    // reg 0-6 = 2911,0,0,0,91,0,523. Suhu 29,11 C wajar,
    // VWC/EC/salinitas nol (tanah kering / kanal kosong), reg 4
    // kecil, reg 5 nol, reg 6 = 523 belum terpetakan (datasheet
    // MEC10 tidak ada; jangan ditafsirkan sebagai epsilon/EC).
    // Syarat lama >=3 bukan nol di reg 0-5 + ekor 6-15 kosong
    // gugur oleh bukti ini. Pola jarang ini + ekor jauh kosong
    // membedakan dari W87XM (tekanan 10130 reg 6, ekor ramai),
    // yang juga punya sidik jari config sendiri.
    if (profile.id == 'soil-mec10' &&
        mec10SoilPattern(registers, function: function, baudRate: baudRate)) {
      score += 4;
    }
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

// Pola tanah kering MEC10 dari bukti lapangan 24 Des 14:03
// slave 7: reg 0-6 = 2911,0,0,0,91,0,523. Suhu 29,11 C wajar,
// VWC/EC/salinitas nol (tanah kering / kanal kosong), reg 6 =
// 523 belum terpetakan (datasheet MEC10 tidak ada; jangan
// ditafsirkan sebagai epsilon/EC). Ekor jauh kosong membedakan
// dari W87XM (tekanan 10130 reg 6, ekor ramai).
bool mec10SoilPattern(
  List<int> registers, {
  required int function,
  required int baudRate,
}) {
  if (function != 3 || baudRate != 9600 || registers.length < 7) {
    return false;
  }
  final tempRaw = registers[0] > 0x7FFF ? registers[0] - 0x10000 : registers[0];
  final soilPlausible =
      tempRaw >= 1000 &&
      tempRaw <= 6000 &&
      registers[1] <= 10000 &&
      registers[2] <= 20000 &&
      registers[3] <= 20000 &&
      registers[4] <= 20000 &&
      (registers[5] == 0 || (registers[5] >= 100 && registers[5] <= 8000));
  final nonzero = registers.take(7).where((r) => r != 0).length;
  final tail = registers.skip(7).toList();
  final tailEmpty =
      registers.length <= 8 ||
      tail.where((r) => r == 0).length >= (tail.length * 3 + 3) ~/ 4;
  final sparseSoil =
      registers[1] <= 10000 &&
      registers[6] <= 20000 &&
      registers.take(7).where((r) => r == 0).length >= 3;
  return soilPlausible && nonzero >= 2 && sparseSoil && tailEmpty;
}

// Status identitas hasil scan profil terpilih. Menjawab saja
// tidak cukup jadi nama polos: slave 7 soil MEC10 ikut tampil
// sebagai BGT-W87XM1 saat profil itu yang dipilih (24 Des
// 14:48). Yang menjawab tetap ditampilkan, tapi labelnya
// membedakan sidik jari cocok vs belum tentu profil ini.
enum IdentityStatus { terkonfirmasi, belumTentu }

// Tentukan status dari blok + sidik jari yang berhasil dibaca.
// [w87Config] isi [kodeBaud, protokol, registerAlamat] untuk
// profil W87, null bila tidak terbaca. Profil tanpa sidik jari
// khusus memakai kewajaran blok sebagai konfirmasi nilai.
IdentityStatus profileIdentityStatus(
  SensorProfile profile,
  List<int> registers, {
  required int slaveId,
  List<int>? w87Config,
}) {
  if (isW87Profile(profile)) {
    if (w87Config != null &&
        w87Config.length >= 3 &&
        isW87Fingerprint(
          baudCode: w87Config[0],
          protocol: w87Config[1],
          addressRegister: w87Config[2],
          slaveId: slaveId,
          baudRate: profile.defaultBaud,
        )) {
      return IdentityStatus.terkonfirmasi;
    }
    return IdentityStatus.belumTentu;
  }
  if (profile.id == 'soil-mec10') {
    return mec10SoilPattern(
          registers,
          function: profile.function,
          baudRate: profile.defaultBaud,
        )
        ? IdentityStatus.terkonfirmasi
        : IdentityStatus.belumTentu;
  }
  return profileBlockPlausible(profile, registers, slaveId: slaveId)
      ? IdentityStatus.terkonfirmasi
      : IdentityStatus.belumTentu;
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

// Jeda sepi yang masih harus ditunggu sebelum frame berikutnya
// boleh dikirim, dihitung dari aktivitas bus terakhir. Datasheet
// W87XM: jeda antar frame >=500 ms, berlaku untuk frame ke slave
// mana pun di bus yang sama, bukan hanya ke sensor itu sendiri.
// Bug 24 Des sore: setelah slave 7 selesai diverifikasi, probe
// slave 8 langsung dikirim dan W87XM diam.
Duration quietDelayNeeded(DateTime? lastBusActivity, DateTime now) {
  if (lastBusActivity == null) return Duration.zero;
  final elapsed = now.difference(lastBusActivity);
  if (elapsed >= interFrameGap) return Duration.zero;
  return interFrameGap - elapsed;
}

// Scan profil terpilih di Baca Sensor (Dani 24 Des 14:20):
// user pilih profil dulu, scan hanya memprobe profil itu.
// Tab Auto-Scan memindai semua sensor tanpa terpaku profil.
// Blok register yang diprobe untuk satu profil: dari alamat 0
// sampai akhir parameter terakhir, dibatasi 16 register. Profil
// yang parameter pertamanya jauh (>=16) diprobe di parameter
// pertamanya saja.
({int address, int count}) profileProbeRange(SensorProfile profile) {
  if (profile.parameters.isEmpty) return (address: 0, count: 1);
  var maxEnd = 0;
  var minAddress = 1 << 30;
  for (final parameter in profile.parameters) {
    final end = parameter.address + parameter.type.registerCount;
    if (end > maxEnd) maxEnd = end;
    if (parameter.address < minAddress) minAddress = parameter.address;
  }
  if (minAddress >= 16) {
    final first = profile.parameters.first;
    return (address: first.address, count: first.type.registerCount);
  }
  // Minimal 8 register: sidik jari MEC10 butuh reg 6-7 di luar
  // peta parameternya (6 parameter), blok 6 tidak pernah
  // terkonfirmasi.
  return (address: 0, count: maxEnd.clamp(8, 16));
}

// Penerimaan scan profil terpilih (Dani 24 Des 14:39): user
// sudah memilih profilnya sendiri, jadi jawaban Modbus valid
// (CRC benar, slave cocok, sudah dicek parser) dari alamat itu
// = terdeteksi sebagai profil terpilih. Kewajaran nilai hanya
// peringatan di log, tidak menolak: blok W87XM asli
// 289, 585, 3276, ... pernah ditolak padahal pembacaan normal.
bool profileScanAccepts(List<int> registers) => registers.isNotEmpty;

// Apakah blok yang terbaca (mulai alamat 0) masuk akal sebagai
// profil terpilih. Sensor lain di bus yang kebetulan menjawab
// function code yang sama tidak langsung dilabeli profil ini:
// mayoritas parameter di blok harus wajar.
bool profileBlockPlausible(
  SensorProfile profile,
  List<int> registers, {
  required int slaveId,
}) {
  final matches = scoreProfiles(
    [profile],
    registers,
    slaveId: slaveId,
    baudRate: profile.defaultBaud,
    parity: profile.defaultParity,
    stopBits: profile.defaultStopBits,
    function: profile.function,
  );
  if (matches.isEmpty) return false;
  final match = matches.first;
  final inBlock = profile.parameters
      .where((p) => p.address + p.type.registerCount <= registers.length)
      .length;
  if (inBlock == 0) return false;
  // Ekor register di luar peta profil yang ramai berarti sensor
  // lain (blok cuaca tekanan/angin di reg 6+ terbaca wajar
  // sebagai tanah di reg 0-5). Blok pendek tidak memberi bukti.
  var maxEnd = 0;
  for (final parameter in profile.parameters) {
    final end = parameter.address + parameter.type.registerCount;
    if (end > maxEnd) maxEnd = end;
  }
  final beyond = registers.skip(maxEnd).toList();
  if (beyond.length >= 4 &&
      beyond.where((r) => r != 0 && r != 0x7FFF).length * 2 > beyond.length) {
    return false;
  }
  // Minimal separuh parameter di blok wajar, dan skor positif.
  return match.score > 0 && match.matchedParameters * 2 >= inBlock;
}
