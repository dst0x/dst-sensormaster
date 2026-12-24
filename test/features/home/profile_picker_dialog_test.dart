import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sensor_modbus/app/app_theme.dart';
import 'package:sensor_modbus/data/builtin/builtin_profiles.dart';
import 'package:sensor_modbus/data/models/sensor_profile.dart';
import 'package:sensor_modbus/features/home/profile_picker_dialog.dart';

void main() {
  testWidgets('cari lalu pilih profil untuk perangkat scan', (tester) async {
    SensorProfile? picked;
    final target = builtinProfiles.last;
    await tester.pumpWidget(
      MaterialApp(
        theme: sensorTheme(Brightness.dark),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              picked = await showDialog<SensorProfile>(
                context: context,
                builder: (_) => ProfilePickerDialog(
                  profiles: builtinProfiles,
                  title: 'Sensor di slave 7',
                ),
              );
            },
            child: const Text('buka'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('buka'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), target.name);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ListTile).first);
    await tester.pumpAndSettle();
    expect(picked?.id, target.id);
  });
}
