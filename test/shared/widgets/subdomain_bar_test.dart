import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sensor_modbus/app/app_theme.dart';
import 'package:sensor_modbus/data/builtin/builtin_profiles.dart';
import 'package:sensor_modbus/shared/widgets/subdomain_bar.dart';

void main() {
  testWidgets('bar subdomain kategori dan tipe satu baris', (tester) async {
    tester.view.physicalSize = const Size(1400, 300);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    String? pickedCategory;
    String? pickedType;
    await tester.pumpWidget(
      MaterialApp(
        theme: sensorTheme(Brightness.dark),
        home: Scaffold(
          body: SubdomainBar(
            profiles: builtinProfiles,
            category: 'Tanah',
            type: 'Soil moisture/EC',
            onCategoryChanged: (value) => pickedCategory = value,
            onTypeChanged: (value) => pickedType = value,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Tanah › Soil moisture/EC'), findsOneWidget);
    expect(find.text('Cuaca'), findsOneWidget);
    await tester.tap(find.text('Cuaca'));
    expect(pickedCategory, 'Cuaca');
    await tester.tap(find.text('Soil moisture/EC').last);
    expect(pickedType, 'Soil moisture/EC');
  });
}
