import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sensor_modbus/app/app_theme.dart';
import 'package:sensor_modbus/core/modbus/register_codec.dart';
import 'package:sensor_modbus/data/models/sensor_profile.dart';
import 'package:sensor_modbus/features/home/parameter_grid.dart';

void main() {
  const profile = SensorProfile(
    id: 'soil',
    name: 'Soil 3-in-1',
    category: 'Tanah',
    parameters: [
      SensorParameter(
        'Moisture',
        0,
        RegisterType.uint16,
        scale: 0.1,
        unit: '%',
        decimals: 1,
      ),
      SensorParameter('EC', 1, RegisterType.uint16, unit: 'µS/cm', decimals: 0),
      SensorParameter(
        'Suhu',
        2,
        RegisterType.int16,
        scale: 0.1,
        unit: '°C',
        decimals: 1,
      ),
    ],
  );

  testWidgets('grid instrumen padat tampil di mode gelap dan terang', (
    tester,
  ) async {
    final readings = ValueNotifier<Map<String, double>>({
      'Moisture': 34.2,
      'EC': 1240,
      'Suhu': 27.8,
    });
    addTearDown(readings.dispose);

    for (final brightness in Brightness.values) {
      await tester.pumpWidget(
        MaterialApp(
          theme: sensorTheme(brightness),
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(12),
              child: ParameterGrid(
                profile: profile,
                readings: readings,
                connected: true,
                slaveId: 1,
                settingsLabel: '9600 8N1',
                onConfigure: () {},
              ),
            ),
          ),
        ),
      );
      expect(find.text('Soil 3-in-1'), findsOneWidget);
      expect(find.text('Terhubung'), findsWidgets);
      expect(find.text('34.2'), findsOneWidget);
      expect(find.text('REG 0x0000 · ×0.1'), findsOneWidget);
      expect(find.text('0x0000–0x0002'), findsOneWidget);
      expect(find.text('Ubah'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }

    // Nilai polling baru masuk tanpa membangun ulang halaman lain.
    readings.value = {'Moisture': 35.0, 'EC': 1250, 'Suhu': 28.0};
    await tester.pump();
    expect(find.text('35.0'), findsOneWidget);
  });
}
