import 'package:sensor_modbus/core/transport/serial_transport.dart';
import 'package:sensor_modbus/data/models/sensor_profile.dart';
import 'package:sensor_modbus/features/home/scan_matching.dart';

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
  // Skor kandidat sejajar dengan candidates, dan blok register
  // mentah yang dibaca saat scan. Ditampilkan di kartu untuk
  // perangkat belum cocok supaya bukti lapangan bisa dikirim
  // apa adanya, bukan ditebak dari screenshot.
  final List<double> candidateScores;
  final List<int> rawRegisters;
  // Byte parity/framing error saat verifikasi ketat; 0 berarti
  // setting ini bersih, bukan hasil toleransi penerima.
  final int frameErrors;
  // Status identitas scan profil terpilih; null di auto-scan /
  // simulasi (tidak ada label konfirmasi). belumTentu berarti
  // slave menjawab tapi sidik jari profil terpilih tidak cocok
  // atau tidak terbaca: tampil dengan peringatan, bukan nama
  // polos, tapi tetap bisa dibaca.
  final IdentityStatus? identity;

  const DetectedSensor({
    required this.slaveId,
    required this.settings,
    this.profile,
    this.candidates = const [],
    this.candidateScores = const [],
    this.rawRegisters = const [],
    this.frameErrors = 0,
    this.identity,
  });
  // Teks diagnostik siap salin: slave, setting, kandidat+skor,
  // register mentah desimal dan hex.
  String get diagnosticText {
    final buffer = StringBuffer(
      'Slave $slaveId · ${settings.label} · '
      '${profile?.displayName ?? 'profil belum cocok'}'
      '${identity == IdentityStatus.terkonfirmasi ? ' (terkonfirmasi)' : ''}'
      '${identity == IdentityStatus.belumTentu ? ' (menjawab — belum tentu profil ini)' : ''}',
    );
    if (candidates.isNotEmpty) {
      buffer.write('\nKandidat: ');
      for (var i = 0; i < candidates.length; i++) {
        final score = i < candidateScores.length
            ? ' skor ${candidateScores[i].toStringAsFixed(1)}'
            : '';
        buffer.write(
          '${i + 1}. ${candidates[i].displayName}$score'
          '${i + 1 < candidates.length ? ', ' : ''}',
        );
      }
    }
    if (rawRegisters.isNotEmpty) {
      buffer.write(
        '\nRegister 0-${rawRegisters.length - 1}: '
        '${rawRegisters.join(', ')}',
      );
      buffer.write(
        '\nHex: ${rawRegisters.map((r) => '0x${r.toRadixString(16).padLeft(4, '0')}').join(', ')}',
      );
    }
    return buffer.toString();
  }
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
      (existing.identity == IdentityStatus.belumTentu &&
          candidate.identity == IdentityStatus.terkonfirmasi) ||
      (existing.profile == null && candidate.profile != null) ||
      (existing.profile == null &&
          existing.candidates.isEmpty &&
          candidate.candidates.isNotEmpty) ||
      (existing.profile == null &&
          existing.rawRegisters.isEmpty &&
          candidate.rawRegisters.isNotEmpty);
  if (cleaner || betterProfile) {
    detected[index] = candidate;
    return true;
  }
  return false;
}
