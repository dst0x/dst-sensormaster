import 'dart:async';

import 'package:flutter/services.dart';
import 'package:sensor_modbus/core/transport/serial_transport.dart';

/// Android: USB host lewat platform channel Kotlin (CH340/CP210x/FTDI).
class AndroidUsbTransport implements SerialTransport {
  static const _ch = MethodChannel('sensor_modbus/usb');
  bool _open = false;
  @override
  String get name => 'USB-to-RS485 (Android)';
  @override
  bool get isOpen => _open;
  @override
  Future<List<String>> listPorts() async {
    final r = await _ch.invokeListMethod<String>('list');
    return r ?? [];
  }

  @override
  Future<void> open(String port, SerialConfig c) async {
    await _ch.invokeMethod('open', {
      'port': port,
      'baud': c.baud,
      'parity': c.parity,
      'stopBits': c.stopBits,
    });
    _open = true;
  }

  @override
  Future<void> close() async {
    await _ch.invokeMethod('close');
    _open = false;
  }

  @override
  Future<Uint8List> transact(
    Uint8List frame, {
    Duration timeout = const Duration(milliseconds: 800),
  }) async {
    final r = await _ch.invokeMethod<Uint8List>('transact', {
      'frame': frame,
      'timeoutMs': timeout.inMilliseconds,
    });
    if (r == null || r.isEmpty)
      throw TimeoutException('Tidak ada respons dari sensor');
    return r;
  }
}
