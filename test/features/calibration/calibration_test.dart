import 'package:flutter_test/flutter_test.dart';
import 'package:sensor_modbus/data/models/calibration.dart';
import 'package:sensor_modbus/data/models/sensor_profile.dart';
import 'package:sensor_modbus/data/sensor_hierarchy.dart';

SensorProfile profile(String id, String name, String category) =>
    SensorProfile(id: id, name: name, category: category, parameters: const []);

void main() {
  test('hanya register terverifikasi yang bisa ditulis', () {
    final rika = calibrationFieldsFor(
      profile('rika-rk500-07', 'Rika RK500-07 Turbidity', 'Kualitas Air'),
    ).single;
    expect(rika.address, 0x0050);
    expect(rika.writable, isTrue);
    final evaporation = calibrationFieldsFor(
      profile('water-surface-evaporation-sensor', 'Evaporation', 'Cuaca'),
    ).single;
    expect(evaporation.address, 0x0202);
    expect(evaporation.writable, isTrue);
    for (final id in ['desun-orp', 'desun-do-modbus', 'desun-ph-modbus8']) {
      final field = calibrationFieldsFor(profile(id, id, 'Kualitas Air'))
          .single;
      expect(field.readable, isTrue);
      expect(field.writable, isFalse);
    }
    for (final field in calibrationFieldsFor(
      profile('soil-mec10', 'Soil MEC10', 'Tanah'),
    )) {
      expect(field.address, isNull);
      expect(field.writable, isFalse);
    }
  });

  test('kurva tanah dan dua titik lokal', () {
    final soil = soilVwc(30);
    expect(soil.segment, 2);
    expect(soil.vwc, closeTo(45.09, 0.01));
    const twoPoint = TwoPointCalibration(0, 4, 1000, 7);
    expect(twoPoint.factor, closeTo(0.003, 1e-9));
    expect(twoPoint.deviation, closeTo(4, 1e-9));
    expect(twoPoint.corrected(500), closeTo(5.5, 1e-9));
  });

  test('hierarki kategori tipe profil', () {
    final profiles = [
      profile('a', 'Soil MEC10', 'Tanah'),
      profile('b', 'NPK Sensor', 'Tanah'),
      profile('c', 'Weather Station', 'Cuaca'),
    ];
    expect(categoriesOf(profiles), ['Cuaca', 'Tanah']);
    expect(typesOf(profiles, 'Tanah'), contains('Soil moisture/EC'));
    expect(profilesIn(profiles, 'Tanah', 'NPK tanah').single.id, 'b');
  });
}
