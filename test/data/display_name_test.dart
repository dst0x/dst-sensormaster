import 'package:flutter_test/flutter_test.dart';
import 'package:sensor_modbus/data/builtin/builtin_profiles.dart';
import 'package:sensor_modbus/data/models/sensor_profile.dart';

void main() {
  test('nama tampilan cukup tipe singkat', () {
    expect(builtinProfiles.first.displayName, 'MEC10');
    expect(
      shortSensorName('RIKA RK330-01 Temperature/Humidity/Pressure Sensor'),
      'RK330-01',
    );
    expect(
      shortSensorName('BGT BGT-W87XM1 Compact Weather Station'),
      'BGT-W87XM1',
    );
    expect(shortSensorName('Daruifuno DPH790 pH + Suhu'), 'DPH790');
    expect(shortSensorName('CWT-SWD-A Wind Direction Sensor'), 'CWT-SWD-A');
  });
}
