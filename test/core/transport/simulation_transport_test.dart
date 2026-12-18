import 'package:flutter_test/flutter_test.dart';
import 'package:sensor_modbus/core/modbus/modbus_frame.dart';
import 'package:sensor_modbus/core/modbus/register_codec.dart';
import 'package:sensor_modbus/core/transport/serial_transport.dart';
import 'package:sensor_modbus/core/transport/simulation_transport.dart';
import 'package:sensor_modbus/data/builtin/builtin_profiles.dart';

void main() {
  test('sensor virtual menjawab slave-nya, diam untuk slave lain', () async {
    final soil = builtinProfiles.firstWhere(
      (profile) => profile.id == 'soil-mec10',
    );
    final virtualSensor = SimulationTransport(soil);
    await virtualSensor.open(
      'Sensor virtual',
      const SerialSettings(9600, 'N', 1),
    );

    final response = await virtualSensor.transact(
      ModbusFrame.readRegisters(1, 3, 0, 1),
    );
    final parsed = parseRegisterResponse(response, expectedSlaveId: 1);
    final moisture = decodeRegister(
      parsed.registers,
      RegisterType.uint16,
      0.1,
      0,
    );
    expect(moisture, inInclusiveRange(30, 60));

    expect(
      () => virtualSensor.transact(ModbusFrame.readRegisters(9, 3, 0, 1)),
      throwsA(anything),
    );
  });
}
