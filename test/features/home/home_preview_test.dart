import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sensor_modbus/app/app_theme.dart';
import 'package:sensor_modbus/features/home/home_page.dart';

void main() {
  testWidgets('preview desktop subdomain bawah navbar', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: sensorTheme(Brightness.dark),
        home: HomePage(themeMode: ThemeMode.dark, onThemeChanged: (_) {}),
      ),
    );
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(find.text('Baca Sensor'), findsWidgets);
    expect(find.text('Tanah › Soil moisture/EC'), findsOneWidget);
    await expectLater(
      find.byType(HomePage),
      matchesGoldenFile('preview-subdomain-navbar.png'),
    );
  });
}
