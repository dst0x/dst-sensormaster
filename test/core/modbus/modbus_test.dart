import 'package:flutter_test/flutter_test.dart';
import 'package:sensor_modbus/core/modbus/modbus_crc.dart';
import 'package:sensor_modbus/core/modbus/modbus_frame.dart';
import 'package:sensor_modbus/core/modbus/register_codec.dart';

void main() {
  test('CRC frame baca slave 1 sesuai contoh baku', () {
    final frame = ModbusFrame.readRegisters(1, 3, 0, 2);
    expect(ModbusFrame.hex(frame), '01 03 00 00 00 02 C4 0B');
    expect(ModbusCrc.isValid(frame), isTrue);
  });

  test('respons soil terparse dan terkonversi ke nilai teknik', () {
    // Kelembapan 423, suhu 275, EC 850; skala 0,1 untuk dua yang pertama.
    final frame = ModbusCrc.append([
      1,
      3,
      6,
      0x01,
      0xA7,
      0x01,
      0x13,
      0x03,
      0x52,
    ]);
    final response = parseRegisterResponse(frame, expectedSlaveId: 1);
    expect(response.registers, [423, 275, 850]);
    expect(
      decodeRegister([423], RegisterType.uint16, 0.1, 0),
      closeTo(42.3, 1e-9),
    );
    expect(
      decodeRegister([0xFF9C], RegisterType.int16, 0.1, 0),
      closeTo(-10.0, 1e-9),
    );
  });

  test('float32 dan int32 bolak-balik encode/decode', () {
    final floatWords = encodeRegister(7.18, RegisterType.float32, 1, 0);
    expect(
      decodeRegister(floatWords, RegisterType.float32, 1, 0),
      closeTo(7.18, 1e-5),
    );
    final intWords = encodeRegister(-123456, RegisterType.int32, 1, 0);
    expect(decodeRegister(intWords, RegisterType.int32, 1, 0), -123456);
  });

  test('exception dari sensor dikenali', () {
    final frame = ModbusCrc.append([1, 0x83, 2]);
    expect(() => parseRegisterResponse(frame), throwsA(isA<ModbusException>()));
  });

  test('float urutan byte DCBA terbaca dengan swap', () {
    final words = encodeRegister(
      12.5,
      RegisterType.float32,
      1,
      0,
      wordSwap: true,
      byteSwap: true,
    );
    expect(
      decodeRegister(
        words,
        RegisterType.float32,
        1,
        0,
        wordSwap: true,
        byteSwap: true,
      ),
      closeTo(12.5, 0.001),
    );
  });
}
