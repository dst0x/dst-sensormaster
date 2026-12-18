import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:sensor_modbus/data/models/catalog_entry.dart';
import 'package:sensor_modbus/data/models/sensor_profile.dart';

/// Hasil muat katalog sensor dari aset.
typedef CatalogData = ({int totalFiles, List<CatalogEntry> entries});

/// Memuat profil hasil ekstraksi dan katalog sensor dari aset JSON.
///
/// Aset dihasilkan dari datasheet di Google Drive Dani:
/// `assets/profil_sensor.json` (profil siap baca) dan
/// `assets/katalog_sensor.json` (seluruh entri katalog).
class SensorRepository {
  /// Buat repository; [bundle] bisa diganti untuk pengujian.
  const SensorRepository({AssetBundle? bundle}) : _bundle = bundle;

  final AssetBundle? _bundle;

  AssetBundle get _assets => _bundle ?? rootBundle;

  /// Muat profil siap baca hasil ekstraksi datasheet.
  Future<List<SensorProfile>> loadExtractedProfiles() async {
    final raw = await _assets.loadString('assets/profil_sensor.json');
    final json = jsonDecode(raw) as Map<String, dynamic>;
    return (json['profiles'] as List)
        .map((e) => SensorProfile.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// Muat katalog lengkap sensor.
  Future<CatalogData> loadCatalog() async {
    final raw = await _assets.loadString('assets/katalog_sensor.json');
    final json = jsonDecode(raw) as Map<String, dynamic>;
    return (
      totalFiles: json['totalFiles'] as int? ?? 0,
      entries: (json['entries'] as List)
          .map((e) => CatalogEntry.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}
