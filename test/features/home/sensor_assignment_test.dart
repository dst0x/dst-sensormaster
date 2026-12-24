import 'package:flutter_test/flutter_test.dart';
import 'package:sensor_modbus/app/sensor_assignments.dart';
import 'package:sensor_modbus/core/modbus/register_codec.dart';
import 'package:sensor_modbus/data/models/sensor_profile.dart';
import 'package:sensor_modbus/features/home/scan_matching.dart';

void main() {
  test('pilihan profil tersimpan dan terbaca lagi', () {
    const saved = {'7@9600': 'bgt-w87xm1', '1@4800': 'cwt-sws'};
    expect(SensorAssignments.decode(SensorAssignments.encode(saved)), saved);
    expect(SensorAssignments.decode('rusak\n=x\n3@9600='), isEmpty);
  });

  test('profil yang diingat ditolak bila nilainya tidak wajar', () {
    const humidity = SensorParameter(
      'Humidity',
      0,
      RegisterType.uint16,
      scale: 0.1,
      unit: '%RH',
    );
    expect(fitsProfile(humidity, [700]), isTrue);
    expect(fitsProfile(humidity, [0x7FFF]), isTrue);
    expect(fitsProfile(humidity, [10130]), isFalse);
    expect(fitsProfile(humidity, const []), isFalse);
  });
}
