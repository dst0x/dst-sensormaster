import 'dart:io';

import 'package:sensor_modbus/core/transport/android_usb_transport.dart';
import 'package:sensor_modbus/core/transport/desktop_serial_transports.dart';
import 'package:sensor_modbus/core/transport/serial_transport.dart';

/// Transport serial nyata sesuai platform saat ini.
///
/// Android memakai USB host, Windows COM port, Linux/Ubuntu
/// `/dev/ttyUSB*` dan `/dev/ttyACM*`. Platform lain diarahkan ke
/// channel Android sehingga error-nya jelas.
SerialTransport realTransport() {
  if (Platform.isAndroid) return AndroidUsbTransport();
  if (Platform.isWindows) return WindowsSerialTransport();
  if (Platform.isLinux) return LinuxSerialTransport();
  return AndroidUsbTransport();
}
