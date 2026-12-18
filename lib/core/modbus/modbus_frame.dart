import 'dart:typed_data';

import 'package:sensor_modbus/core/modbus/modbus_crc.dart';

// Frame permintaan Modbus RTU. Function code yang dipakai aplikasi:
// 3/4 baca register, 6 tulis satu register, 16 tulis banyak register.
class ModbusFrame {
  ModbusFrame._();

  static Uint8List readRegisters(
    int slaveId,
    int functionCode,
    int startAddress,
    int registerCount,
  ) => ModbusCrc.append([
    slaveId,
    functionCode,
    startAddress >> 8,
    startAddress & 0xFF,
    registerCount >> 8,
    registerCount & 0xFF,
  ]);

  static Uint8List writeRegister(int slaveId, int address, int registerValue) =>
      ModbusCrc.append([
        slaveId,
        0x06,
        address >> 8,
        address & 0xFF,
        registerValue >> 8,
        registerValue & 0xFF,
      ]);

  static Uint8List writeRegisters(
    int slaveId,
    int startAddress,
    List<int> registerValues,
  ) {
    final frame = <int>[
      slaveId,
      0x10,
      startAddress >> 8,
      startAddress & 0xFF,
      registerValues.length >> 8,
      registerValues.length & 0xFF,
      registerValues.length * 2,
    ];
    for (final value in registerValues) {
      frame.addAll([value >> 8, value & 0xFF]);
    }
    return ModbusCrc.append(frame);
  }

  // Buat panel debug, contohnya "01 03 C4 0B".
  static String hex(List<int> bytes) => bytes
      .map((byte) => byte.toRadixString(16).padLeft(2, '0').toUpperCase())
      .join(' ');
}

class ModbusException implements Exception {
  final String message;
  ModbusException(this.message);

  @override
  String toString() => message;
}

class RegisterResponse {
  final int slaveId;
  final List<int> registers;
  RegisterResponse(this.slaveId, this.registers);
}

RegisterResponse parseRegisterResponse(
  List<int> frame, {
  int? expectedSlaveId,
}) {
  if (frame.length < 5) {
    throw ModbusException('Respons terlalu pendek (${frame.length} byte)');
  }
  if (!ModbusCrc.isValid(frame)) {
    throw ModbusException('CRC respons tidak cocok');
  }
  final slaveId = frame[0];
  if (expectedSlaveId != null && slaveId != expectedSlaveId) {
    throw ModbusException(
      'Slave ID respons $slaveId, diharapkan $expectedSlaveId',
    );
  }
  // Function code dengan bit 0x80 berarti sensor menolak permintaan;
  // byte berikutnya kode exception-nya.
  if (frame[1] & 0x80 != 0) {
    const exceptionNames = {
      1: 'Fungsi tidak didukung',
      2: 'Alamat register tidak valid',
      3: 'Nilai tidak valid',
      4: 'Kegagalan perangkat',
    };
    throw ModbusException(
      'Exception Modbus ${frame[2]}: '
      '${exceptionNames[frame[2]] ?? 'tidak dikenal'}',
    );
  }
  final byteCount = frame[2];
  if (frame.length < 3 + byteCount + 2) {
    throw ModbusException('Respons terpotong');
  }
  final registers = <int>[];
  for (var i = 0; i < byteCount; i += 2) {
    registers.add((frame[3 + i] << 8) | frame[3 + i + 1]);
  }
  return RegisterResponse(slaveId, registers);
}
