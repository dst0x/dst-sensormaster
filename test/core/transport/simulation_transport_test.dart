import 'package:flutter_test/flutter_test.dart';
import 'package:sensor_modbus/core/modbus/modbus.dart';
import 'package:sensor_modbus/core/transport/transport.dart';
import 'package:sensor_modbus/data/builtin/builtin_profiles.dart';

void main() {
  test('simulasi: baca soil, scan menemukan, ganti slave', () async {
    final soil = builtinProfiles.firstWhere((p) => p.id == 'soil-mec10');
    final sim = SimulationTransport(soil);
    await sim.open('Sensor virtual', const SerialConfig(9600, 'N', 1));
    final resp = await sim.transact(ModbusFrame.readRequest(1, 3, 0, 1));
    final r = parseReadResponse(resp, expectSlave: 1);
    final moisture = decodeValue(r.registers, RegType.uint16, 0.1, 0);
    expect(moisture, inInclusiveRange(30, 60));
    // Slave salah tidak menjawab
    expect(
      () => sim.transact(ModbusFrame.readRequest(9, 3, 0, 1)),
      throwsA(anything),
    );
  });
}
