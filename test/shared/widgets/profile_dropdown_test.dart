import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sensor_modbus/app/app_theme.dart';
import 'package:sensor_modbus/data/models/sensor_profile.dart';
import 'package:sensor_modbus/data/sensor_hierarchy.dart';
import 'package:sensor_modbus/shared/widgets/profile_dropdown.dart';

SensorProfile _profile(String id, String name, String category) =>
    SensorProfile(id: id, name: name, category: category, parameters: const []);

final _profiles = [
  _profile('mec10', 'Soil 6-in-1 MEC10', 'Tanah'),
  _profile('rk110-01', 'RIKA RK110-01 Wind Speed', 'Cuaca'),
  _profile('rk110-02', 'RIKA RK110-02 Wind Direction', 'Cuaca'),
  _profile('rk330-01', 'RIKA RK330-01 Temperature Humidity', 'Cuaca'),
  _profile('cwt-swd-a', 'CWT-SWD-A Wind Direction', 'Cuaca'),
  _profile('cwt-sws', 'CWT-SWS Wind Speed', 'Cuaca'),
  _profile('cwt-th02s', 'CWT-TH02S Temperature Humidity', 'Cuaca'),
  _profile('dnb105', 'DNB105.2 Rain Gauge', 'Cuaca'),
];

void main() {
  test('seri diturunkan dari awalan nama tampilan', () {
    expect(profileSeriesOf('RK110-01'), 'Seri RK');
    expect(profileSeriesOf('CWT-SWD-A'), 'Seri CWT');
    expect(profileSeriesOf('Desun pH'), 'Seri Desun');
    expect(profileSeriesOf('L703'), 'Lainnya');
  });

  test('kelompok kecil masuk Lainnya dan Lainnya terakhir', () {
    final groups = groupProfilesBySeries(_profiles);
    expect(groups.map((g) => g.title), ['Seri CWT', 'Seri RK', 'Lainnya']);
    expect(groups.first.profiles.length, 3);
    expect(
      groups.last.profiles.map((p) => p.displayName),
      containsAll(['MEC10', 'DNB105.2']),
    );
  });

  test('pencarian cocok ke nama tampilan, nama penuh, dan kategori', () {
    final mec10 = _profiles.first;
    expect(profileMatchesQuery(mec10, 'mec'), isTrue);
    expect(profileMatchesQuery(mec10, 'soil'), isTrue);
    expect(profileMatchesQuery(mec10, 'tanah'), isTrue);
    expect(profileMatchesQuery(mec10, 'rk110'), isFalse);
    expect(profileMatchesQuery(_profiles[1], 'rk110 wind'), isTrue);
  });

  Future<void> pumpDropdown(
    WidgetTester tester, {
    required SensorProfile selected,
    void Function(SensorProfile)? onChanged,
    Brightness brightness = Brightness.dark,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: sensorTheme(brightness),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: ProfileDropdown(
              profiles: _profiles,
              selected: selected,
              label: 'Profil sensor',
              onChanged: onChanged ?? (_) {},
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('ketik menyaring, kelompok kosong hilang, pilih jalan', (
    tester,
  ) async {
    SensorProfile? chosen;
    await pumpDropdown(
      tester,
      selected: _profiles[1],
      onChanged: (profile) => chosen = profile,
    );
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    expect(find.text('SERI RK'), findsOneWidget);
    expect(find.text('Terpilih'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'cwt');
    await tester.pumpAndSettle();
    expect(find.text('SERI CWT'), findsOneWidget);
    expect(find.text('SERI RK'), findsNothing);
    expect(find.text('CWT-SWS'), findsOneWidget);

    await tester.tap(find.text('CWT-SWS'));
    await tester.pumpAndSettle();
    expect(chosen?.id, 'cwt-sws');
    expect(find.text('SERI CWT'), findsNothing);
  });

  testWidgets('kata kunci tanpa hasil menampilkan pesan kosong', (
    tester,
  ) async {
    await pumpDropdown(tester, selected: _profiles.first);
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'tidakada');
    await tester.pumpAndSettle();
    expect(
      find.text('Profil tidak ditemukan. Coba kata kunci lain.'),
      findsOneWidget,
    );
  });

  testWidgets('preview dropdown terbuka gelap', (tester) async {
    tester.view.physicalSize = const Size(420, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpDropdown(tester, selected: _profiles[4]);
    // Buka lewat chevron: tanpa fokus, jadi tanpa highlight seleksi.
    await tester.tap(find.byType(InkWell).first);
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(ProfileDropdown),
      matchesGoldenFile('preview-dropdown-profil.png'),
    );
  });

  testWidgets('preview dropdown terbuka terang', (tester) async {
    tester.view.physicalSize = const Size(420, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpDropdown(
      tester,
      selected: _profiles[4],
      brightness: Brightness.light,
    );
    // Buka lewat chevron: tanpa fokus, jadi tanpa highlight seleksi.
    await tester.tap(find.byType(InkWell).first);
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(ProfileDropdown),
      matchesGoldenFile('preview-dropdown-profil-terang.png'),
    );
  });
}
