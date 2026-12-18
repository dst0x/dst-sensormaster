import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sensor_modbus/app/app_theme.dart';
import 'package:sensor_modbus/core/transport/serial_transport.dart';
import 'package:sensor_modbus/data/models/sensor_profile.dart';
import 'package:sensor_modbus/features/config/config_form.dart';

void main() {
  const soil = SensorProfile(
    id: 'soil',
    name: 'Soil 6-in-1',
    category: 'Tanah',
    parameters: [],
  );
  const weather = SensorProfile(
    id: 'bgt',
    name: 'BGT Weather Station',
    category: 'Cuaca',
    parameters: [],
  );

  testWidgets('panel konfigurasi ringkas menulis dan mengikuti profil', (
    tester,
  ) async {
    final writes = <(String, int)>[];
    Widget panel(SensorProfile profile, int slaveId) => MaterialApp(
      theme: sensorTheme(Brightness.dark),
      home: Scaffold(
        body: SingleChildScrollView(
          child: SizedBox(
            width: 460,
            child: ConfigCard(
              profile: profile,
              slaveId: slaveId,
              currentSettings: const SerialSettings(9600, 'N', 1),
              onWrite: (label, value) => writes.add((label, value)),
              compact: true,
            ),
          ),
        ),
      ),
    );

    await tester.pumpWidget(panel(soil, 7));
    expect(find.text('Konfigurasi'), findsOneWidget);
    expect(find.text('7'), findsOneWidget);
    await tester.tap(find.text('Tulis Slave Address'));
    expect(writes, [('Slave Address', 7)]);

    // Sensor terdeteksi lain dipilih: nilai awal ikut slave barunya.
    await tester.pumpWidget(panel(weather, 8));
    expect(find.text('8'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
