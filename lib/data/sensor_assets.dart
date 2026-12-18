import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:sensor_modbus/data/models/catalog_entry.dart';
import 'package:sensor_modbus/data/models/sensor_profile.dart';

typedef SensorCatalog = ({int totalFiles, List<CatalogEntry> entries});

// Dua aset JSON hasil pendataan Drive: profil yang registernya sudah
// diekstrak, dan katalog semua entri sensor. Parsing JSON ratusan KB
// dijalankan di isolate terpisah dan hasilnya dicache, jadi startup
// dan perpindahan tab tidak mengulang pekerjaan yang sama.
class SensorAssets {
  const SensorAssets({AssetBundle? bundle}) : _bundle = bundle;

  final AssetBundle? _bundle;

  AssetBundle get _assets => _bundle ?? rootBundle;

  static Future<List<SensorProfile>>? _profilesCache;
  static Future<SensorCatalog>? _catalogCache;

  Future<List<SensorProfile>> loadExtractedProfiles() {
    return _profilesCache ??= _assets
        .loadString('assets/profil_sensor.json')
        .then((text) => compute(_parseProfiles, text));
  }

  Future<SensorCatalog> loadCatalog() {
    return _catalogCache ??= _assets
        .loadString('assets/katalog_sensor.json')
        .then((text) => compute(_parseCatalog, text));
  }
}

List<SensorProfile> _parseProfiles(String text) {
  final json = jsonDecode(text) as Map<String, dynamic>;
  return (json['profiles'] as List)
      .map((profile) => SensorProfile.fromJson(profile as Map<String, dynamic>))
      .toList(growable: false);
}

SensorCatalog _parseCatalog(String text) {
  final json = jsonDecode(text) as Map<String, dynamic>;
  return (
    totalFiles: json['totalFiles'] as int? ?? 0,
    entries: (json['entries'] as List)
        .map((entry) => CatalogEntry.fromJson(entry as Map<String, dynamic>))
        .toList(growable: false),
  );
}
