import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sensor_modbus/data/builtin/builtin_profiles.dart';
import 'package:sensor_modbus/data/models/sensor_profile.dart';

void main() {
  test('profil bawaan lengkap', () {
    final profileIds = builtinProfiles.map((profile) => profile.id).toSet();
    expect(
      profileIds,
      containsAll([
        'soil-mec10',
        'hpt607',
        'l703',
        'dph790',
        'dec790',
        'mlss321',
        'ws601ss2',
        'digigas-co',
        'sen66',
      ]),
    );
    final sen66 = builtinProfiles.firstWhere(
      (profile) => profile.id == 'sen66',
    );
    expect(sen66.verify, VerifyStatus.belum);
  });
  test('aset profil ekstraksi semua sensor valid', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final raw = await rootBundle.loadString('assets/profil_sensor.json');
    final json = jsonDecode(raw) as Map<String, dynamic>;
    final profiles = (json['profiles'] as List)
        .map(
          (profile) => SensorProfile.fromJson(profile as Map<String, dynamic>),
        )
        .toList();
    expect(profiles.length, greaterThanOrEqualTo(160));
    expect(profiles.every((profile) => profile.parameters.isNotEmpty), isTrue);
    expect(
      profiles.map((profile) => profile.id).toSet().length,
      profiles.length,
    );
  });
}
