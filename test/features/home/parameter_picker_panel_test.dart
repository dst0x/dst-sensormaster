import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sensor_modbus/app/app_theme.dart';
import 'package:sensor_modbus/app/parameter_settings.dart';
import 'package:sensor_modbus/core/modbus/register_codec.dart';
import 'package:sensor_modbus/data/models/sensor_profile.dart';
import 'package:sensor_modbus/features/home/parameter_picker_panel.dart';

void main() {
  const profile = SensorProfile(
    id: 'soil-6in1',
    name: 'Soil 6-in-1',
    category: 'Tanah',
    parameters: [
      SensorParameter('Suhu tanah', 0, RegisterType.int16, unit: '°C'),
      SensorParameter('VWC', 1, RegisterType.uint16, unit: '%'),
      SensorParameter(
        'Salinitas',
        3,
        RegisterType.uint16,
        unit: 'mg/L',
        optional: true,
      ),
    ],
  );

  testWidgets('panel kanan mencentang parameter termasuk opsional', (
    tester,
  ) async {
    final readings = ValueNotifier<Map<String, double>>({'Suhu tanah': 29.96});
    addTearDown(readings.dispose);
    final toggled = <(String, bool)>[];

    await tester.pumpWidget(
      MaterialApp(
        theme: sensorTheme(Brightness.dark),
        home: Scaffold(
          body: ParameterPickerPanel(
            profile: profile,
            readings: readings,
            selected: const {'Suhu tanah'},
            onToggle: (name, shown) => toggled.add((name, shown)),
          ),
        ),
      ),
    );

    expect(find.text('Parameter ditampilkan'), findsOneWidget);
    expect(find.text('29.96 °C'), findsOneWidget);
    expect(find.text('Salinitas · opsional'), findsOneWidget);

    await tester.tap(find.text('Salinitas · opsional'));
    expect(toggled, [('Salinitas', true)]);
  });

  test('pilihan parameter tersimpan per profil', () {
    final encoded = ParameterSettings.encode({
      'soil-6in1': {'Suhu tanah', 'Salinitas'},
      'ph': {'pH'},
    });
    final decoded = ParameterSettings.decode(encoded);
    expect(decoded['soil-6in1'], {'Suhu tanah', 'Salinitas'});
    expect(decoded['ph'], {'pH'});
    expect(ParameterSettings.decode(null), isEmpty);
  });
}
