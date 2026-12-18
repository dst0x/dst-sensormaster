import 'package:sensor_modbus/core/transport/serial_transport.dart';
import 'package:sensor_modbus/data/models/sensor_profile.dart';

// Satu perangkat yang menjawab saat auto-scan. profile bisa null kalau
// tidak ada profil yang cocok dengan setting-nya; pengguna tetap bisa
// membacanya setelah memilih profil manual.
class DetectedSensor {
  final int slaveId;
  final SerialSettings settings;
  final SensorProfile? profile;

  const DetectedSensor({
    required this.slaveId,
    required this.settings,
    this.profile,
  });
}
