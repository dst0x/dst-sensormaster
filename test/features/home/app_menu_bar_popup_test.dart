import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sensor_modbus/app/app_theme.dart';
import 'package:sensor_modbus/core/transport/serial_transport.dart';
import 'package:sensor_modbus/features/home/app_menu_bar.dart';

void main() {
  testWidgets('menu Connect popup overlay, tidak menggeser konten', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: sensorTheme(Brightness.dark),
        home: Scaffold(
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppMenuBar(
                ports: const ['/dev/ttyUSB0'],
                selectedPort: '/dev/ttyUSB0',
                onPortChanged: (_) {},
                slaveId: 8,
                onSlaveIdChanged: (_) {},
                settings: const SerialSettings(9600, 'N', 1),
                onSettingsChanged: (_) {},
                simulation: false,
                onSimulationChanged: (_) {},
                connected: false,
                onConnectToggle: () {},
                onRefreshPorts: () {},
                onExportLog: () {},
              ),
              const Text('Konten di bawah menu'),
            ],
          ),
        ),
      ),
    );

    final contentBefore = tester.getTopLeft(
      find.text('Konten di bawah menu'),
    );

    // Buka Connect: panel melayang, konten tidak bergeser.
    await tester.tap(find.text('Connect'));
    await tester.pump();
    expect(find.text('PORT SERIAL / USB'), findsOneWidget);
    expect(find.text('Simulasi'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Konten di bawah menu')),
      contentBefore,
    );

    // Klik di luar popup menutupnya.
    await tester.tapAt(const Offset(900, 700));
    await tester.pump();
    expect(find.text('PORT SERIAL / USB'), findsNothing);
    expect(
      tester.getTopLeft(find.text('Konten di bawah menu')),
      contentBefore,
    );

    // Buka lagi, Esc menutupnya.
    await tester.tap(find.text('Connect'));
    await tester.pump();
    expect(find.text('PORT SERIAL / USB'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(find.text('PORT SERIAL / USB'), findsNothing);

    // File dan Help juga popup, bisa pindah menu langsung.
    await tester.tap(find.text('File'));
    await tester.pump();
    expect(find.text('Ekspor log…'), findsOneWidget);
    await tester.tap(find.text('Help'));
    await tester.pump();
    expect(find.text('Ekspor log…'), findsNothing);
    expect(find.text('Tentang'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Konten di bawah menu')),
      contentBefore,
    );
  });
}
