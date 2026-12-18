import 'dart:typed_data';

import 'package:sensor_modbus/core/modbus/modbus_crc.dart';

/// Pembangun frame permintaan Modbus RTU.
abstract final class ModbusFrame {
  /// FC03/FC04: baca [count] register mulai [address] dari [slave].
  static Uint8List readRequest(
    int slave,
    int function,
    int address,
    int count,
  ) => ModbusCrc.append([
    slave,
    function,
    address >> 8,
    address & 0xFF,
    count >> 8,
    count & 0xFF,
  ]);

  /// FC06: tulis satu register.
  static Uint8List writeSingle(int slave, int address, int value) =>
      ModbusCrc.append([
        slave,
        0x06,
        address >> 8,
        address & 0xFF,
        value >> 8,
        value & 0xFF,
      ]);

  /// FC16: tulis banyak register.
  static Uint8List writeMultiple(int slave, int address, List<int> values) {
    final body = <int>[
      slave,
      0x10,
      address >> 8,
      address & 0xFF,
      values.length >> 8,
      values.length & 0xFF,
      values.length * 2,
    ];
    for (final v in values) {
      body.addAll([v >> 8, v & 0xFF]);
    }
    return ModbusCrc.append(body);
  }

  /// Representasi heksadesimal [bytes] untuk panel debug, mis. `01 03 C4 0B`.
  static String hex(List<int> bytes) => bytes
      .map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
      .join(' ');
}

class ModbusException implements Exception {
  final String message;
  ModbusException(this.message);
  @override
  String toString() => message;
}

/// Hasil parse respons baca register.
class ReadResponse {
  final int slave;
  final List<int> registers;
  ReadResponse(this.slave, this.registers);
}

ReadResponse parseReadResponse(List<int> frame, {int? expectSlave}) {
  if (frame.length < 5)
    throw ModbusException('Respons terlalu pendek (${frame.length} byte)');
  if (!ModbusCrc.isValid(frame))
    throw ModbusException('CRC respons tidak cocok');
  final slave = frame[0];
  if (expectSlave != null && slave != expectSlave) {
    throw ModbusException('Slave ID respons $slave, diharapkan $expectSlave');
  }
  final function = frame[1];
  if (function & 0x80 != 0) {
    const names = {
      1: 'Fungsi tidak didukung',
      2: 'Alamat register tidak valid',
      3: 'Nilai tidak valid',
      4: 'Kegagalan perangkat',
    };
    throw ModbusException(
      'Exception Modbus ${frame[2]}: ${names[frame[2]] ?? 'tidak dikenal'}',
    );
  }
  final byteCount = frame[2];
  if (frame.length < 3 + byteCount + 2)
    throw ModbusException('Respons terpotong');
  final regs = <int>[];
  for (var i = 0; i < byteCount; i += 2) {
    regs.add((frame[3 + i] << 8) | frame[3 + i + 1]);
  }
  return ReadResponse(slave, regs);
}
