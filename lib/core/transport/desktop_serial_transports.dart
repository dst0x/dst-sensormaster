import 'dart:async';
import 'dart:typed_data';

import 'package:sensor_modbus/core/transport/linux_serial.dart';
import 'package:sensor_modbus/core/transport/serial_transport.dart';
import 'package:sensor_modbus/core/transport/windows_serial.dart';

/// Windows: COM port lewat Win32 FFI.
class WindowsSerialTransport implements SerialTransport {
  WindowsSerial? _serial;
  @override
  String get name => 'Serial COM (Windows)';
  @override
  bool get isOpen => _serial != null;
  @override
  Future<List<String>> listPorts() async => WindowsSerial.listPorts();
  @override
  Future<void> open(String port, SerialConfig c) async {
    _serial = WindowsSerial.open(port, c.baud, c.parity, c.stopBits);
  }

  @override
  Future<void> close() async {
    _serial?.close();
    _serial = null;
  }

  @override
  Future<Uint8List> transact(
    Uint8List frame, {
    Duration timeout = const Duration(milliseconds: 800),
  }) async {
    final s = _serial;
    if (s == null) throw StateError('Port belum dibuka');
    return s.transact(frame, timeout);
  }
}

/// Linux/Ubuntu: /dev/ttyUSB* & /dev/ttyACM* lewat termios FFI.
class LinuxSerialTransport implements SerialTransport {
  LinuxSerial? _serial;
  @override
  String get name => 'Serial USB (Linux)';
  @override
  bool get isOpen => _serial != null;
  @override
  Future<List<String>> listPorts() async => LinuxSerial.listPorts();
  @override
  Future<void> open(String port, SerialConfig c) async {
    _serial = LinuxSerial.open(port, c.baud, c.parity, c.stopBits);
  }

  @override
  Future<void> close() async {
    _serial?.close();
    _serial = null;
  }

  @override
  Future<Uint8List> transact(
    Uint8List frame, {
    Duration timeout = const Duration(milliseconds: 800),
  }) async {
    final s = _serial;
    if (s == null) throw StateError('Port belum dibuka');
    return s.transact(frame, timeout);
  }
}
