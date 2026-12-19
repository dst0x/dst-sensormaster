import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

// Pilihan tema disimpan supaya tidak kembali ke gelap tiap aplikasi
// dibuka. Android memakai SharedPreferences lewat MainActivity,
// desktop menulis file kecil di folder konfigurasi pengguna.
class ThemeSettings {
  static const _channel = MethodChannel('sensor_modbus/settings');

  static File? _desktopFile() {
    final env = Platform.environment;
    final base = Platform.isWindows
        ? env['APPDATA']
        : (env['XDG_CONFIG_HOME'] ??
              (env['HOME'] == null ? null : '${env['HOME']}/.config'));
    if (base == null) return null;
    return File('$base/dst-sensormaster/theme.txt');
  }

  static Future<ThemeMode> load() async {
    try {
      String? saved;
      if (Platform.isAndroid) {
        saved = await _channel.invokeMethod<String>('getTheme');
      } else {
        final file = _desktopFile();
        if (file != null && await file.exists()) {
          saved = (await file.readAsString()).trim();
        }
      }
      return switch (saved) {
        'light' => ThemeMode.light,
        // Nilai lama dari menu tiga pilihan: ikuti terang/gelap
        // perangkat saat ini, setelah itu toggle menyimpan
        // pilihan eksplisit terang atau gelap.
        'system' =>
          WidgetsBinding.instance.platformDispatcher.platformBrightness ==
                  Brightness.light
              ? ThemeMode.light
              : ThemeMode.dark,
        _ => ThemeMode.dark,
      };
    } catch (_) {
      return ThemeMode.dark;
    }
  }

  static Future<void> save(ThemeMode mode) async {
    final value = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.system => 'system',
      ThemeMode.dark => 'dark',
    };
    try {
      if (Platform.isAndroid) {
        await _channel.invokeMethod('setTheme', {'theme': value});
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
