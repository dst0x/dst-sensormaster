import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:sensor_modbus/core/modbus/modbus.dart';
import 'package:sensor_modbus/core/transport/serial_transport.dart';
import 'package:sensor_modbus/data/models/sensor_profile.dart';

/// Sensor virtual: menjawab Modbus seperti sensor sungguhan.
/// Dipakai untuk demo & uji tanpa hardware, termasuk auto-scan dan
/// perubahan slave/baud (setelah diubah, hanya menjawab di setting baru).
class SimulationTransport implements SerialTransport {
  SensorProfile profile;
  int slave;
  SerialConfig config;
  bool _open = false;
  final _rand = Random(7);
  final _t0 = DateTime.now();
  final Map<int, int> _written = {};

  SimulationTransport(this.profile)
    : slave = profile.defaultSlave,
      config = SerialConfig(
        profile.defaultBaud,
        profile.defaultParity,
        profile.defaultStopBits,
      );

  @override
  String get name => 'Simulasi (sensor virtual)';
  @override
  bool get isOpen => _open;
  @override
  Future<List<String>> listPorts() async => ['Sensor virtual'];
  @override
  Future<void> open(String port, SerialConfig c) async => _open = true;
  @override
  Future<void> close() async => _open = false;

  double _simValue(SensorParameter p) {
    final t = DateTime.now().difference(_t0).inMilliseconds / 1000.0;
    final base = switch (p.unit) {
      '%RH' => 42.0,
      '°C' => 27.5,
      'µS/cm' => 850.0,
      'm' => 3.42,
      'pH' => 7.18,
      'mg/L' => 512.0,
      'ppt' => 0.41,
      'g/L' => 0.128,
      'mm' => 12.4,
      'tip' => 62.0,
      'ppm' => 38.0,
      'µg/m³' => 21.0,
      'index' => 112.0,
      _ => 10.0,
    };
    return base +
        sin(t / 6 + p.address) * base * 0.03 +
        _rand.nextDouble() * base * 0.004;
  }

  @override
  Future<Uint8List> transact(
    Uint8List frame, {
    Duration timeout = const Duration(milliseconds: 800),
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 45));
    if (frame.length < 8 || frame[0] != slave || !ModbusCrc.isValid(frame)) {
      throw TimeoutException('Tidak ada respons (simulasi)');
    }
    final fc = frame[1];
    final addr = (frame[2] << 8) | frame[3];
    if (fc == 3 || fc == 4) {
      final count = (frame[4] << 8) | frame[5];
      final regs = List<int>.filled(count, 0);
      for (final p in profile.parameters) {
        final enc = encodeValue(
          _simValue(p),
          p.type,
          p.scale,
          p.offset,
          wordSwap: p.wordSwap,
          byteSwap: p.byteSwap,
        );
        for (var i = 0; i < enc.length; i++) {
          final idx = p.address + i - addr;
          if (idx >= 0 && idx < count) regs[idx] = enc[i];
        }
      }
      _written.forEach((a, v) {
        final idx = a - addr;
        if (idx >= 0 && idx < count) regs[idx] = v;
      });
      final body = <int>[slave, fc, count * 2];
      for (final r in regs) {
        body.addAll([r >> 8, r & 0xFF]);
      }
      return ModbusCrc.append(body);
    }
    if (fc == 6) {
      final value = (frame[4] << 8) | frame[5];
      _written[addr] = value;
      // Terapkan perubahan konfigurasi ke sensor virtual.
      final c = profile.config;
      if (addr == c.slaveAddress && value >= 1 && value <= 247) slave = value;
      if (addr == c.baudRate)
        config = SerialConfig(value, config.parity, config.stopBits);
      return Uint8List.fromList(frame);
    }
    if (fc == 16) {
      final count = (frame[4] << 8) | frame[5];
      for (var i = 0; i < count; i++) {
        _written[addr + i] = (frame[7 + i * 2] << 8) | frame[8 + i * 2];
      }
      return ModbusCrc.append([
        slave,
        16,
        frame[2],
        frame[3],
        frame[4],
        frame[5],
      ]);
    }
    return ModbusCrc.append([slave, fc | 0x80, 1]);
  }
}
