import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:sensor_modbus/core/modbus/modbus_crc.dart';
import 'package:sensor_modbus/core/modbus/register_codec.dart';
import 'package:sensor_modbus/core/transport/serial_transport.dart';
import 'package:sensor_modbus/data/models/sensor_profile.dart';

// Sensor virtual buat demo dan uji tanpa hardware. Dia menjawab
// frame Modbus beneran, jadi jalur parsing aplikasi ikut teruji.
// Kalau slave/baud-nya diubah lewat FC06, sesudah itu dia hanya
// menjawab di setting baru, seperti sensor asli.
class SimulationTransport implements SerialTransport {
  SensorProfile profile;
  int slaveId;
  SerialSettings settings;
  bool _isOpen = false;
  final _noise = Random(7);
  final _startedAt = DateTime.now();
  final Map<int, int> _writtenRegisters = {};

  SimulationTransport(this.profile)
    : slaveId = profile.defaultSlave,
      settings = SerialSettings(
        profile.defaultBaud,
        profile.defaultParity,
        profile.defaultStopBits,
      );

  @override
  String get name => 'Simulasi (sensor virtual)';
  @override
  String get diagnostics => 'Sensor virtual, tanpa port fisik.';

  @override
  int get lastFrameErrors => 0;

  @override
  bool get isOpen => _isOpen;
  @override
  Future<List<String>> listPorts() async => ['Sensor virtual'];
  @override
  Future<void> open(String port, SerialSettings settings) async =>
      _isOpen = true;
  @override
  Future<void> close() async => _isOpen = false;

  double _virtualReading(SensorParameter parameter) {
    final elapsedSeconds =
        DateTime.now().difference(_startedAt).inMilliseconds / 1000.0;
    final baseValue = switch (parameter.unit) {
      '%RH' => 42.0,
      '%' => 25.0,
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
    return baseValue +
        sin(elapsedSeconds / 6 + parameter.address) * baseValue * 0.03 +
        _noise.nextDouble() * baseValue * 0.004;
  }

  @override
  Future<Uint8List> transact(
    Uint8List frame, {
    Duration timeout = const Duration(milliseconds: 800),
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 45));
    if (frame.length < 8 || frame[0] != slaveId || !ModbusCrc.isValid(frame)) {
      throw TimeoutException('Tidak ada respons (simulasi)');
    }
    final functionCode = frame[1];
    final startAddress = (frame[2] << 8) | frame[3];
    if (functionCode == 3 || functionCode == 4) {
      final registerCount = (frame[4] << 8) | frame[5];
      final registers = List<int>.filled(registerCount, 0);
      for (final parameter in profile.parameters) {
        final encoded = encodeRegister(
          _virtualReading(parameter),
          parameter.type,
          parameter.scale,
          parameter.offset,
          wordSwap: parameter.wordSwap,
          byteSwap: parameter.byteSwap,
        );
        for (var i = 0; i < encoded.length; i++) {
          final index = parameter.address + i - startAddress;
          if (index >= 0 && index < registerCount) {
            registers[index] = encoded[i];
          }
        }
      }
      _writtenRegisters.forEach((address, writtenValue) {
        final index = address - startAddress;
        if (index >= 0 && index < registerCount) {
          registers[index] = writtenValue;
        }
      });
      final response = <int>[slaveId, functionCode, registerCount * 2];
      for (final register in registers) {
        response.addAll([register >> 8, register & 0xFF]);
      }
      return ModbusCrc.append(response);
    }
    if (functionCode == 6) {
      final writtenValue = (frame[4] << 8) | frame[5];
      _writtenRegisters[startAddress] = writtenValue;
      final configRegisters = profile.communicationRegisters;
      if (startAddress == configRegisters.slaveAddress &&
          writtenValue >= 0 &&
          writtenValue <= 255) {
        slaveId = writtenValue;
      }
      if (startAddress == configRegisters.baudRate) {
        settings = SerialSettings(
          writtenValue,
          settings.parity,
          settings.stopBits,
        );
      }
      return Uint8List.fromList(frame);
    }
    if (functionCode == 16) {
      final registerCount = (frame[4] << 8) | frame[5];
      for (var i = 0; i < registerCount; i++) {
        _writtenRegisters[startAddress + i] =
            (frame[7 + i * 2] << 8) | frame[8 + i * 2];
      }
      return ModbusCrc.append([
        slaveId,
        16,
        frame[2],
        frame[3],
        frame[4],
        frame[5],
      ]);
    }
    return ModbusCrc.append([slaveId, functionCode | 0x80, 1]);
  }
}
