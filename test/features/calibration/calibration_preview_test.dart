import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sensor_modbus/app/app_theme.dart';
import 'package:sensor_modbus/data/builtin/builtin_profiles.dart';
import 'package:sensor_modbus/features/calibration/calibration_page.dart';

void main() {
  testWidgets('preview kalibrasi desktop gelap', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: sensorTheme(Brightness.dark),
        home: Scaffold(
          body: CalibrationPage(
            profiles: builtinProfiles,
            profile: builtinProfiles.first,
            category: builtinProfiles.first.category,
            type: 'Soil moisture/EC',
            onProfileChanged: (_) {},
            connected: true,
            onReadField: (_) async => [0],
            onWriteField: (_, _) async {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Profil sensor'), findsOneWidget);
    expect(find.textContaining('Kurva tanah MEC10'), findsOneWidget);
    await expectLater(
      find.byType(CalibrationPage),
      matchesGoldenFile('preview-kalibrasi.png'),
    );
  });
}
