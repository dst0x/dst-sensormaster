import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';

// Catatan error lokal. Kalau aplikasi bermasalah di lapangan, jejaknya
// ada di file ini dan bisa dikirim untuk ditelusuri, bukan hilang
// bersama jendela yang tertutup.
class CrashLog {
  static File? _file;
  static bool _writing = false;

  static File? get file {
    if (_file != null) return _file;
    try {
      final env = Platform.environment;
      final String? base;
      if (Platform.isLinux) {
        base =
            env['XDG_STATE_HOME'] ??
            (env['HOME'] == null ? null : '${env['HOME']}/.local/state');
      } else if (Platform.isWindows) {
        base = env['LOCALAPPDATA'];
      } else {
        base = Directory.systemTemp.path;
      }
      if (base == null) return null;
      _file = File('$base/dst-sensormaster/crash.log');
    } catch (_) {
      return null;
    }
    return _file;
  }

  static void record(String source, Object error, StackTrace? stack) {
    // Menulis log tidak boleh jadi sumber crash berikutnya.
    if (_writing) return;
    _writing = true;
    try {
      final target = file;
      if (target == null) return;
      target.parent.createSync(recursive: true);
      // Batasi ukuran: log lama dibuang, yang tersisa kejadian
      // terakhir yang masih relevan.
      if (target.existsSync() && target.lengthSync() > 512 * 1024) {
        target.writeAsStringSync('');
      }
      target.writeAsStringSync(
        '[${DateTime.now().toIso8601String()}] $source: $error\n'
        '${stack ?? ''}\n',
        mode: FileMode.append,
        flush: true,
      );
    } catch (_) {
    } finally {
      _writing = false;
    }
  }

  static void install() {
    FlutterError.onError = (details) {
      record('FlutterError', details.exception, details.stack);
      FlutterError.presentError(details);
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      record('PlatformDispatcher', error, stack);
      // true: error sudah ditangani, aplikasi tetap jalan.
      return true;
    };
    ErrorWidget.builder = (details) => Material(
      color: const Color(0xFF161616),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Ada bagian tampilan yang gagal digambar.',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Detailnya tercatat di ${file?.path ?? 'crash.log'}. '
              'Pindah tab atau mulai ulang aplikasi untuk melanjutkan.',
              style: const TextStyle(color: Color(0xFFB8B8B0), fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  static void run(Widget app) {
    install();
    runZonedGuarded(
      () => runApp(app),
      (error, stack) => record('Zone', error, stack),
    );
  }
}
