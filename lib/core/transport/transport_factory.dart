import 'dart:io';

import 'package:sensor_modbus/core/transport/android_usb_transport.dart';
import 'package:sensor_modbus/core/transport/linux_serial.dart';
import 'package:sensor_modbus/core/transport/serial_transport.dart';
import 'package:sensor_modbus/core/transport/windows_serial.dart';

// Transport hardware untuk platform yang sedang menjalankan aplikasi.
SerialTransport hardwareTransport() {
  if (Platform.isWindows) return WindowsSerialTransport();
  if (Platform.isLinux) return LinuxSerialTransport();
  return AndroidUsbTransport();
}
