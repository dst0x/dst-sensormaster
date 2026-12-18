import 'dart:typed_data';

/// CRC-16 Modbus RTU (polinomial 0xA001, nilai awal 0xFFFF).
abstract final class ModbusCrc {
  /// Hitung CRC16 dari [data].
  static int compute(List<int> data) {
    var crc = 0xFFFF;
    for (final b in data) {
      crc ^= b & 0xFF;
      for (var i = 0; i < 8; i++) {
        crc = (crc & 1) != 0 ? (crc >> 1) ^ 0xA001 : crc >> 1;
      }
    }
    return crc & 0xFFFF;
  }

  /// Tambahkan CRC (little-endian) di akhir [body].
  static Uint8List append(List<int> body) {
    final crc = compute(body);
    return Uint8List.fromList([...body, crc & 0xFF, (crc >> 8) & 0xFF]);
  }

  /// Periksa CRC dua byte terakhir [frame].
  static bool isValid(List<int> frame) {
    if (frame.length < 4) return false;
    final expected = frame[frame.length - 2] | (frame[frame.length - 1] << 8);
    return compute(frame.sublist(0, frame.length - 2)) == expected;
  }
}
