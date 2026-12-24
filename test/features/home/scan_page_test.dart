import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sensor_modbus/app/app_theme.dart';
import 'package:sensor_modbus/features/home/scan_page.dart';

void main() {
  testWidgets('auto-scan semua sensor tanpa profil terpilih', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: sensorTheme(Brightness.dark),
        home: Scaffold(
          body: ScanPage(
            simulationNote: null,
            scanning: false,
            scanProgress: '',
            scanMessages: const [],
            onStartScan: () {},
            onCancelScan: () {},
            connectionCard: const SizedBox.shrink(),
          ),
        ),
      ),
    );
    expect(find.text('Auto-scan semua sensor'), findsOneWidget);
    expect(find.textContaining('Tidak terpaku profil'), findsOneWidget);
    expect(find.text('Mulai scan'), findsOneWidget);
  });
}
