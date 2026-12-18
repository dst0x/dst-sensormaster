import 'dart:io';

import 'package:flutter/services.dart';

// Parameter panel kanan yang dipilih pengguna, disimpan per profil
// supaya tidak perlu dicentang ulang tiap aplikasi dibuka. Format
// satu baris per profil: idProfil=nama1|nama2. Android memakai
// SharedPreferences lewat MainActivity, desktop file konfigurasi.
class ParameterSettings {
  static const _channel = MethodChannel('sensor_modbus/settings');

  static File? _desktopFile() {
    final env = Platform.environment;
    final base = Platform.isWindows
        ? env['APPDATA']
        : (env['XDG_CONFIG_HOME'] ??
              (env['HOME'] == null ? null : '${env['HOME']}/.config'));
    if (base == null) return null;
    return File('$base/dst-sensormaster/parameters.txt');
  }

  static Map<String, Set<String>> decode(String? saved) {
    final result = <String, Set<String>>{};
    if (saved == null) return result;
    for (final line in saved.split('\n')) {
      final separator = line.indexOf('=');
      if (separator <= 0) continue;
      final names = line
          .substring(separator + 1)
          .split('|')
          .where((name) => name.isNotEmpty)
          .toSet();
      result[line.substring(0, separator)] = names;
    }
    return result;
  }

  static String encode(Map<String, Set<String>> selections) {
    return selections.entries
        .map((entry) => '${entry.key}=${entry.value.join('|')}')
        .join('\n');
  }

  static Future<Map<String, Set<String>>> load() async {
    try {
      String? saved;
      if (Platform.isAndroid) {
        saved = await _channel.invokeMethod<String>('getParameters');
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

  static Future<void> save(Map<String, Set<String>> selections) async {
    try {
      final value = encode(selections);
      if (Platform.isAndroid) {
        await _channel.invokeMethod('setParameters', {'parameters': value});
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
