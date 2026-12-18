import 'dart:async';

import 'package:flutter/services.dart';
import 'package:sensor_modbus/core/transport/serial_transport.dart';

// USB host Android lewat platform channel Kotlin di MainActivity.
// Chip adapter yang dikenali: CH340, CP210x, FTDI, PL2303.
class AndroidUsbTransport implements SerialTransport {
  static const _usbChannel = MethodChannel('sensor_modbus/usb');

  bool _isOpen = false;

  @override
  String get name => 'USB-to-RS485 (Android)';

  @override
  String get diagnostics => 'USB Android, setting dari formulir koneksi.';

  @override
  int get lastFrameErrors => 0;

  @override
  bool get isOpen => _isOpen;

  @override
  Future<List<String>> listPorts() async {
    final ports = await _usbChannel.invokeListMethod<String>('list');
    return ports ?? [];
  }

  @override
  Future<void> open(String port, SerialSettings settings) async {
    await _usbChannel.invokeMethod('open', {
      'port': port,
      'baud': settings.baudRate,
      'parity': settings.parity,
      'stopBits': settings.stopBits,
    });
    _isOpen = true;
  }

  @override
  Future<void> close() async {
    await _usbChannel.invokeMethod('close');
    _isOpen = false;
  }

  @override
  Future<Uint8List> transact(
    Uint8List frame, {
    Duration timeout = const Duration(milliseconds: 800),
  }) async {
    final response = await _usbChannel.invokeMethod<Uint8List>('transact', {
      'frame': frame,
      'timeoutMs': timeout.inMilliseconds,
    });
    if (response == null || response.isEmpty) {
      throw TimeoutException('Tidak ada respons dari sensor');
    }
    return response;
  }
}
