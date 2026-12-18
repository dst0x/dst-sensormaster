import 'dart:typed_data';

// CRC-16/Modbus: polinomial terbalik 0xA001, nilai awal 0xFFFF.
// Di kabel urutannya little-endian, byte rendah dulu.
class ModbusCrc {
  ModbusCrc._();

  static int compute(List<int> bytes) {
    var crc = 0xFFFF;
    for (final byte in bytes) {
      crc ^= byte & 0xFF;
      for (var bit = 0; bit < 8; bit++) {
        crc = (crc & 1) != 0 ? (crc >> 1) ^ 0xA001 : crc >> 1;
      }
    }
    return crc & 0xFFFF;
  }

  static Uint8List append(List<int> frameWithoutCrc) {
    final crc = compute(frameWithoutCrc);
    return Uint8List.fromList([
      ...frameWithoutCrc,
      crc & 0xFF,
      (crc >> 8) & 0xFF,
    ]);
  }

  static bool isValid(List<int> frame) {
    if (frame.length < 4) return false;
    final sent = frame[frame.length - 2] | (frame[frame.length - 1] << 8);
    return compute(frame.sublist(0, frame.length - 2)) == sent;
  }
}
