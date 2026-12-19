import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sensor_modbus/app/app_theme.dart';
import 'package:sensor_modbus/features/home/home_page.dart';

void main() {
  testWidgets('ikon tema langsung toggle tanpa menu pilihan', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    ThemeMode? changedTo;
    await tester.pumpWidget(
      MaterialApp(
        theme: sensorTheme(Brightness.dark),
        home: HomePage(
          themeMode: ThemeMode.dark,
          onThemeChanged: (mode) => changedTo = mode,
        ),
      ),
    );
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }

    expect(find.byIcon(Icons.dark_mode_outlined), findsOneWidget);
    await tester.tap(find.byTooltip('Mode terang'));
    await tester.pump();

    expect(changedTo, ThemeMode.light);
    expect(find.text('Terang'), findsNothing);
    expect(find.text('Gelap'), findsNothing);
    expect(find.text('Sistem'), findsNothing);
  });
}
