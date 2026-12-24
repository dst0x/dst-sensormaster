import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sensor_modbus/app/app_theme.dart';
import 'package:sensor_modbus/core/transport/serial_transport.dart';
import 'package:sensor_modbus/data/models/sensor_profile.dart';
import 'package:sensor_modbus/features/home/detected_sensor.dart';
import 'package:sensor_modbus/features/home/detected_sensors_card.dart';
import 'package:sensor_modbus/features/home/scan_matching.dart';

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
  });

  testWidgets('belum cocok menampilkan kandidat skor dan register', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: sensorTheme(Brightness.dark),
        home: Scaffold(
          body: DetectedSensorsCard(
            scanning: true,
            scanProgress: 'Memindai otomatis 9600 8N1, slave 11 …',
            hasScanned: false,
            detected: const [
              DetectedSensor(
                slaveId: 7,
                settings: SerialSettings(9600, 'N', 1),
                candidates: [
                  SensorProfile(
                    id: 'soil-mec10',
                    name: 'Soil MEC10',
                    sku: 'MEC10',
                    parameters: [],
                  ),
                ],
                candidateScores: [6.5],
                rawRegisters: [2996, 3500, 500, 250, 350, 1500, 0, 0],
              ),
            ],
            onRescan: () {},
            onCancelScan: () {},
            onRead: (_) {},
          ),
        ),
      ),
    );
    expect(find.textContaining('Kandidat: 1. MEC10 skor 6.5'), findsOneWidget);
    expect(find.textContaining('Register 0-7: 2996, 3500'), findsOneWidget);
    expect(find.byTooltip('Salin diagnostik'), findsOneWidget);
  });

  testWidgets('menjawab belum tentu profil ini tampil peringatan', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: sensorTheme(Brightness.dark),
        home: Scaffold(
          body: DetectedSensorsCard(
            scanning: false,
            scanProgress: '',
            hasScanned: true,
            detected: const [
              DetectedSensor(
                slaveId: 7,
                settings: SerialSettings(9600, 'N', 1),
                profile: SensorProfile(
                  id: 'bgt-w87xm1',
                  name: 'BGT-W87XM1',
                  parameters: [],
                ),
                identity: IdentityStatus.belumTentu,
              ),
            ],
            onRescan: () {},
            onCancelScan: () {},
            onRead: (_) {},
          ),
        ),
      ),
    );
    expect(
      find.textContaining('Menjawab — belum tentu profil ini'),
      findsOneWidget,
    );
    expect(find.text('Baca'), findsOneWidget);
  });
}
