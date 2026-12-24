import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sensor_modbus/app/app_theme.dart';
import 'package:sensor_modbus/core/transport/serial_transport.dart';
import 'package:sensor_modbus/features/home/detected_sensor.dart';
import 'package:sensor_modbus/features/home/detected_sensors_card.dart';

void main() {
  testWidgets('temuan tampil progresif saat scan masih berjalan', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: sensorTheme(Brightness.dark),
        home: Scaffold(
          body: DetectedSensorsCard(
            scanning: true,
            scanProgress: 'Memindai otomatis 9600 8N1, slave 40 …',
            hasScanned: false,
            detected: const [
              DetectedSensor(
                slaveId: 7,
                settings: SerialSettings(9600, 'N', 1),
                profile: null,
              ),
            ],
            onRescan: () {},
            onCancelScan: () {},
            onRead: (_) {},
            onPickProfile: (_) {},
          ),
        ),
      ),
    );
    // Progres dan temuan terverifikasi tampil bersamaan, tanpa
    // menunggu Berhenti.
    expect(find.textContaining('Memindai otomatis'), findsOneWidget);
    expect(find.text('Sensor terdeteksi (1)'), findsOneWidget);
    expect(find.textContaining('Slave 7'), findsOneWidget);
    expect(find.text('Baca'), findsOneWidget);
    expect(find.text('Berhenti'), findsOneWidget);
    expect(find.byTooltip('Pilih profil'), findsOneWidget);
  });
}
