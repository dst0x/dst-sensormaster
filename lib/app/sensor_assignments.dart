import 'dart:io';

import 'package:flutter/services.dart';

// Profil yang dipilih pengguna untuk perangkat hasil scan. Modbus
// tidak punya register identitas dan banyak sensor beralamat sama,
// jadi pilihan pengguna diingat per slave+baud dan dipakai lagi di
// scan berikutnya. Format satu baris: slave@baud=idProfil.
class SensorAssignments {
  static const _channel = MethodChannel('sensor_modbus/settings');

  static File? _desktopFile() {
    final env = Platform.environment;
    final base = Platform.isWindows
        ? env['APPDATA']
        : (env['XDG_CONFIG_HOME'] ??
              (env['HOME'] == null ? null : '${env['HOME']}/.config'));
    if (base == null) return null;
    return File('$base/dst-sensormaster/sensors.txt');
  }

  static Map<String, String> decode(String? saved) {
    final result = <String, String>{};
    if (saved == null) return result;
    for (final line in saved.split('\n')) {
      final separator = line.indexOf('=');
      if (separator <= 0 || separator == line.length - 1) continue;
      result[line.substring(0, separator)] = line.substring(separator + 1);
    }
    return result;
  }

  static String encode(Map<String, String> assignments) => assignments.entries
      .map((entry) => '${entry.key}=${entry.value}')
      .join('\n');

  static Future<Map<String, String>> load() async {
    try {
      String? saved;
      if (Platform.isAndroid) {
        saved = await _channel.invokeMethod<String>('getAssignments');
      } else {
        final file = _desktopFile();
        if (file != null && await file.exists()) {
          saved = await file.readAsString();
        }
      }
      return decode(saved);
    } catch (_) {
      return {};
    }
  }

  static Future<void> save(Map<String, String> assignments) async {
    try {
      final value = encode(assignments);
      if (Platform.isAndroid) {
        await _channel.invokeMethod('setAssignments', {'assignments': value});
      } else {
        final file = _desktopFile();
        if (file == null) return;
        await file.parent.create(recursive: true);
        await file.writeAsString(value);
      }
    } catch (_) {
      // Gagal menyimpan tidak boleh mengganggu pembacaan sensor.
    }
  }
}
