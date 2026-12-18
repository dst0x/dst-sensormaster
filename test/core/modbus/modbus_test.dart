import 'package:flutter_test/flutter_test.dart';
import 'package:sensor_modbus/core/modbus/modbus.dart';

void main() {
  test('CRC16 Modbus contoh baku', () {
    // Frame baca slave 1 FC03 addr 0 count 2 -> CRC dikenal 0x0BC4 (LE C4 0B)
    final f = ModbusFrame.readRequest(1, 3, 0, 2);
    expect(ModbusFrame.hex(f), '01 03 00 00 00 02 C4 0B');
    expect(ModbusCrc.isValid(f), isTrue);
  });
  test('parse respons dan konversi soil', () {
    // moisture 423 -> 42.3 %RH, suhu 275 -> 27.5 C, EC 850
    final body = [1, 3, 6, 0x01, 0xA7, 0x01, 0x13, 0x03, 0x52];
    final frame = ModbusCrc.append(body);
    final r = parseReadResponse(frame, expectSlave: 1);
    expect(r.registers, [423, 275, 850]);
    expect(decodeValue([423], RegType.uint16, 0.1, 0), closeTo(42.3, 1e-9));
    expect(decodeValue([0xFF9C], RegType.int16, 0.1, 0), closeTo(-10.0, 1e-9));
  });
  test('float32 dan int32 encode/decode bolak-balik', () {
    final enc = encodeValue(7.18, RegType.float32, 1, 0);
    expect(decodeValue(enc, RegType.float32, 1, 0), closeTo(7.18, 1e-5));
    final enc32 = encodeValue(-123456, RegType.int32, 1, 0);
    expect(decodeValue(enc32, RegType.int32, 1, 0), -123456);
  });
  test('exception Modbus terdeteksi', () {
    final frame = ModbusCrc.append([1, 0x83, 2]);
    expect(() => parseReadResponse(frame), throwsA(isA<ModbusException>()));
  });
  test('decode float DCBA dengan byteSwap+wordSwap', () {
    final enc = encodeValue(
      12.5,
      RegType.float32,
      1,
      0,
      wordSwap: true,
      byteSwap: true,
    );
    expect(
      decodeValue(enc, RegType.float32, 1, 0, wordSwap: true, byteSwap: true),
      closeTo(12.5, 0.001),
    );
  });
}
