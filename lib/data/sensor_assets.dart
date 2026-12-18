import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:sensor_modbus/data/models/catalog_entry.dart';
import 'package:sensor_modbus/data/models/sensor_profile.dart';

typedef SensorCatalog = ({int totalFiles, List<CatalogEntry> entries});

// Dua aset JSON hasil pendataan Drive: profil yang registernya sudah
// diekstrak, dan katalog semua entri sensor.
class SensorAssets {
  const SensorAssets({AssetBundle? bundle}) : _bundle = bundle;

  final AssetBundle? _bundle;

  AssetBundle get _assets => _bundle ?? rootBundle;

  Future<List<SensorProfile>> loadExtractedProfiles() async {
    final text = await _assets.loadString('assets/profil_sensor.json');
    final json = jsonDecode(text) as Map<String, dynamic>;
    return (json['profiles'] as List)
        .map(
          (profile) => SensorProfile.fromJson(profile as Map<String, dynamic>),
        )
        .toList();
  }

  Future<SensorCatalog> loadCatalog() async {
    final text = await _assets.loadString('assets/katalog_sensor.json');
    final json = jsonDecode(text) as Map<String, dynamic>;
    return (
      totalFiles: json['totalFiles'] as int? ?? 0,
      entries: (json['entries'] as List)
          .map((entry) => CatalogEntry.fromJson(entry as Map<String, dynamic>))
          .toList(),
    );
  }
}
