import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sensor_modbus/app/app_theme.dart';
import 'package:sensor_modbus/features/home/home_page.dart';

void main() {
  testWidgets('mematikan simulasi tidak menghubungkan port atau scan sendiri', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: sensorTheme(Brightness.dark),
        home: HomePage(themeMode: ThemeMode.dark, onThemeChanged: (_) {}),
      ),
    );
    // Scan simulasi awal saat aplikasi dibuka dibiarkan selesai.
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }

    // Menu bar File · Connect · Help di atas navbar, kartu di
    // Baca Sensor hanya Profil (desain terbaru 24 Des 2026).
    expect(find.text('File'), findsOneWidget);
    expect(find.text('Connect'), findsOneWidget);
    expect(find.text('Help'), findsOneWidget);
    expect(find.text('Profil'), findsOneWidget);
    expect(find.text('Koneksi'), findsNothing);
    // Toggle Simulasi hanya di menu Connect.
    await tester.tap(find.text('Connect'));
    await tester.pump();
    expect(find.text('PORT SERIAL / USB'), findsOneWidget);
    final toggle = find.byType(Switch).first;
    expect(tester.widget<Switch>(toggle).value, isTrue);
    await tester.tap(toggle);
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }

    expect(tester.widget<Switch>(find.byType(Switch).first).value, isFalse);
    expect(
      find.textContaining('Simulasi dimatikan. Port belum terhubung'),
      findsOneWidget,
    );
    // Tombol manual siap, dan tidak ada scan yang berjalan sendiri.
    expect(find.text('Hubungkan'), findsWidgets);
    expect(find.textContaining('Memindai otomatis'), findsNothing);
    expect(find.textContaining('Terhubung ke'), findsNothing);
    // Konfigurasi tidak diduplikasi di Baca Sensor...
    expect(find.textContaining('Slave Address baru'), findsNothing);
    // ...tapi lengkap di menu Konfigurasi. Popup Connect
    // ditutup dulu (klik Connect lagi), baru pindah menu.
    await tester.tap(find.text('Connect'));
    await tester.pump();
    expect(find.text('PORT SERIAL / USB'), findsNothing);
    await tester.tap(find.text('Konfigurasi').first);
    await tester.pump();
    expect(find.textContaining('Slave Address baru'), findsOneWidget);
  });
}
