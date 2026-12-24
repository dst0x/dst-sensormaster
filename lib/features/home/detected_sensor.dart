import 'package:sensor_modbus/core/transport/serial_transport.dart';
import 'package:sensor_modbus/data/models/sensor_profile.dart';

// Satu perangkat yang menjawab saat auto-scan. profile bisa null kalau
// tidak ada profil yang cocok dengan setting-nya; pengguna tetap bisa
// membacanya setelah memilih profil manual.
class DetectedSensor {
  final int slaveId;
  final SerialSettings settings;
  final SensorProfile? profile;
  // Kandidat teratas bila profil belum meyakinkan, supaya UI
  // menampilkan "Kandidat: MEC10, ..." untuk dipilih manual,
  // bukan generik "profil belum cocok" tanpa petunjuk.
  final List<SensorProfile> candidates;
  // Byte parity/framing error saat verifikasi ketat; 0 berarti
  // setting ini bersih, bukan hasil toleransi penerima.
  final int frameErrors;

  const DetectedSensor({
    required this.slaveId,
    required this.settings,
    this.profile,
    this.candidates = const [],
    this.frameErrors = 0,
  });
}

// Penerima RS485 banyak yang toleran parity/stop bit: sensor ikut
// menjawab saat dipindai setting tetangganya. Tanpa dedupe satu
// sensor tampil berkali-kali. Satu slave pada satu baud cukup satu
// entri, tapi setting yang ditampilkan adalah setting asli sensor
// hasil verifikasi ketat (parity/framing error membedakan), bukan
// 8N1 yang dipaksakan: ada sensor default parity even / stop bit 2.
String detectedKey(int slaveId, int baudRate) => '$slaveId@$baudRate';

// Masukkan kandidat ke daftar terdeteksi. Mengembalikan true bila
// daftar berubah: entri baru, kandidat lebih bersih dari error,
// atau profilnya cocok sedangkan entri lama belum.
bool mergeDetected(List<DetectedSensor> detected, DetectedSensor candidate) {
  // Slave 0 broadcast bukan perangkat: sensor seperti W87XM
  // menjawab di 00 sebagai alias alamat aslinya. Jangan pernah
  // tampilkan sebagai entri sendiri.
  if (candidate.slaveId == 0) return false;
  final key = detectedKey(candidate.slaveId, candidate.settings.baudRate);
  final index = detected.indexWhere(
    (entry) => detectedKey(entry.slaveId, entry.settings.baudRate) == key,
  );
  if (index < 0) {
    detected.add(candidate);
    return true;
  }
  final existing = detected[index];
  final cleaner = candidate.frameErrors < existing.frameErrors;
  final betterProfile =
      (existing.profile == null && candidate.profile != null) ||
      (existing.profile == null &&
          existing.candidates.isEmpty &&
          candidate.candidates.isNotEmpty);
  if (cleaner || betterProfile) {
    detected[index] = candidate;
    return true;
  }
  return false;
}
